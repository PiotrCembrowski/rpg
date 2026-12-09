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
import { depthSort, type Drawable } from './depth';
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
import { loadScene, type LoadedScene } from './sceneRegistry';
import type { Point, SceneExit, SceneHotspot } from './sceneTypes';

/** How long an examine box stays up on its own. */
export const EXAMINE_TIMEOUT = 8;
/** Location card: fade in, hold, fade out (seconds). */
const CARD_FADE = 0.4;
const CARD_HOLD = 3;

/** Debug keys: F9 → back to the title screen, F8 → pause/step updates. */
export const DEBUG_TITLE_KEY = 'F9';
export const DEBUG_PAUSE_KEY = 'F8';

export interface SpawnOverride {
  readonly at: Point;
  readonly facing?: Direction8;
}

interface HeroState {
  pos: Point;
  facing: Direction8;
  path: Point[];
  walking: boolean;
  time: number;
}

/**
 * A pre-rendered, angled exploration scene driven by a scene.json:
 * background, depth-sorted props and hero, foreground webs, ambient effects,
 * click-to-move on the walk mask, and examinable hotspots.
 */
export class ExplorationScene implements Scene {
  /** Load a scene's assets, then build it. */
  static async create(game: GameContext, sceneId: string, spawn?: SpawnOverride): Promise<ExplorationScene> {
    return new ExplorationScene(game, await loadScene(sceneId), spawn);
  }

  private readonly grid: NavGrid;
  private readonly camera: Camera;
  private readonly tinter: LightTinter;
  private readonly heroSprite: HeroSprite;
  private readonly ring: Bitmap;
  private readonly hero: HeroState;
  private marker: Point | null = null;
  private pendingExamine: SceneHotspot | null = null;
  private highlighted = -1;
  private examine: { hotspot: SceneHotspot; el: HTMLElement; age: number } | null = null;
  private paused = false;
  private leaving = false;

  private readonly flicker: CandleFlicker | null = null;
  private readonly glow: CandleGlow | null = null;
  private readonly dust: MoonbeamDust | null = null;
  private readonly webs: WebBreath | null = null;

  private root: HTMLElement | null = null;
  private cursorScale = 0;
  private examineCursor = 'pointer';

  private constructor(
    private readonly game: GameContext,
    private readonly scene: LoadedScene,
    spawn?: SpawnOverride,
  ) {
    const data = scene.entry.data;
    this.grid = new NavGrid(scene.walkMask);
    this.camera = new Camera(LOGICAL_WIDTH, LOGICAL_HEIGHT, data.logicalSize.w, data.logicalSize.h);
    const sprite = game.heroSprites.get(data.player.hero);
    if (!sprite) throw new Error(`No sprite for hero ${data.player.hero}`);
    this.heroSprite = sprite;
    this.tinter = new LightTinter(game.assets.heroSheet, scene.lightMap);
    this.ring = selectionRing(data.ui.selectionCircle.w, data.ui.selectionCircle.h);
    this.hero = {
      pos: { ...(spawn?.at ?? data.player.start) },
      facing: spawn?.facing ?? data.player.facing,
      path: [],
      walking: false,
      time: 0,
    };
    this.camera.follow(this.hero.pos);

    if (game.ambientMotion) {
      const rng = createRng(hashString(data.id));
      if (data.lights.candles.length) this.flicker = new CandleFlicker(data.lights.candles, rng);
      if (data.lights.candleGlow) this.glow = new CandleGlow(data.lights.candleGlow, rng);
      if (data.lights.moonbeam) this.dust = new MoonbeamDust(data.lights.moonbeam, rng);
      if (scene.foreground) this.webs = new WebBreath(scene.foreground, rng);
    }
  }

  get data() {
    return this.scene.entry.data;
  }

  /** Feet position (for tests / debugging). */
  get heroPosition(): Point {
    return this.hero.pos;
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
        text: 'Arrow keys or WASD walk. Tab chooses something to examine, Enter or E examines it, Escape closes the text.',
      }),
    );
    root.addEventListener('pointermove', (e) => this.onPointerMove(e));
    root.addEventListener('pointerdown', (e) => this.onPointerDown(e));
    root.addEventListener('contextmenu', (e) => e.preventDefault());
    this.game.display.ui.append(root);
    this.root = root;
    this.showLocationCard();
    root.focus({ preventScroll: true });
  }

  exit(): void {
    this.root?.remove();
    this.root = null;
    this.examine = null;
  }

  // ---- Input ------------------------------------------------------------

  onKey(e: KeyboardEvent): boolean {
    switch (e.code) {
      case 'Tab':
        this.cycleHighlight(e.shiftKey ? -1 : 1);
        return true;
      case 'KeyE':
        this.examineHighlighted();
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
    this.cycleHighlight(dir);
  }

  onAction(action: InputAction): void {
    if (action === 'confirm') {
      if (this.highlighted >= 0) this.examineHighlighted();
      else this.closeExamine();
    } else if (action === 'back') {
      if (this.examine) this.closeExamine();
      else this.highlighted = -1;
    }
    // Directions are read as held state in update().
  }

  private onPointerMove(e: PointerEvent): void {
    const hot = this.hotspotAt(this.pointerWorld(e));
    if (this.root) this.root.style.cursor = hot ? this.cursorForExamine() : 'default';
  }

  private onPointerDown(e: PointerEvent): void {
    if (e.button !== 0) return;
    e.preventDefault();
    const p = this.pointerWorld(e);
    this.closeExamine();
    this.highlighted = -1;
    const hot = this.hotspotAt(p);
    if (hot) this.walkToExamine(hot);
    else this.orderMoveTo(p);
  }

  /** Pointer → world pixel (whole pixels: the pixel under the cursor). */
  private pointerWorld(e: PointerEvent): Point {
    const l = this.game.display.clientToLogical(e.clientX, e.clientY);
    return this.camera.screenToWorld({ x: Math.floor(l.x), y: Math.floor(l.y) });
  }

  private hotspotAt(p: Point): SceneHotspot | null {
    const c = { x: p.x + 0.5, y: p.y + 0.5 };
    const hs = this.data.hotspots;
    for (let i = hs.length - 1; i >= 0; i--) if (pointInPolygon(c, hs[i]!.polygon)) return hs[i]!;
    return null;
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
    const n = this.data.hotspots.length;
    if (!n) return;
    this.highlighted = this.highlighted < 0 ? (dir > 0 ? 0 : n - 1) : (this.highlighted + dir + n) % n;
  }

  private examineHighlighted(): void {
    const hot = this.data.hotspots[this.highlighted];
    if (hot) this.walkToExamine(hot);
  }

  // ---- Orders -----------------------------------------------------------

  /** Click on the floor: walk there (or to the nearest reachable point). */
  orderMoveTo(target: Point): void {
    this.pendingExamine = null;
    const dest = this.planRoute(target);
    // The marker shows only while there is somewhere to walk.
    this.marker = dest && this.hero.path.length ? dest : null;
  }

  private walkToExamine(hot: SceneHotspot): void {
    this.closeExamine();
    this.marker = null;
    this.pendingExamine = hot;
    // Already there (or nowhere to go): examine from where he stands.
    if (!this.planRoute(hot.interactPoint)) this.arrive();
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
    this.pendingExamine = null;
    if (hot) {
      const c = centroid(hot.polygon);
      this.hero.facing = directionFromVector(c.x - this.hero.pos.x, c.y - this.hero.pos.y, this.hero.facing);
      this.showExamine(hot);
    }
  }

  // ---- Update -----------------------------------------------------------

  update(dt: number): void {
    if (this.paused || this.leaving) return;
    const h = this.hero;
    h.time += dt;

    const dir = snapTo8(this.game.input.moveVector());
    if (dir) {
      // Direct control cancels any order and dismisses text.
      h.path = [];
      this.marker = null;
      this.pendingExamine = null;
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

    if (this.examine) {
      this.examine.age += dt;
      if (this.examine.age >= EXAMINE_TIMEOUT) this.closeExamine();
    }

    this.checkExits();
    this.camera.follow(h.pos);
    this.flicker?.update(dt);
    this.glow?.update(dt);
    this.dust?.update(dt);
    this.webs?.tick(dt);
  }

  private checkExits(): void {
    const exit = this.data.exits.find((x) => pointInPolygon(this.hero.pos, x.polygon));
    if (exit) this.takeExit(exit);
  }

  /** Hook for scene transitions (no scene has exits yet). */
  private takeExit(exit: SceneExit): void {
    if (this.leaving) return;
    this.leaving = true;
    const g = this.game;
    ExplorationScene.create(g, exit.target, exit.spawn ? { at: exit.spawn, facing: exit.facing } : undefined)
      .then((next) => g.scenes.switchTo(next))
      .catch((err: unknown) => {
        console.error(`Exit "${exit.id}" failed`, err);
        this.leaving = false;
      });
  }

  private returnToTitle(): void {
    this.game.scenes.switchTo(new TitleScene(this.game));
  }

  // ---- Render -----------------------------------------------------------

  render(ctx: CanvasRenderingContext2D): void {
    const s = this.scene;
    const data = this.data;
    ctx.save();
    ctx.imageSmoothingEnabled = false;
    ctx.fillStyle = '#050505';
    ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    ctx.translate(-this.camera.x, -this.camera.y);

    // 1. Background.
    ctx.drawImage(s.background, 0, 0);

    // 2. Props and the hero, back to front.
    const drawables: Drawable[] = data.props.map((p) => ({
      baseY: p.baseY,
      layer: 0,
      draw: (c) => {
        const img = s.props.get(p.id);
        if (img) c.drawImage(img, Math.round(p.x), Math.round(p.y));
      },
    }));
    drawables.push({ baseY: this.hero.pos.y, layer: 1, draw: (c) => this.drawHero(c) });
    for (const d of depthSort(drawables)) d.draw(ctx);

    // 3. Foreground webs, always over the hero.
    if (this.webs) ctx.drawImage(this.webs.canvas, 0, 0);
    else if (s.foreground) ctx.drawImage(s.foreground, 0, 0);

    // 4. Ambient effects.
    this.glow?.render(ctx);
    this.flicker?.render(ctx);
    this.dust?.render(ctx);

    // 5. UI in the pixel buffer: keyboard highlight and move marker.
    const hot = data.hotspots[this.highlighted];
    if (hot) {
      ctx.fillStyle = data.ui.moveMarker.color;
      for (const p of polygonOutlinePixels(hot.polygon)) ctx.fillRect(p.x, p.y, 1, 1);
    }
    if (this.marker) {
      drawBitmap(ctx, MOVE_MARKER, this.marker, { T: data.ui.moveMarker.color, r: data.ui.moveMarker.ring });
    }
    ctx.restore();
  }

  private drawHero(ctx: CanvasRenderingContext2D): void {
    const h = this.hero;
    const feet = { x: Math.round(h.pos.x), y: Math.round(h.pos.y) };
    const sel = this.data.ui.selectionCircle;
    drawBitmap(ctx, this.ring, feet, { O: sel.outer, i: sel.inner });
    const anim = directionalAnimation(this.heroSprite, h.walking ? 'walk' : 'idle', h.facing);
    const frame = frameAt(anim, h.time);
    drawFrameAtFeet(ctx, this.tinter.sheetFor(feet.x, feet.y), this.heroSprite, frame, feet);
  }

  // ---- DOM UI -----------------------------------------------------------

  private showLocationCard(): void {
    if (!this.root) return;
    const card = el('div', { className: 'game-box location-card', attrs: { role: 'status' } }, [
      el('p', { className: 'location-name', text: this.data.name }),
    ]);
    if (this.data.subtitle) card.append(el('p', { className: 'location-subtitle', text: this.data.subtitle }));
    card.style.setProperty('--fade', `${CARD_FADE}s`);
    card.style.setProperty('--hold', `${CARD_HOLD}s`);
    card.addEventListener('animationend', () => card.remove());
    this.root.append(card);
  }

  private showExamine(hot: SceneHotspot): void {
    if (!this.root) return;
    this.closeExamine();
    const box = el('div', { className: 'game-box examine-box', attrs: { role: 'status', 'aria-live': 'polite' } }, [
      el('p', { text: hot.examine }),
    ]);
    this.root.append(box);
    // Measure in logical pixels, then place it above the hotspot, on screen.
    const ui = this.game.display.ui.getBoundingClientRect();
    const r = box.getBoundingClientRect();
    const size = { w: Math.ceil((r.width / ui.width) * LOGICAL_WIDTH), h: Math.ceil((r.height / ui.height) * LOGICAL_HEIGHT) };
    const b = polygonBounds(hot.polygon);
    const anchor = { ...b, ...this.camera.worldToScreen(b) };
    const at = placeExamineBox(anchor, size, { w: LOGICAL_WIDTH, h: LOGICAL_HEIGHT });
    box.style.setProperty('--x', String(at.x));
    box.style.setProperty('--y', String(at.y));
    box.classList.add('is-placed');
    this.examine = { hotspot: hot, el: box, age: 0 };
  }

  private closeExamine(): void {
    this.examine?.el.remove();
    this.examine = null;
  }

  /** Currently shown examine text (for tests / debugging). */
  get examineText(): string | null {
    return this.examine?.hotspot.examine ?? null;
  }
}

function hashString(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}
