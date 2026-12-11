import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from '../../engine/constants';
import type { InputAction, PadCycle } from '../../engine/input';
import type { Scene } from '../../engine/scene';
import type { GameContext } from '../GameContext';
import {
  directionFromVector,
  directionalAnimation,
  drawFrameAtFeet,
  frameAt,
  type Direction8,
} from '../heroes/heroSprites';
import { TitleScene } from '../scenes/TitleScene';
import { el } from '../ui/dom';
import { Typewriter } from '../dialogue/dialogue';
import { DialogueView, type Speaker } from '../dialogue/DialogueView';
import type { HeroId } from '../heroes/heroTypes';
import { inTalkRange, talkSpots, withFootprints, type NpcDef, type SceneActor, type TalkLine } from './actors';
import { CandleFlicker, CandleGlow, MoonbeamDust, WebBreath, createRng } from './ambient';
import { Camera } from './camera';
import { depthSort, propDepthAt, type Drawable } from './depth';
import { placeExamineBox } from './examineBox';
import { centroid, pointInPolygon, polygonBounds, polygonOutlinePixels } from './geometry';
import {
  EXAMINE_CURSOR,
  EXAMINE_CURSOR_PALETTE,
  MOVE_MARKER,
  bitmapCursor,
  drawBitmap,
  selectionRing,
  type Bitmap,
} from './glyphs';
import { LightTinter } from './lightTint';
import { WALK_SPEED, followPath, moveWithCollision, snapTo8 } from './movement';
import { NavGrid } from './navGrid';
import { findPath, resolveDestination, segmentClear } from './pathfinding';
import type { Director, HotspotAction, Overlay, RoomEffect, RoomHost } from './roomHost';
import { loadScene, pixels, type LoadedScene } from './sceneRegistry';
import type { Point, Polygon, SceneData, SceneExit, SceneHotspot, SceneProp } from './sceneTypes';
import type { WalkMask } from './walkMask';

/** How long an examine box stays up on its own. */
export const EXAMINE_TIMEOUT = 8;
/** Location card: fade in, hold, fade out (seconds). */
const CARD_FADE = 0.4;
const CARD_HOLD = 3;
/** Fade to black when leaving through an exit, and back in on arrival. */
export const EXIT_FADE = 0.3;

/** Debug keys: F9 → back to the title screen, F8 → pause/step updates. */
export const DEBUG_TITLE_KEY = 'F9';
export const DEBUG_PAUSE_KEY = 'F8';

export interface SpawnOverride {
  readonly at: Point;
  readonly facing?: Direction8;
}

export interface ExplorationOptions {
  readonly spawn?: SpawnOverride;
  readonly host?: RoomHost;
  /** Start black and fade in (arriving through an exit). */
  readonly fadeIn?: boolean;
  /**
   * Placeholder rooms: the name card stays up, centred, and every exit shows
   * its label (there is no art to show where the doors are).
   */
  readonly placeholder?: boolean;
  /** People standing in the scene (talkable, blocking a small footprint). */
  readonly npcs?: readonly NpcDef[];
  /**
   * A cutscene will direct the scene: the hero starts hidden (the script
   * places him) and there is no location card.
   */
  readonly cutscene?: boolean;
  /** Shown in an examine box as soon as the scene appears (e.g. waking after a lost fight). */
  readonly message?: string;
}

interface HeroState extends SceneActor {
  path: Point[];
}

/** Someone in the scene other than the hero. */
interface CastEntry {
  readonly actor: SceneActor;
  talk: TalkLine | null;
}

/** Something Tab can select: a hotspot, an exit, a person or a talkable prop. */
type Target =
  | { readonly kind: 'hotspot'; readonly hotspot: SceneHotspot }
  | { readonly kind: 'exit'; readonly exit: SceneExit }
  | { readonly kind: 'npc'; readonly id: string }
  | { readonly kind: 'prop'; readonly prop: SceneProp; readonly talk: TalkLine };

/**
 * Where the hero appears: the spawn point of the exit that leads back to
 * `from`; otherwise the first exit's spawn point. With no `from` (new game,
 * load, teleport) the scene's own start point comes first, if it has one.
 */
export function spawnPointFor(data: SceneData, from: string | null): SpawnOverride | null {
  if (from === null && data.player.start) return { at: data.player.start, facing: data.player.facing };
  const back = from === null ? undefined : data.exits.find((e) => e.target === from && e.spawn);
  const exit = back ?? data.exits.find((e) => e.spawn);
  if (exit?.spawn) return { at: exit.spawn, facing: exit.facing };
  return data.player.start ? { at: data.player.start, facing: data.player.facing } : null;
}

/**
 * A pre-rendered, angled exploration scene driven by a scene.json:
 * background, depth-sorted props and hero, foreground layers, ambient effects,
 * click-to-move on the walk mask, examinable hotspots, and exits.
 */
export class ExplorationScene implements Scene {
  /** Load a scene's assets (by scene key), then build it. */
  static async create(game: GameContext, sceneKey: string, options: ExplorationOptions = {}): Promise<ExplorationScene> {
    return new ExplorationScene(game, await loadScene(sceneKey), options);
  }

  private grid: NavGrid;
  /** Walk mask with the NPCs' footprints blocked. */
  private mask: WalkMask;
  private readonly camera: Camera;
  private readonly tinter: LightTinter;
  private readonly ring: Bitmap;
  private readonly hero: HeroState;
  private readonly cast = new Map<string, CastEntry>();
  private readonly talkProps: ReadonlyArray<{ prop: SceneProp; talk: TalkLine }>;
  private readonly host: RoomHost | null;
  private readonly effects: readonly RoomEffect[];
  private director: Director | null = null;
  private dialogue: DialogueView | null = null;
  private talk: { tw: Typewriter } | null = null;
  private sheetAlpha: Uint8ClampedArray | null = null;
  private readonly propAlpha = new Map<string, Uint8ClampedArray>();
  private marker: Point | null = null;
  private pendingExamine: SceneHotspot | null = null;
  private pendingExit: SceneExit | null = null;
  private pendingTalk: Target | null = null;
  private clock = 0;
  /** Exit whose polygon the hero is standing in (handled once per entry). */
  private exitInside: string | null = null;
  private highlighted = -1;
  private examine: { key: string; el: HTMLElement; age: number; text: string; sticky: boolean } | null = null;
  private examineActions: HotspotAction[] = [];
  private paused = false;
  private leaving = false;
  /** 0 = clear, 1 = black. */
  private fade = 0;
  private fadeDir: -1 | 0 | 1 = 0;
  private overlay: Overlay | null = null;

  private readonly flicker: CandleFlicker | null = null;
  /** Flame indices per prop id; '' = not on a prop (drawn over the background). */
  private readonly flameGroups = new Map<string, number[]>();
  private readonly glows: CandleGlow[] = [];
  private readonly dust: MoonbeamDust | null = null;
  private readonly webs: WebBreath | null = null;

  private root: HTMLElement | null = null;
  private hoverLabel: HTMLElement | null = null;
  private cursorScale = 0;
  private examineCursor = 'pointer';

  constructor(
    private readonly game: GameContext,
    private readonly scene: LoadedScene,
    private readonly options: ExplorationOptions = {},
  ) {
    const data = scene.data;
    this.host = options.host ?? null;
    this.effects = this.host?.effects ?? [];
    this.mask = scene.walkMask;
    this.grid = new NavGrid(scene.walkMask);
    this.camera = new Camera(LOGICAL_WIDTH, LOGICAL_HEIGHT, data.logicalSize.w, data.logicalSize.h);
    const sprite = game.heroSprites.get(data.player.hero);
    if (!sprite) throw new Error(`No sprite for hero ${data.player.hero}`);
    this.tinter = new LightTinter(game.assets.heroSheet, scene.lightMap);
    this.ring = selectionRing(data.ui.selectionCircle.w, data.ui.selectionCircle.h);
    const spawn = options.spawn ?? spawnPointFor(data, null);
    this.hero = {
      id: data.player.hero,
      sprite,
      pos: { ...(spawn?.at ?? { x: data.logicalSize.w / 2, y: data.logicalSize.h / 2 }) },
      facing: spawn?.facing ?? data.player.facing,
      path: [],
      walking: false,
      visible: !options.cutscene,
      time: 0,
    };
    for (const npc of options.npcs ?? []) {
      const a = this.actor(npc.hero);
      a.pos = { ...npc.at };
      a.facing = npc.facing;
      a.visible = true;
      this.cast.get(npc.hero)!.talk = npc.talk;
    }
    this.talkProps = data.props.flatMap((prop) => {
      const talk = this.host?.propTalk?.(prop.id) ?? null;
      return talk ? [{ prop, talk }] : [];
    });
    this.rebuildMask();
    this.exitInside = this.exitAt(this.hero.pos)?.id ?? null;
    this.camera.follow(this.hero.pos);
    if (options.fadeIn) {
      this.fade = 1;
      this.fadeDir = -1;
    }

    if (game.ambientMotion) {
      const rng = createRng(hashString(data.id));
      const flames = [...data.lights.candles, ...data.lights.embers];
      if (flames.length) {
        this.flicker = new CandleFlicker(flames, rng);
        this.groupFlames(flames);
      }
      for (const g of data.lights.glows) this.glows.push(new CandleGlow(g, rng));
      if (data.lights.moonbeam) this.dust = new MoonbeamDust(data.lights.moonbeam, rng);
      if (scene.foreground) this.webs = new WebBreath(scene.foreground, rng);
    }
  }

  /** Flames on a prop's cut-out are drawn with that prop, so the hero can stand in front of them. */
  private groupFlames(flames: readonly Point[]): void {
    const alpha = new Map<string, Uint8ClampedArray>();
    flames.forEach((f, i) => {
      let owner = '';
      for (const p of this.data.props) {
        const img = this.scene.props.get(p.id);
        if (!img) continue;
        const x = Math.round(f.x) - p.x;
        const y = Math.round(f.y) - p.y;
        if (x < 0 || y < 0 || x >= img.width || y >= img.height) continue;
        let px = alpha.get(p.id);
        if (!px) alpha.set(p.id, (px = pixels(img)));
        if (px[(y * img.width + x) * 4 + 3]! > 0) owner = p.id;
      }
      const list = this.flameGroups.get(owner) ?? [];
      list.push(i);
      this.flameGroups.set(owner, list);
    });
  }

  get data(): SceneData {
    return this.scene.data;
  }

  /** Feet position (for tests / debugging). */
  get heroPosition(): Point {
    return this.hero.pos;
  }

  /** Currently shown examine (or lock) text (for tests / debugging). */
  get examineText(): string | null {
    return this.examine?.text ?? null;
  }

  get isLeaving(): boolean {
    return this.leaving;
  }

  // ---- Actors and directors ---------------------------------------------

  /**
   * The actor for a cast id: the hero for the player's own id, otherwise a
   * cast member, created hidden on first use.
   */
  actor(id: string): SceneActor {
    if (id === this.hero.id) return this.hero;
    let entry = this.cast.get(id);
    if (!entry) {
      const sprite = this.game.heroSprites.get(id as HeroId);
      if (!sprite) throw new Error(`No sprite for "${id}"`);
      const actor: SceneActor = { id, sprite, pos: { ...this.hero.pos }, facing: 'S', walking: false, visible: false, time: 0 };
      entry = { actor, talk: null };
      this.cast.set(id, entry);
    }
    return entry.actor;
  }

  /** Cast members on stage (not the hero), for tests / debugging. */
  get npcs(): Array<{ id: string; pos: Point; talk: string | null }> {
    return [...this.cast.values()]
      .filter((c) => c.actor.visible)
      .map((c) => ({ id: c.actor.id, pos: { ...c.actor.pos }, talk: c.talk?.text ?? null }));
  }

  /** Text in the dialogue box after talking to someone (for tests / debugging). */
  get talkText(): string | null {
    return this.talk ? (this.dialogueLine ?? null) : null;
  }

  private dialogueLine: string | null = null;

  private rebuildMask(): void {
    const feet = [...this.cast.values()].filter((c) => c.actor.visible).map((c) => c.actor.pos);
    this.mask = withFootprints(this.scene.walkMask, feet);
    this.grid = new NavGrid(this.mask);
  }

  private get targets(): Target[] {
    return [
      ...this.data.hotspots.map((hotspot) => ({ kind: 'hotspot' as const, hotspot })),
      ...[...this.cast.values()].filter((c) => c.actor.visible && c.talk).map((c) => ({ kind: 'npc' as const, id: c.actor.id })),
      ...this.talkProps.map(({ prop, talk }) => ({ kind: 'prop' as const, prop, talk })),
      ...this.data.exits.map((exit) => ({ kind: 'exit' as const, exit })),
    ];
  }

  /** Hand the scene to a director (a cutscene). Input and movement are theirs until `release`. */
  setDirector(director: Director): void {
    this.director?.destroy();
    this.director = director;
    this.cancelOrders();
    this.closeExamine();
    this.closeTalk();
    if (this.root) director.mount(this.root);
  }

  get directed(): boolean {
    return this.director !== null;
  }

  /**
   * End direction: the player controls the hero again. Everyone else on
   * stage stays as an NPC with the given talk line, blocking a small
   * footprint around their feet.
   */
  release(talkFor: (id: string) => TalkLine | null): void {
    this.director?.destroy();
    this.director = null;
    this.hero.visible = true;
    this.hero.walking = false;
    for (const c of this.cast.values()) {
      c.actor.walking = false;
      c.talk = c.actor.visible ? talkFor(c.actor.id) : null;
    }
    this.rebuildMask();
    this.exitInside = this.exitAt(this.hero.pos)?.id ?? null;
    this.root?.focus({ preventScroll: true });
  }

  /** The scene's dialogue box (shared with a director). */
  get dialogueView(): DialogueView | null {
    return this.dialogue;
  }

  speakerFor(line: Pick<TalkLine, 'name' | 'title' | 'portrait'>): Speaker {
    const sprite = line.portrait ? this.game.heroSprites.get(line.portrait.hero) : undefined;
    return { name: line.name, title: line.title, portrait: sprite && line.portrait ? { sprite, rect: line.portrait.rect } : null };
  }

  /** Straight line when the floor allows, else around obstacles (cutscene moves). */
  route(from: Point, to: Point): Point[] | null {
    if (segmentClear(this.grid, from, to)) return [{ ...to }];
    const dest = resolveDestination(this.grid, from, to);
    if (!dest) return null;
    const path = findPath(this.grid, from, dest.point);
    return path ? [...path, { ...to }] : null;
  }

  /** Spotlight circle around a hotspot, in screen pixels. */
  spotlightFor(hotspotId: string): { centre: Point; radius: number } | null {
    const h = this.data.hotspots.find((x) => x.id === hotspotId);
    if (!h) return null;
    const c = centroid(h.polygon);
    const radius = Math.max(...h.polygon.map((p) => Math.hypot(p.x - c.x, p.y - c.y))) + 10;
    const sc = this.camera.worldToScreen(c);
    return { centre: { x: Math.round(sc.x), y: Math.round(sc.y) }, radius: Math.round(radius) };
  }

  // ---- Scene lifecycle --------------------------------------------------

  enter(): void {
    const root = el('div', {
      className: 'scene exploration-scene',
      attrs: { role: 'application', 'aria-label': this.data.name, 'aria-describedby': 'exploration-help' },
    });
    root.append(
      el('p', {
        className: 'sr-only',
        attrs: { id: 'exploration-help' },
        text:
          'Arrow keys or WASD walk. Tab chooses something to examine or a way out, Enter or E uses it, Escape closes the text.' +
          (this.host?.openMap ? ' M opens the map.' : ''),
      }),
    );
    root.addEventListener('pointermove', (e) => this.onPointerMove(e));
    root.addEventListener('pointerdown', (e) => this.onPointerDown(e));
    root.addEventListener('contextmenu', (e) => e.preventDefault());
    root.addEventListener('pointerup', (e) => {
      if (e.button === 0) this.director?.onPointer?.(false);
    });
    root.addEventListener('pointercancel', () => this.director?.onPointer?.(false));
    this.game.display.ui.append(root);
    this.root = root;
    this.dialogue = new DialogueView(root, this.game.assets.heroSheet);
    if (!this.options.cutscene) this.showLocationCard();
    if (this.options.placeholder) this.showAllExitLabels();
    if (this.options.message) this.announce(this.options.message);
    if (this.host?.openMap) {
      const host = this.host;
      const btn = el('button', { className: 'map-button', text: 'Map', attrs: { type: 'button', 'aria-keyshortcuts': 'M' } });
      btn.addEventListener('pointerdown', (e) => e.stopPropagation());
      btn.addEventListener('click', () => host.openMap?.());
      root.append(btn);
    }
    this.director?.mount(root);
    root.focus({ preventScroll: true });
  }

  exit(): void {
    this.director?.destroy();
    this.director = null;
    this.dialogue?.destroy();
    this.dialogue = null;
    this.overlay?.destroy();
    this.overlay = null;
    this.root?.remove();
    this.root = null;
    this.examine = null;
  }

  /** Text in an examine box over the hero (stays until dismissed or it times out). */
  announce(text: string): void {
    const p = this.hero.pos;
    this.showText('announce', text, [
      { x: p.x - 12, y: p.y - 60 },
      { x: p.x + 12, y: p.y - 60 },
      { x: p.x + 12, y: p.y },
      { x: p.x - 12, y: p.y },
    ]);
  }

  /** Stop walking and drop any order (a fight is starting). */
  halt(): void {
    this.cancelOrders();
    this.hero.walking = false;
  }

  /** The scene as it looks now, without the overlay (the battle opening flashes over it). */
  snapshot(): HTMLCanvasElement {
    const c = document.createElement('canvas');
    c.width = LOGICAL_WIDTH;
    c.height = LOGICAL_HEIGHT;
    const overlay = this.overlay;
    this.overlay = null;
    try {
      this.render(c.getContext('2d')!);
    } finally {
      this.overlay = overlay;
    }
    return c;
  }

  /** Show a full-screen layer (the map) over the scene; the scene pauses. */
  openOverlay(overlay: Overlay): void {
    this.overlay?.destroy();
    this.closeExamine();
    this.overlay = overlay;
    this.root?.classList.add('is-covered');
  }

  closeOverlay(): void {
    this.overlay?.destroy();
    this.overlay = null;
    this.root?.classList.remove('is-covered');
    this.root?.focus({ preventScroll: true });
  }

  get currentOverlay(): Overlay | null {
    return this.overlay;
  }

    get hasOverlay(): boolean {
    return this.overlay !== null;
  }

  // ---- Input ------------------------------------------------------------

  onKey(e: KeyboardEvent): boolean {
    if (this.overlay) {
      if (this.overlay.onKey?.(e)) return true;
      if (e.code !== DEBUG_TITLE_KEY) return false;
      this.returnToTitle();
      return true;
    }
    if (this.director) {
      if (this.director.onKey?.(e)) return true;
      if (e.code === DEBUG_TITLE_KEY) {
        this.returnToTitle();
        return true;
      }
      return this.host?.onKey?.(e) ?? false;
    }
    if (this.host?.onKey?.(e)) return true;
    switch (e.code) {
      case 'Tab':
        this.cycleHighlight(e.shiftKey ? -1 : 1);
        return true;
      case 'KeyE':
        this.useHighlighted();
        return true;
      case DEBUG_TITLE_KEY:
        this.returnToTitle();
        return true;
      case DEBUG_PAUSE_KEY:
        this.paused = !this.paused;
        return true;
      default:
        return false;
    }
  }

  onCycle(dir: PadCycle): void {
    if (this.overlay) this.overlay.onCycle?.(dir);
    else if (!this.director) this.cycleHighlight(dir);
  }

  onAction(action: InputAction): void {
    if (this.overlay) return this.overlay.onAction(action);
    if (this.director) return this.director.onAction(action);
    if (this.talk) {
      if (action === 'confirm') this.advanceTalk();
      else if (action === 'back') this.closeTalk();
      return;
    }
    if (action === 'confirm') {
      if (this.examine && this.examineActions.length) this.runExamineAction(0);
      else if (this.highlighted >= 0) this.useHighlighted();
      else this.closeExamine();
    } else if (action === 'back') {
      if (this.examine) this.closeExamine();
      else this.highlighted = -1;
    }
    // Directions are read as held state in update().
  }

  private onPointerMove(e: PointerEvent): void {
    if (this.director) {
      if (this.root) this.root.style.cursor = 'default';
      return;
    }
    const p = this.pointerWorld(e);
    const person = this.talkTargetAt(p);
    const hot = person ? null : this.hotspotAt(p);
    const exit = hot || person ? null : this.exitAt(this.pixelCentre(p));
    if (this.root) this.root.style.cursor = hot || person ? this.cursorForExamine() : exit ? 'pointer' : 'default';
    if (!this.options.placeholder) this.showHoverLabel(exit);
  }

  private onPointerDown(e: PointerEvent): void {
    if (e.button !== 0 || this.leaving) return;
    e.preventDefault();
    if (this.director) {
      this.director.onPointer?.(true);
      return;
    }
    if (this.talk) {
      this.advanceTalk();
      return;
    }
    const p = this.pointerWorld(e);
    this.closeExamine();
    this.highlighted = -1;
    const person = this.talkTargetAt(p);
    const hot = person ? null : this.hotspotAt(p);
    const exit = hot || person ? null : this.exitAt(this.pixelCentre(p));
    if (person) this.walkToTalk(person);
    else if (hot) this.walkToExamine(hot);
    else if (exit) this.walkToExit(exit);
    else this.orderMoveTo(p);
  }

  /** A person (or talkable prop) under the pointer: an opaque pixel of their sprite. */
  private talkTargetAt(p: Point): Target | null {
    const sheet = (this.sheetAlpha ??= pixels(this.game.assets.heroSheet));
    const sheetW = this.game.assets.heroSheet.width;
    // Nearest first (largest feet y), as they are drawn on top.
    const people = [...this.cast.values()].filter((c) => c.actor.visible && c.talk).sort((a, b) => b.actor.pos.y - a.actor.pos.y);
    for (const c of people) {
      const a = c.actor;
      const frame = frameAt(directionalAnimation(a.sprite, 'idle', a.facing), a.time);
      const x = Math.floor(p.x) - (Math.round(a.pos.x) - a.sprite.anchor.x);
      const y = Math.floor(p.y) - (Math.round(a.pos.y) - a.sprite.anchor.y);
      if (x < 0 || y < 0 || x >= frame.w || y >= frame.h) continue;
      if (sheet[((frame.y + y) * sheetW + frame.x + x) * 4 + 3]! > 0) return { kind: 'npc', id: a.id };
    }
    for (const t of [...this.talkProps].sort((a, b) => b.prop.baseY - a.prop.baseY)) {
      const img = this.scene.props.get(t.prop.id);
      if (!img) continue;
      const x = Math.floor(p.x) - Math.round(t.prop.x);
      const y = Math.floor(p.y) - Math.round(t.prop.y);
      if (x < 0 || y < 0 || x >= img.width || y >= img.height) continue;
      let alpha = this.propAlpha.get(t.prop.id);
      if (!alpha) this.propAlpha.set(t.prop.id, (alpha = pixels(img)));
      if (alpha[(y * img.width + x) * 4 + 3]! > 0) return { kind: 'prop', prop: t.prop, talk: t.talk };
    }
    return null;
  }

  /** Pointer → world pixel (whole pixels: the pixel under the cursor). */
  private pointerWorld(e: PointerEvent): Point {
    const l = this.game.display.clientToLogical(e.clientX, e.clientY);
    return this.camera.screenToWorld({ x: Math.floor(l.x), y: Math.floor(l.y) });
  }

  private pixelCentre(p: Point): Point {
    return { x: p.x + 0.5, y: p.y + 0.5 };
  }

  private hotspotAt(p: Point): SceneHotspot | null {
    const c = this.pixelCentre(p);
    const hs = this.data.hotspots;
    for (let i = hs.length - 1; i >= 0; i--) if (pointInPolygon(c, hs[i]!.polygon)) return hs[i]!;
    return null;
  }

  private exitAt(p: Point): SceneExit | null {
    return this.data.exits.find((x) => pointInPolygon(p, x.polygon)) ?? null;
  }

  private cursorForExamine(): string {
    const vp = this.game.display.viewport;
    const s = vp.scale / (window.devicePixelRatio || 1);
    if (s !== this.cursorScale) {
      this.cursorScale = s;
      this.examineCursor = bitmapCursor(EXAMINE_CURSOR, EXAMINE_CURSOR_PALETTE, s);
    }
    return this.examineCursor;
  }

  private cycleHighlight(dir: number): void {
    const n = this.targets.length;
    if (!n) return;
    this.highlighted = this.highlighted < 0 ? (dir > 0 ? 0 : n - 1) : (this.highlighted + dir + n) % n;
    const t = this.targets[this.highlighted];
    if (!this.options.placeholder) this.showHoverLabel(t?.kind === 'exit' ? t.exit : null);
  }

  private useHighlighted(): void {
    const t = this.targets[this.highlighted];
    if (!t) return;
    if (t.kind === 'hotspot') this.walkToExamine(t.hotspot);
    else if (t.kind === 'exit') this.walkToExit(t.exit);
    else this.walkToTalk(t);
  }

  // ---- Orders -----------------------------------------------------------

  private cancelOrders(): void {
    this.hero.path = [];
    this.hero.walking = false;
    this.marker = null;
    this.pendingExamine = null;
    this.pendingExit = null;
    this.pendingTalk = null;
  }

  /** Click on the floor: walk there (or to the nearest reachable point). */
  orderMoveTo(target: Point): void {
    this.pendingExamine = null;
    this.pendingExit = null;
    this.pendingTalk = null;
    const dest = this.planRoute(target);
    // The marker shows only while there is somewhere to walk.
    this.marker = dest && this.hero.path.length ? dest : null;
  }

  private walkToExamine(hot: SceneHotspot): void {
    this.closeExamine();
    this.marker = null;
    this.pendingExit = null;
    this.pendingTalk = null;
    this.pendingExamine = hot;
    // Already there (or nowhere to go): examine from where he stands.
    if (!this.planRoute(hot.interactPoint)) this.arrive();
  }

  /** Walk into an exit (to its middle, or as close as the floor allows). */
  walkToExit(exit: SceneExit): void {
    this.closeExamine();
    this.pendingExamine = null;
    this.pendingTalk = null;
    this.pendingExit = exit;
    const dest = this.planRoute(centroid(exit.polygon));
    this.marker = dest && this.hero.path.length ? dest : null;
    if (!dest) this.arrive();
  }

  /** Walk up to a person (or talkable prop), then talk. */
  private walkToTalk(t: Target): void {
    this.closeExamine();
    this.marker = null;
    this.pendingExamine = null;
    this.pendingExit = null;
    this.pendingTalk = t;
    const feet = this.talkPoint(t);
    if (inTalkRange(this.hero.pos, feet)) return this.arrive();
    // Stop beside them, not on top of them: the nearest reachable spot on a
    // ring around their feet, else as close as the floor allows.
    for (const spot of talkSpots(this.mask, feet, this.hero.pos)) {
      if (resolveDestination(this.grid, this.hero.pos, spot)?.exact && this.planRoute(spot)) return;
    }
    if (!this.planRoute(feet)) this.arrive();
  }

  /** Where a talk target stands (their feet; the route ends beside them). */
  private talkPoint(t: Target): Point {
    if (t.kind === 'npc') return this.actor(t.id).pos;
    if (t.kind === 'prop') {
      const img = this.scene.props.get(t.prop.id);
      return { x: t.prop.x + (img?.width ?? 0) / 2, y: t.prop.baseY };
    }
    return this.hero.pos;
  }

  /** Walk to a hotspot and examine it, as if clicked (for tests / debugging). */
  examineHotspot(id: string): boolean {
    const hot = this.data.hotspots.find((h) => h.id === id);
    if (!hot) return false;
    this.walkToExamine(hot);
    return true;
  }

  /** Talk to someone by cast id or prop id, as if clicked (for tests / debugging). */
  talkTo(id: string): boolean {
    const t = this.targets.find((x) => (x.kind === 'npc' && x.id === id) || (x.kind === 'prop' && x.prop.id === id));
    if (!t) return false;
    this.walkToTalk(t);
    return true;
  }

  /** Set the hero's path; returns the destination actually used. */
  private planRoute(target: Point): Point | null {
    const dest = resolveDestination(this.grid, this.hero.pos, target);
    if (!dest) return null;
    const path = findPath(this.grid, this.hero.pos, dest.point);
    if (!path) return null;
    this.hero.path = path;
    if (!path.length) this.arrive();
    return dest.point;
  }

  private arrive(): void {
    this.hero.path = [];
    this.marker = null;
    const hot = this.pendingExamine;
    const exit = this.pendingExit;
    const talk = this.pendingTalk;
    this.pendingExamine = null;
    this.pendingExit = null;
    this.pendingTalk = null;
    if (talk) {
      const c = this.talkPoint(talk);
      this.hero.facing = directionFromVector(c.x - this.hero.pos.x, c.y - this.hero.pos.y, this.hero.facing);
      const line = talk.kind === 'npc' ? this.cast.get(talk.id)?.talk : talk.kind === 'prop' ? talk.talk : null;
      if (line) this.showTalk(line);
    } else if (hot) {
      const c = centroid(hot.polygon);
      this.hero.facing = directionFromVector(c.x - this.hero.pos.x, c.y - this.hero.pos.y, this.hero.facing);
      this.showHotspot(hot);
    } else if (exit) {
      // Walking in triggers the exit in checkExits(); this covers standing in
      // it already, or an exit whose polygon the floor doesn't quite reach.
      if (this.exitInside === exit.id || !pointInPolygon(this.hero.pos, exit.polygon)) this.useExit(exit);
    }
  }

  // ---- Update -----------------------------------------------------------

  update(dt: number): void {
    if (this.fadeDir !== 0) {
      this.fade = Math.max(0, Math.min(1, this.fade + (this.fadeDir * dt) / EXIT_FADE));
      if (this.fadeDir < 0 && this.fade === 0) this.fadeDir = 0;
    }
    this.clock += dt;
    if (this.overlay) return this.overlay.update(dt);
    if (this.paused) return;
    this.dialogue?.update(dt);
    for (const c of this.cast.values()) c.actor.time += dt;
    if (this.director) {
      this.hero.time += dt;
      this.director.update(dt);
      this.camera.follow(this.hero.pos);
      this.tickAmbient(dt);
      return;
    }
    if (this.leaving) return;
    const h = this.hero;
    h.time += dt;
    if (this.talk) {
      this.talk.tw.update(dt);
      this.dialogue?.setShown(this.talk.tw.shown, this.talk.tw.done);
    }

    const before = { ...h.pos };
    const dir = snapTo8(this.game.input.moveVector());
    if (dir) {
      // Direct control cancels any order and dismisses text.
      h.path = [];
      this.marker = null;
      this.pendingExamine = null;
      this.pendingExit = null;
      this.pendingTalk = null;
      this.closeExamine();
      this.closeTalk();
      const next = moveWithCollision(this.mask, h.pos, dir.x * WALK_SPEED * dt, dir.y * WALK_SPEED * dt);
      h.walking = next.x !== h.pos.x || next.y !== h.pos.y;
      if (h.walking) h.facing = directionFromVector(next.x - h.pos.x, next.y - h.pos.y, h.facing);
      h.pos = next;
    } else if (h.path.length) {
      const r = followPath(h.pos, h.path, WALK_SPEED * dt);
      h.pos = r.pos;
      h.path = r.path;
      h.walking = true;
      if (r.heading) h.facing = directionFromVector(r.heading.x, r.heading.y, h.facing);
      if (!r.path.length) this.arrive();
    } else {
      h.walking = false;
    }

    if (this.examine && !this.examine.sticky) {
      this.examine.age += dt;
      if (this.examine.age >= EXAMINE_TIMEOUT) this.closeExamine();
    }

    this.checkExits();
    this.camera.follow(h.pos);
    this.tickAmbient(dt);
    const moved = Math.hypot(h.pos.x - before.x, h.pos.y - before.y);
    if (moved > 0 && !this.leaving && !this.overlay) this.host?.walked?.(h.pos, moved);
  }

  private tickAmbient(dt: number): void {
    this.flicker?.update(dt);
    for (const g of this.glows) g.update(dt);
    this.dust?.update(dt);
    this.webs?.tick(dt);
    for (const fx of this.effects) fx.update?.(dt);
  }

  /** Entering an exit's polygon uses it once; it re-arms after stepping out. */
  private checkExits(): void {
    const exit = this.exitAt(this.hero.pos);
    if (!exit) {
      this.exitInside = null;
      return;
    }
    if (exit.id === this.exitInside) return;
    this.exitInside = exit.id;
    // On the way to examine or talk to something, a locked exit the route
    // crosses (the chapel door's spot sits in the locked door exit) stays
    // quiet; walking into it on purpose still shows its text.
    if ((this.pendingExamine || this.pendingTalk) && this.host?.exitLock(exit)) return;
    this.useExit(exit);
  }

  private useExit(exit: SceneExit): void {
    if (this.leaving) return;
    const lock = this.host ? this.host.exitLock(exit) : null;
    if (lock) {
      this.hero.path = [];
      this.marker = null;
      this.showText(`exit:${exit.id}`, lock, exit.polygon);
      return;
    }
    this.takeExit(exit);
  }

  private takeExit(exit: SceneExit): void {
    this.leaving = true;
    this.closeExamine();
    this.hero.walking = false;
    this.fadeDir = 1;
    const g = this.game;
    const go = (): Promise<void> =>
      this.host
        ? this.host.leave(exit)
        : ExplorationScene.create(g, exit.target, { spawn: exit.spawn ? { at: exit.spawn, facing: exit.facing } : undefined, fadeIn: true }).then(
            (next) => g.scenes.switchTo(next),
          );
    // Load while the screen fades; switch once both are done.
    const faded = new Promise<void>((resolve) => setTimeout(resolve, this.game.ambientMotion ? EXIT_FADE * 1000 : 0));
    Promise.all([faded, go()]).catch((err: unknown) => {
      console.error(`Exit "${exit.id}" failed`, err);
      this.leaving = false;
      this.fadeDir = -1;
    });
  }

  private returnToTitle(): void {
    this.game.scenes.switchTo(new TitleScene(this.game));
  }

  /** Debug: put the hero somewhere (no exit fires until he steps out of it). */
  placeHero(at: Point): void {
    this.hero.pos = { ...at };
    this.hero.path = [];
    this.exitInside = this.exitAt(at)?.id ?? null;
  }

  // ---- Render -----------------------------------------------------------

  render(ctx: CanvasRenderingContext2D): void {
    if (this.overlay) {
      this.overlay.render(ctx);
      return;
    }
    const s = this.scene;
    const data = this.data;
    ctx.save();
    ctx.imageSmoothingEnabled = false;
    ctx.fillStyle = '#050505';
    ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    ctx.translate(-this.camera.x, -this.camera.y);

    // 1. Background (with effects painted on it, and flames not on a prop).
    ctx.drawImage(s.background, 0, 0);
    for (const fx of this.effects) fx.renderBackground?.(ctx);
    this.renderFlames(ctx, '', null);

    // 2. Props and the hero, back to front: a prop covers the hero when its
    //    baseY is below his feet. Foreground props (chandeliers) go on top.
    const drawProp = (p: SceneData['props'][number]) => (c: CanvasRenderingContext2D) => {
      const img = s.props.get(p.id);
      const off = this.propOffset(p.id);
      if (img) c.drawImage(img, Math.round(p.x) + off.x, Math.round(p.y) + off.y);
      this.renderFlames(c, p.id, off);
    };
    const mask = s.walkMask;
    const walkable = (x: number, y: number) => mask.isWalkable(x, y);
    // Floor props (steps) go first: actors stand on them, never behind.
    for (const p of data.props) if (p.floor && !p.foreground) drawProp(p)(ctx);
    const drawables: Drawable[] = data.props
      .filter((p) => !p.foreground && !p.floor)
      .map((p) => {
        const width = s.props.get(p.id)?.width ?? 0;
        return { baseY: propDepthAt(walkable, { ...p, width }, this.hero.pos.x), layer: 0, draw: drawProp(p) };
      });
    for (const c of this.cast.values()) {
      const a = c.actor;
      if (a.visible) drawables.push({ baseY: a.pos.y, layer: 1, draw: (cx) => this.drawActor(cx, a, false) });
    }
    if (this.hero.visible) drawables.push({ baseY: this.hero.pos.y, layer: 1, draw: (c) => this.drawActor(c, this.hero, !this.director) });
    for (const d of depthSort(drawables)) d.draw(ctx);
    for (const p of data.props) if (p.foreground) drawProp(p)(ctx);

    // 3. Foreground layer (webs), always over the hero.
    if (this.webs) ctx.drawImage(this.webs.canvas, 0, 0);
    else if (s.foreground) ctx.drawImage(s.foreground, 0, 0);

    // 4. Ambient light.
    for (const g of this.glows) g.render(ctx);
    this.dust?.render(ctx);

    // 5. UI in the pixel buffer: keyboard highlight, move and quest markers.
    if (!this.director) {
      const t = this.targets[this.highlighted];
      if (t?.kind === 'hotspot' || t?.kind === 'exit') {
        ctx.fillStyle = data.ui.moveMarker.color;
        const poly = t.kind === 'hotspot' ? t.hotspot.polygon : t.exit.polygon;
        for (const p of polygonOutlinePixels(poly)) ctx.fillRect(p.x, p.y, 1, 1);
      } else if (t) {
        const at = this.talkPoint(t);
        drawBitmap(ctx, this.ring, { x: Math.round(at.x), y: Math.round(at.y) }, { O: data.ui.moveMarker.color, i: data.ui.selectionCircle.inner });
      }
      if (this.marker) {
        drawBitmap(ctx, MOVE_MARKER, this.marker, { T: data.ui.moveMarker.color, r: data.ui.moveMarker.ring });
      }
      this.drawObjectiveMarker(ctx);
    }
    ctx.restore();

    this.director?.render(ctx);
    this.dialogue?.render(ctx);

    if (this.fade > 0) {
      ctx.fillStyle = `rgba(0, 0, 0, ${this.fade})`;
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    }
  }

  private renderFlames(ctx: CanvasRenderingContext2D, group: string, offset: Point | null): void {
    const idx = this.flameGroups.get(group);
    if (idx && this.flicker) this.flicker.renderSome(ctx, idx, offset ?? undefined);
  }

  private propOffset(id: string): Point {
    let x = 0;
    let y = 0;
    for (const fx of this.effects) {
      const o = fx.propOffset?.(id);
      if (o) {
        x += o.x;
        y += o.y;
      }
    }
    return { x, y };
  }

  /** Hero or cast member, tinted by the light map at their feet. */
  private drawActor(ctx: CanvasRenderingContext2D, a: SceneActor, ring: boolean): void {
    const feet = { x: Math.round(a.pos.x), y: Math.round(a.pos.y) };
    if (ring) {
      const sel = this.data.ui.selectionCircle;
      drawBitmap(ctx, this.ring, feet, { O: sel.outer, i: sel.inner });
    }
    const anim = directionalAnimation(a.sprite, a.walking ? 'walk' : 'idle', a.facing);
    const frame = frameAt(anim, a.time);
    let level = this.tinter.levelAt(feet.x, feet.y);
    for (const fx of this.effects) if (fx.lightScale) level *= fx.lightScale(feet.x, feet.y);
    drawFrameAtFeet(ctx, this.tinter.sheetForLevel(level), a.sprite, frame, feet);
  }

  /** Gold arrow over the exit the current quest points to; bobs 1 px. */
  private drawObjectiveMarker(ctx: CanvasRenderingContext2D): void {
    const id = this.host?.objectiveExit?.();
    const exit = id ? this.data.exits.find((e) => e.id === id) : undefined;
    if (!exit) return;
    const b = polygonBounds(exit.polygon);
    const c = centroid(exit.polygon);
    const bob = this.game.ambientMotion && Math.floor(this.clock / 0.5) % 2 === 1 ? 1 : 0;
    drawBitmap(ctx, OBJECTIVE_MARKER, { x: Math.round(c.x), y: Math.round(b.y) - 4 + bob }, { g: '#C9A961', d: '#3E1E1A' });
  }

  // ---- Talk -------------------------------------------------------------

  private showTalk(line: TalkLine): void {
    if (!this.dialogue) return;
    this.closeExamine();
    this.dialogue.showLine(this.speakerFor(line), line.text);
    const tw = new Typewriter(this.dialogue.wrap(line.text, line.portrait !== null).join(' '));
    this.talk = { tw };
    this.dialogueLine = line.text;
  }

  /** Finish typing, or close the box. */
  private advanceTalk(): void {
    const t = this.talk;
    if (!t) return;
    if (!t.tw.done) {
      t.tw.complete();
      this.dialogue?.setShown(t.tw.shown, true);
    } else this.closeTalk();
  }

  private closeTalk(): void {
    if (!this.talk) return;
    this.talk = null;
    this.dialogueLine = null;
    this.dialogue?.hide();
  }

  // ---- DOM UI -----------------------------------------------------------

  private showLocationCard(): void {
    if (!this.root) return;
    const placeholder = this.options.placeholder === true;
    const card = el('div', { className: `game-box location-card${placeholder ? ' is-centred' : ''}`, attrs: { role: 'status' } }, [
      el('p', { className: 'location-name', text: this.data.name }),
    ]);
    const note = this.host?.locationNote?.() ?? null;
    const subtitle = [this.data.subtitle, note].filter(Boolean).join(' · ');
    if (subtitle) card.append(el('p', { className: 'location-subtitle', text: subtitle }));
    if (!placeholder) {
      card.style.setProperty('--fade', `${CARD_FADE}s`);
      card.style.setProperty('--hold', `${CARD_HOLD}s`);
      card.addEventListener('animationend', () => card.remove());
    }
    this.root.append(card);
  }

  private exitLabelText(exit: SceneExit): string {
    return exit.label ?? exit.target;
  }

  /** Label for one exit, placed above its polygon in logical pixels. */
  private placeLabel(label: HTMLElement, poly: Polygon): void {
    if (!this.root) return;
    const b = polygonBounds(poly);
    const s = this.camera.worldToScreen({ x: b.x + b.w / 2, y: b.y });
    label.style.setProperty('--x', String(Math.round(s.x)));
    label.style.setProperty('--y', String(Math.round(s.y)));
  }

  private showHoverLabel(exit: SceneExit | null): void {
    if (!exit) {
      this.hoverLabel?.remove();
      this.hoverLabel = null;
      return;
    }
    if (!this.root) return;
    if (!this.hoverLabel) {
      this.hoverLabel = el('p', { className: 'exit-label is-hover' });
      this.root.append(this.hoverLabel);
    }
    this.hoverLabel.textContent = this.exitLabelText(exit);
    this.placeLabel(this.hoverLabel, exit.polygon);
  }

  private showAllExitLabels(): void {
    for (const exit of this.data.exits) {
      const label = el('p', { className: 'exit-label', text: this.exitLabelText(exit), attrs: { 'aria-hidden': 'true' } });
      this.root?.append(label);
      this.placeLabel(label, exit.polygon);
    }
  }

  private showHotspot(hot: SceneHotspot): void {
    this.showText(`hot:${hot.id}`, hot.examine, hot.polygon, this.host?.hotspotActions?.(hot) ?? []);
  }

  /** Examine-style box over `anchor` (a hotspot, or an exit for lock texts). */
  private showText(key: string, text: string, anchor: Polygon, actions: HotspotAction[] = []): void {
    if (!this.root) return;
    this.closeExamine();
    const box = el('div', { className: 'game-box examine-box', attrs: { role: 'status', 'aria-live': 'polite' } }, [el('p', { text })]);
    this.examineActions = actions;
    if (actions.length) {
      const row = el('div', { className: 'examine-actions' });
      actions.forEach((a, i) => {
        const b = el('button', { className: 'examine-action', text: a.label, attrs: { type: 'button' } });
        b.addEventListener('pointerdown', (e) => e.stopPropagation());
        b.addEventListener('click', () => this.runExamineAction(i));
        row.append(b);
      });
      box.append(row);
    }
    this.root.append(box);
    // Measure in logical pixels, then place it above the anchor, on screen.
    const ui = this.game.display.ui.getBoundingClientRect();
    const r = box.getBoundingClientRect();
    const size = { w: Math.ceil((r.width / ui.width) * LOGICAL_WIDTH), h: Math.ceil((r.height / ui.height) * LOGICAL_HEIGHT) };
    const b = polygonBounds(anchor);
    const at = placeExamineBox({ ...b, ...this.camera.worldToScreen(b) }, size, { w: LOGICAL_WIDTH, h: LOGICAL_HEIGHT });
    box.style.setProperty('--x', String(at.x));
    box.style.setProperty('--y', String(at.y));
    box.classList.add('is-placed');
    this.examine = { key, el: box, age: 0, text, sticky: actions.length > 0 };
    this.examineAnchor = anchor;
  }

  private examineAnchor: Polygon | null = null;

  private runExamineAction(i: number): void {
    const action = this.examineActions[i];
    const ex = this.examine;
    if (!action || !ex) return;
    const after = action.run();
    if (after && this.examineAnchor) this.showText(ex.key, after, this.examineAnchor);
    else this.closeExamine();
  }

  private closeExamine(): void {
    this.examine?.el.remove();
    this.examine = null;
    this.examineActions = [];
  }

  /** Labels of the examine box's buttons (for tests / debugging). */
  get examineActionLabels(): string[] {
    return this.examineActions.map((a) => a.label);
  }
}

/** Objective marker: a gold arrow pointing down at the exit (origin = its tip). */
const OBJECTIVE_MARKER: Bitmap = {
  origin: { x: 3, y: 5 },
  rows: ['ddddddd', 'dgggggd', '.dgggd.', '..dgd..', '...d...', '.......'],
};

function hashString(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}
