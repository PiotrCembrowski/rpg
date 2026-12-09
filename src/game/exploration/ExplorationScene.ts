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
  type HeroSprite,
} from '../heroes/heroSprites';
import { TitleScene } from '../scenes/TitleScene';
import { el } from '../ui/dom';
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
import { findPath, resolveDestination } from './pathfinding';
import type { HotspotAction, Overlay, RoomEffect, RoomHost } from './roomHost';
import { loadScene, pixels, type LoadedScene } from './sceneRegistry';
import type { Point, Polygon, SceneData, SceneExit, SceneHotspot } from './sceneTypes';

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
}

interface HeroState {
  pos: Point;
  facing: Direction8;
  path: Point[];
  walking: boolean;
  time: number;
}

/** Something Tab can select: a hotspot to examine or an exit to walk to. */
type Target = { readonly kind: 'hotspot'; readonly hotspot: SceneHotspot } | { readonly kind: 'exit'; readonly exit: SceneExit };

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

  private readonly grid: NavGrid;
  private readonly camera: Camera;
  private readonly tinter: LightTinter;
  private readonly heroSprite: HeroSprite;
  private readonly ring: Bitmap;
  private readonly hero: HeroState;
  private readonly host: RoomHost | null;
  private readonly effects: readonly RoomEffect[];
  private readonly targets: readonly Target[];
  private marker: Point | null = null;
  private pendingExamine: SceneHotspot | null = null;
  private pendingExit: SceneExit | null = null;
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
    this.grid = new NavGrid(scene.walkMask);
    this.camera = new Camera(LOGICAL_WIDTH, LOGICAL_HEIGHT, data.logicalSize.w, data.logicalSize.h);
    const sprite = game.heroSprites.get(data.player.hero);
    if (!sprite) throw new Error(`No sprite for hero ${data.player.hero}`);
    this.heroSprite = sprite;
    this.tinter = new LightTinter(game.assets.heroSheet, scene.lightMap);
    this.ring = selectionRing(data.ui.selectionCircle.w, data.ui.selectionCircle.h);
    const spawn = options.spawn ?? spawnPointFor(data, null);
    this.hero = {
      pos: { ...(spawn?.at ?? { x: data.logicalSize.w / 2, y: data.logicalSize.h / 2 }) },
      facing: spawn?.facing ?? data.player.facing,
      path: [],
      walking: false,
      time: 0,
    };
    this.exitInside = this.exitAt(this.hero.pos)?.id ?? null;
    this.camera.follow(this.hero.pos);
    this.targets = [
      ...data.hotspots.map((hotspot) => ({ kind: 'hotspot' as const, hotspot })),
      ...data.exits.map((exit) => ({ kind: 'exit' as const, exit })),
    ];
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
    this.game.display.ui.append(root);
    this.root = root;
    this.showLocationCard();
    if (this.options.placeholder) this.showAllExitLabels();
    if (this.host?.openMap) {
      const host = this.host;
      const btn = el('button', { className: 'map-button', text: 'Map', attrs: { type: 'button', 'aria-keyshortcuts': 'M' } });
      btn.addEventListener('pointerdown', (e) => e.stopPropagation());
      btn.addEventListener('click', () => host.openMap?.());
      root.append(btn);
    }
    root.focus({ preventScroll: true });
  }

  exit(): void {
    this.overlay?.destroy();
    this.overlay = null;
    this.root?.remove();
    this.root = null;
    this.examine = null;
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
    else this.cycleHighlight(dir);
  }

  onAction(action: InputAction): void {
    if (this.overlay) return this.overlay.onAction(action);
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
    const p = this.pointerWorld(e);
    const hot = this.hotspotAt(p);
    const exit = hot ? null : this.exitAt(this.pixelCentre(p));
    if (this.root) this.root.style.cursor = hot ? this.cursorForExamine() : exit ? 'pointer' : 'default';
    if (!this.options.placeholder) this.showHoverLabel(exit);
  }

  private onPointerDown(e: PointerEvent): void {
    if (e.button !== 0 || this.leaving) return;
    e.preventDefault();
    const p = this.pointerWorld(e);
    this.closeExamine();
    this.highlighted = -1;
    const hot = this.hotspotAt(p);
    const exit = hot ? null : this.exitAt(this.pixelCentre(p));
    if (hot) this.walkToExamine(hot);
    else if (exit) this.walkToExit(exit);
    else this.orderMoveTo(p);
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
    else this.walkToExit(t.exit);
  }

  // ---- Orders -----------------------------------------------------------

  /** Click on the floor: walk there (or to the nearest reachable point). */
  orderMoveTo(target: Point): void {
    this.pendingExamine = null;
    this.pendingExit = null;
    const dest = this.planRoute(target);
    // The marker shows only while there is somewhere to walk.
    this.marker = dest && this.hero.path.length ? dest : null;
  }

  private walkToExamine(hot: SceneHotspot): void {
    this.closeExamine();
    this.marker = null;
    this.pendingExit = null;
    this.pendingExamine = hot;
    // Already there (or nowhere to go): examine from where he stands.
    if (!this.planRoute(hot.interactPoint)) this.arrive();
  }

  /** Walk into an exit (to its middle, or as close as the floor allows). */
  walkToExit(exit: SceneExit): void {
    this.closeExamine();
    this.pendingExamine = null;
    this.pendingExit = exit;
    const dest = this.planRoute(centroid(exit.polygon));
    this.marker = dest && this.hero.path.length ? dest : null;
    if (!dest) this.arrive();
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
    this.pendingExamine = null;
    this.pendingExit = null;
    if (hot) {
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
    if (this.overlay) return this.overlay.update(dt);
    if (this.paused || this.leaving) return;
    const h = this.hero;
    h.time += dt;

    const dir = snapTo8(this.game.input.moveVector());
    if (dir) {
      // Direct control cancels any order and dismisses text.
      h.path = [];
      this.marker = null;
      this.pendingExamine = null;
      this.pendingExit = null;
      this.closeExamine();
      const next = moveWithCollision(this.scene.walkMask, h.pos, dir.x * WALK_SPEED * dt, dir.y * WALK_SPEED * dt);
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
    const drawables: Drawable[] = data.props
      .filter((p) => !p.foreground)
      .map((p) => {
        const width = s.props.get(p.id)?.width ?? 0;
        return { baseY: propDepthAt(walkable, { ...p, width }, this.hero.pos.x), layer: 0, draw: drawProp(p) };
      });
    drawables.push({ baseY: this.hero.pos.y, layer: 1, draw: (c) => this.drawHero(c) });
    for (const d of depthSort(drawables)) d.draw(ctx);
    for (const p of data.props) if (p.foreground) drawProp(p)(ctx);

    // 3. Foreground layer (webs), always over the hero.
    if (this.webs) ctx.drawImage(this.webs.canvas, 0, 0);
    else if (s.foreground) ctx.drawImage(s.foreground, 0, 0);

    // 4. Ambient light.
    for (const g of this.glows) g.render(ctx);
    this.dust?.render(ctx);

    // 5. UI in the pixel buffer: keyboard highlight and move marker.
    const t = this.targets[this.highlighted];
    if (t) {
      ctx.fillStyle = data.ui.moveMarker.color;
      const poly = t.kind === 'hotspot' ? t.hotspot.polygon : t.exit.polygon;
      for (const p of polygonOutlinePixels(poly)) ctx.fillRect(p.x, p.y, 1, 1);
    }
    if (this.marker) {
      drawBitmap(ctx, MOVE_MARKER, this.marker, { T: data.ui.moveMarker.color, r: data.ui.moveMarker.ring });
    }
    ctx.restore();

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

  private drawHero(ctx: CanvasRenderingContext2D): void {
    const h = this.hero;
    const feet = { x: Math.round(h.pos.x), y: Math.round(h.pos.y) };
    const sel = this.data.ui.selectionCircle;
    drawBitmap(ctx, this.ring, feet, { O: sel.outer, i: sel.inner });
    const anim = directionalAnimation(this.heroSprite, h.walking ? 'walk' : 'idle', h.facing);
    const frame = frameAt(anim, h.time);
    let level = this.tinter.levelAt(feet.x, feet.y);
    for (const fx of this.effects) if (fx.lightScale) level *= fx.lightScale(feet.x, feet.y);
    drawFrameAtFeet(ctx, this.tinter.sheetForLevel(level), this.heroSprite, frame, feet);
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

function hashString(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}
