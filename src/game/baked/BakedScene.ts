import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from '../../engine/constants';
import type { InputAction, PadCycle } from '../../engine/input';
import type { Scene } from '../../engine/scene';
import { Typewriter } from '../dialogue/dialogue';
import { DialogueView } from '../dialogue/DialogueView';
import type { TalkLine } from '../exploration/actors';
import { DEBUG_PAUSE_KEY, DEBUG_TITLE_KEY, EXAMINE_TIMEOUT } from '../exploration/ExplorationScene';
import type { Overlay } from '../exploration/roomHost';
import type { GameContext } from '../GameContext';
import { TitleScene } from '../scenes/TitleScene';
import { el } from '../ui/dom';
import { FollowCamera } from './bakedCamera';
import { CHUNK, PLAYER_SPRITE, type LoadedBaked, type SpriteSource } from './bakedRegistry';
import type { BakedExit, BakedNpc, BakedSceneData, Vec3 } from './bakedTypes';
import { maskShadow, maskSprite, SHADOW_H, SHADOW_W, spriteTopLeft } from './depthMask';
import { FLICKER, flickerNoise, isWarm, LightIndex, lightTint } from './lighting';
import { defaultSpawn } from './parseBaked';
import { BODY_RADIUS, inRect, moveCircle, nearestFree, project, screenToWorldDir } from './world';

/** Walking speed, world units per second (32 units = 1 m). */
export const WALK_SPEED = 48;
export const RUN_FACTOR = 1.8;
/** Time for the feet to settle onto a new floor height (steps, the bridge deck). */
export const Z_EASE = 0.08;
/** Fade out / in through a door. */
export const DOOR_FADE = 0.25;
/** NPCs this close (and in front of the player) can be talked to. */
export const TALK_RANGE = 28;
/** cos of the widest angle between facing and an NPC that still counts as "facing them". */
const TALK_FACING = 0.35;
/** NPC idle bob: 1 px up for half of each period. */
export const BOB_PERIOD = 1.4;
/** Player walk bob: 1 px every step. */
const STEP_TIME = 0.16;
/** The camera centres on the body, not the feet. */
const CAMERA_LIFT = 28;
/** Walking this far (world units) from where a note appeared closes it. */
const NOTE_WALK_AWAY = 40;
const CARD_FADE = 0.4;
const CARD_HOLD = 3;

/** What a baked scene asks of the game around it (the manor session). */
export interface BakedHost {
  /** Lock text when the exit can't be used now, else null. */
  exitLock(exit: BakedExit): string | null;
  /** Called after the fade-out: load the next place and switch to it. Rejects on failure. */
  leave(exit: BakedExit): Promise<void>;
  /** What an NPC says, or null if they don't talk. Pure: also used to label the prompt. */
  npcLine?(npc: BakedNpc): TalkLine | null;
  /** Called once the NPC's line has been read; may act (rest the company) and return one more line. */
  afterTalk?(npc: BakedNpc): TalkLine | null;
  onKey?(e: KeyboardEvent): boolean;
  /** Extra line for the location card, e.g. "Rest point". */
  locationNote?(): string | null;
  /** The player walked `distance` world units and stands at `at` (encounters, autosave). */
  walked?(at: Vec3, distance: number): void;
}

export interface BakedOptions {
  /** Feet position to start at (default: the scene's start / door spawn). */
  readonly spawn?: Vec3;
  readonly host?: BakedHost;
  /** Fade in from black (arriving through a door). */
  readonly fadeIn?: boolean;
  /** Text shown over the player on arrival (waking after a lost fight). */
  readonly message?: string;
}

interface Figure {
  x: number;
  y: number;
  z: number;
  readonly sprite: SpriteSource;
  flip: boolean;
  /** Pixels to raise the sprite this frame (bob). */
  lift: number;
  readonly canvas: HTMLCanvasElement;
  readonly ctx: CanvasRenderingContext2D;
  readonly image: ImageData;
}

interface NpcFigure extends Figure {
  readonly npc: BakedNpc;
  readonly phase: number;
}

interface PlayerFigure extends Figure {
  zTarget: number;
  /** Last walking direction (world, unit length). */
  face: { x: number; y: number };
  walking: boolean;
  walkTime: number;
}

function figure(sprite: SpriteSource, p: Vec3): Figure {
  const canvas = document.createElement('canvas');
  canvas.width = sprite.width;
  canvas.height = sprite.height;
  const ctx = canvas.getContext('2d')!;
  return { x: p.x, y: p.y, z: p.z, sprite, flip: false, lift: 0, canvas, ctx, image: ctx.createImageData(sprite.width, sprite.height) };
}

/**
 * Exploration in a baked 3D scene: the camera follows the player over the
 * pre-rendered background, characters stand in world coordinates and are
 * hidden pixel by pixel behind whatever the depth map says is in front,
 * lit by the scene's lights. Doors fade to the next place.
 */
export class BakedScene implements Scene {
  private readonly camera: FollowCamera;
  private readonly lights: LightIndex;
  private readonly warm: boolean[];
  private readonly player: PlayerFigure;
  private readonly npcFigures: NpcFigure[];
  private readonly shadow: { canvas: HTMLCanvasElement; ctx: CanvasRenderingContext2D; image: ImageData };
  private readonly host: BakedHost | null;
  private clock = 0;
  private fade = 0;
  private fadeDir: -1 | 0 | 1 = 0;
  private leaving = false;
  private paused = false;
  /** Edge exit the feet are in (it fires again only after stepping out). */
  private exitInside: string | null = null;
  private overlay: Overlay | null = null;
  private root: HTMLElement | null = null;
  private promptEl: HTMLElement | null = null;
  private noteEl: HTMLElement | null = null;
  /** Text over the scene (a lock, waking after a fight) and where the player stood when it appeared. */
  private note: { text: string; age: number; at: { x: number; y: number } } | null = null;
  private dialogue: DialogueView | null = null;
  private talk: { npc: BakedNpc; lines: TalkLine[]; tw: Typewriter; followed: boolean } | null = null;

  constructor(
    private readonly game: GameContext,
    private readonly scene: LoadedBaked,
    private readonly options: BakedOptions = {},
  ) {
    const data = scene.data;
    this.host = options.host ?? null;
    this.camera = new FollowCamera(LOGICAL_WIDTH, LOGICAL_HEIGHT, data.size.w, data.size.h);
    this.lights = new LightIndex(data.lights);
    this.warm = data.lights.map(isWarm);
    const start = nearestFree(scene.grid, options.spawn ?? defaultSpawn(data));
    const z = scene.grid.floorAt(start.x, start.y);
    this.player = {
      ...figure(this.sprite(PLAYER_SPRITE), { x: start.x, y: start.y, z }),
      zTarget: z,
      face: { x: Math.SQRT1_2, y: Math.SQRT1_2 },
      walking: false,
      walkTime: 0,
    };
    this.npcFigures = data.npcs.map((npc, i) => ({ ...figure(this.sprite(npc.sprite), npc), npc, phase: (i * 0.61803) % 1 }));
    const sc = document.createElement('canvas');
    sc.width = SHADOW_W;
    sc.height = SHADOW_H;
    const sctx = sc.getContext('2d')!;
    this.shadow = { canvas: sc, ctx: sctx, image: sctx.createImageData(SHADOW_W, SHADOW_H) };
    this.exitInside = this.exitAt(this.player)?.id ?? null;
    const f = this.feetOnScreen(this.player);
    this.camera.snap(f.sx, f.sy - CAMERA_LIFT);
    if (options.fadeIn) {
      this.fade = 1;
      this.fadeDir = -1;
    }
  }

  private sprite(path: string): SpriteSource {
    const s = this.scene.sprites.get(path);
    if (!s) throw new Error(`${this.data.id}: sprite ${path} not loaded`);
    return s;
  }

  get data(): BakedSceneData {
    return this.scene.data;
  }

  /** Feet position in world units. */
  get playerPosition(): Vec3 {
    return { x: this.player.x, y: this.player.y, z: this.player.z };
  }

  get cameraPosition(): { x: number; y: number } {
    return { x: this.camera.x, y: this.camera.y };
  }

  get isLeaving(): boolean {
    return this.leaving;
  }

  /** Cutscenes don't run in baked scenes (yet). */
  get directed(): boolean {
    return false;
  }

  get hasOverlay(): boolean {
    return this.overlay !== null;
  }

  get currentOverlay(): Overlay | null {
    return this.overlay;
  }

  /** The prompt on screen ("Enter the Town Hall"), if any. */
  get promptText(): string | null {
    return this.promptEl && !this.promptEl.hidden ? this.promptEl.dataset.text ?? null : null;
  }

  get talkText(): string | null {
    return this.talk ? this.talk.tw.text : null;
  }

  get noteText(): string | null {
    return this.note?.text ?? null;
  }

  /** Debug / tests: put the player somewhere (an edge exit there won't fire until stepping out). */
  placePlayer(p: { x: number; y: number }): void {
    const pl = this.player;
    pl.x = p.x;
    pl.y = p.y;
    pl.z = pl.zTarget = this.scene.grid.floorAt(p.x, p.y);
    this.exitInside = this.exitAt(pl)?.id ?? null;
    const f = this.feetOnScreen(pl);
    this.camera.snap(f.sx, f.sy - CAMERA_LIFT);
  }

  // ---- Scene lifecycle --------------------------------------------------

  enter(): void {
    const root = el('div', {
      className: 'scene exploration-scene baked-scene',
      attrs: { role: 'application', 'aria-label': this.data.title, 'aria-describedby': 'baked-help' },
    });
    root.append(
      el('p', {
        className: 'sr-only',
        attrs: { id: 'baked-help' },
        text: 'Arrow keys or WASD walk, Shift runs. Enter, Space or E talks or uses a door. Escape closes the text.',
      }),
    );
    root.addEventListener('contextmenu', (e) => e.preventDefault());
    this.promptEl = el('div', { className: 'game-box baked-prompt', attrs: { 'aria-live': 'polite' } });
    this.promptEl.hidden = true;
    this.noteEl = el('div', { className: 'game-box baked-note', attrs: { role: 'status' } });
    this.noteEl.hidden = true;
    root.append(this.promptEl, this.noteEl);
    this.game.display.ui.append(root);
    this.root = root;
    this.dialogue = new DialogueView(root, this.game.assets.heroSheet);
    this.showLocationCard();
    if (this.options.message) this.announce(this.options.message);
    root.focus({ preventScroll: true });
  }

  exit(): void {
    this.dialogue?.destroy();
    this.dialogue = null;
    this.overlay?.destroy();
    this.overlay = null;
    this.root?.remove();
    this.root = null;
  }

  /** Text in a box over the player until dismissed or it times out. */
  announce(text: string): void {
    this.note = { text, age: 0, at: { x: this.player.x, y: this.player.y } };
    if (!this.noteEl) return;
    this.noteEl.replaceChildren(el('p', { text }));
    this.noteEl.hidden = false;
  }

  private closeNote(): void {
    this.note = null;
    if (this.noteEl) this.noteEl.hidden = true;
  }

  /** Stop walking (a fight is starting). */
  halt(): void {
    this.player.walking = false;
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

  openOverlay(overlay: Overlay): void {
    this.overlay?.destroy();
    this.closeNote();
    this.overlay = overlay;
    this.root?.classList.add('is-covered');
  }

  closeOverlay(): void {
    this.overlay?.destroy();
    this.overlay = null;
    this.root?.classList.remove('is-covered');
    this.root?.focus({ preventScroll: true });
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
      case 'KeyE':
        this.onAction('confirm');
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
    this.overlay?.onCycle?.(dir);
  }

  onAction(action: InputAction): void {
    if (this.overlay) return this.overlay.onAction(action);
    if (this.leaving) return;
    if (this.talk) {
      if (action === 'confirm') this.advanceTalk();
      else if (action === 'back') this.closeTalk();
      return;
    }
    if (action === 'back') {
      this.closeNote();
      return;
    }
    if (action !== 'confirm') return;
    if (this.note) {
      this.closeNote();
      return;
    }
    const exit = this.exitAt(this.player);
    if (exit) return this.useExit(exit);
    const npc = this.npcInReach();
    if (npc) this.talkTo(npc.npc);
  }

  /** Start talking to an NPC (also used by tests). */
  talkTo(npc: BakedNpc): void {
    const line = this.host?.npcLine?.(npc) ?? null;
    if (!line) return;
    this.talk = { npc, lines: [line], tw: new Typewriter(''), followed: false };
    this.showLine();
  }

  private showLine(): void {
    const t = this.talk;
    const line = t?.lines[0];
    if (!t || !line || !this.dialogue) return;
    this.dialogue.showLine({ name: line.name, title: line.title, portrait: null }, line.text);
    t.tw = new Typewriter(this.dialogue.wrap(line.text, false).join(' '));
  }

  private advanceTalk(): void {
    const t = this.talk;
    if (!t) return;
    if (!t.tw.done) {
      t.tw.complete();
      this.dialogue?.setShown(t.tw.shown, true);
      return;
    }
    t.lines.shift();
    if (!t.lines.length && !t.followed) {
      t.followed = true;
      const more = this.host?.afterTalk?.(t.npc) ?? null;
      if (more) t.lines.push(more);
    }
    if (t.lines.length) this.showLine();
    else this.closeTalk();
  }

  private closeTalk(): void {
    if (!this.talk) return;
    this.talk = null;
    this.dialogue?.hide();
  }

  // ---- World ------------------------------------------------------------

  private feetOnScreen(f: Vec3): { sx: number; sy: number } {
    return project(this.data.projection, f.x, f.y, f.z);
  }

  exitAt(p: { x: number; y: number }): BakedExit | null {
    return this.data.exits.find((e) => inRect(e.rect, p)) ?? null;
  }

  /** The nearest NPC within TALK_RANGE that the player is facing. */
  npcInReach(): NpcFigure | null {
    const p = this.player;
    let best: NpcFigure | null = null;
    let bestD = TALK_RANGE;
    for (const n of this.npcFigures) {
      const dx = n.x - p.x;
      const dy = n.y - p.y;
      const d = Math.hypot(dx, dy);
      if (d > bestD) continue;
      if (d > 1e-6 && (dx * p.face.x + dy * p.face.y) / d < TALK_FACING) continue;
      best = n;
      bestD = d;
    }
    return best;
  }

  update(dt: number): void {
    dt = Math.min(dt, 0.05);
    if (this.fadeDir !== 0) {
      this.fade = Math.max(0, Math.min(1, this.fade + (this.fadeDir * dt) / DOOR_FADE));
      if (this.fadeDir < 0 && this.fade === 0) this.fadeDir = 0;
    }
    this.clock += dt;
    if (this.overlay) return this.overlay.update(dt);
    if (this.paused) return;
    this.dialogue?.update(dt);
    const motion = this.game.ambientMotion;
    for (const n of this.npcFigures) n.lift = motion && (this.clock / BOB_PERIOD + n.phase) % 1 < 0.5 ? 1 : 0;
    const p = this.player;
    if (this.leaving) return;
    if (this.talk) {
      this.talk.tw.update(dt);
      this.dialogue?.setShown(this.talk.tw.shown, this.talk.tw.done);
    }
    if (this.note) {
      this.note.age += dt;
      if (this.note.age >= EXAMINE_TIMEOUT) this.closeNote();
    }

    const before = { x: p.x, y: p.y };
    const input = this.game.input.moveVector();
    const dir = screenToWorldDir(input.x, input.y);
    if (dir) {
      this.closeTalk();
      const speed = WALK_SPEED * (this.game.input.isRunHeld() ? RUN_FACTOR : 1) * dt;
      const next = moveCircle(this.scene.grid, p, dir.x * speed, dir.y * speed, BODY_RADIUS, this.npcFigures);
      const len = Math.hypot(dir.x, dir.y);
      p.face = { x: dir.x / len, y: dir.y / len };
      if (input.x < 0) p.flip = true;
      else if (input.x > 0) p.flip = false;
      p.walking = next.x !== p.x || next.y !== p.y;
      p.x = next.x;
      p.y = next.y;
    } else p.walking = false;
    p.walkTime = p.walking ? p.walkTime + dt : 0;
    p.lift = p.walking && Math.floor(p.walkTime / STEP_TIME) % 2 === 1 ? 1 : 0;

    // Feet settle onto the floor height of their cell over ~80 ms.
    p.zTarget = this.scene.grid.floorAt(p.x, p.y);
    p.z += (p.zTarget - p.z) * Math.min(1, dt / Z_EASE);
    if (Math.abs(p.zTarget - p.z) < 0.05) p.z = p.zTarget;

    // A note stays while the player lingers (walking into a locked road keeps it up), and goes once he walks off.
    if (this.note && Math.hypot(p.x - this.note.at.x, p.y - this.note.at.y) > NOTE_WALK_AWAY) this.closeNote();
    this.checkEdgeExits();
    this.updatePrompt();
    const f = this.feetOnScreen(p);
    this.camera.follow(f.sx, f.sy - CAMERA_LIFT, dt);
    const moved = Math.hypot(p.x - before.x, p.y - before.y);
    if (moved > 0 && !this.leaving && !this.overlay) this.host?.walked?.(this.playerPosition, moved);
  }

  private checkEdgeExits(): void {
    const exit = this.exitAt(this.player);
    if (!exit) {
      this.exitInside = null;
      return;
    }
    if (exit.id === this.exitInside) return;
    this.exitInside = exit.id;
    if (exit.edge) this.useExit(exit);
  }

  private updatePrompt(): void {
    const box = this.promptEl;
    if (!box) return;
    let text: string | null = null;
    if (!this.talk && !this.note && !this.leaving) {
      const exit = this.exitAt(this.player);
      if (exit && !exit.edge) text = exit.prompt;
      else if (!exit) {
        const npc = this.npcInReach();
        const line = npc ? this.host?.npcLine?.(npc.npc) : null;
        if (line) text = `Talk to ${line.name}`;
      }
    }
    if ((box.dataset.text ?? null) === text) return;
    box.hidden = text === null;
    if (text === null) {
      delete box.dataset.text;
      return;
    }
    box.dataset.text = text;
    box.replaceChildren(el('span', { className: 'baked-key', text: this.game.input.usedTouch ? 'A' : 'E' }), el('span', { text }));
  }

  private useExit(exit: BakedExit): void {
    if (this.leaving) return;
    const lock = this.host ? this.host.exitLock(exit) : null;
    if (lock) {
      this.announce(lock);
      return;
    }
    this.leaving = true;
    this.closeTalk();
    this.closeNote();
    this.player.walking = false;
    this.fadeDir = 1;
    if (this.promptEl) this.promptEl.hidden = true;
    const faded = new Promise<void>((resolve) => setTimeout(resolve, this.game.ambientMotion ? DOOR_FADE * 1000 : 0));
    const go = this.host ? faded.then(() => this.host!.leave(exit)) : faded;
    go.catch((err: unknown) => {
      console.error(`Exit "${exit.id}" failed`, err);
      this.leaving = false;
      this.fadeDir = -1;
    });
  }

  private returnToTitle(): void {
    this.game.scenes.switchTo(new TitleScene(this.game));
  }

  // ---- Render -----------------------------------------------------------

  render(ctx: CanvasRenderingContext2D): void {
    if (this.overlay) {
      this.overlay.render(ctx);
      return;
    }
    this.drawWorld(ctx, this.camera.x, this.camera.y, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    this.dialogue?.render(ctx);
    if (this.fade > 0) {
      ctx.fillStyle = `rgba(0, 0, 0, ${this.fade})`;
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    }
  }

  /** Background and characters with the view's top-left at (cx, cy) in image pixels. */
  private drawWorld(ctx: CanvasRenderingContext2D, cx: number, cy: number, vw: number, vh: number): void {
    ctx.save();
    ctx.imageSmoothingEnabled = false;
    ctx.fillStyle = '#050505';
    ctx.fillRect(0, 0, vw, vh);
    // Background chunks in view, plus one chunk of margin.
    for (const c of this.scene.chunks) {
      if (c.x + c.image.width < cx - CHUNK || c.x > cx + vw + CHUNK) continue;
      if (c.y + c.image.height < cy - CHUNK || c.y > cy + vh + CHUNK) continue;
      ctx.drawImage(c.image, c.x - cx, c.y - cy);
    }
    // Characters back to front (x + y), each depth-tested and lit.
    const figures: Figure[] = [...this.npcFigures, this.player];
    figures.sort((a, b) => a.x + a.y - (b.x + b.y));
    for (const f of figures) this.drawFigure(ctx, f, cx, cy);
    ctx.restore();
  }

  /** Debug: the whole background with everyone on it, at 1× (compare with the handoff's reference renders). */
  snapshotWorld(): HTMLCanvasElement {
    const c = document.createElement('canvas');
    c.width = this.data.size.w;
    c.height = this.data.size.h;
    this.drawWorld(c.getContext('2d')!, 0, 0, c.width, c.height);
    return c;
  }

  private drawFigure(ctx: CanvasRenderingContext2D, f: Figure, cx: number, cy: number): void {
    const { sx, sy } = this.feetOnScreen(f);
    const base = f.x + f.y + f.z;
    const depth = this.scene.depth;

    // Contact shadow first, so the sprite covers it.
    const sh = this.shadow;
    maskShadow(depth, sx, sy, base, sh.image.data);
    sh.ctx.putImageData(sh.image, 0, 0);
    ctx.drawImage(sh.canvas, Math.floor(sx) - 12 - cx, Math.floor(sy) - 3 - cy);

    const { width: w, height: h } = f.sprite;
    const { left, top } = spriteTopLeft(sx, sy, w, h);
    const motion = this.game.ambientMotion;
    const tint = lightTint(this.data.ambient, this.lights, f.x, f.y, f.z, (i) =>
      motion && this.warm[i] ? 1 + FLICKER * flickerNoise(i, this.clock) : 1,
    );
    maskSprite(f.sprite, depth, left, top - f.lift, sy, base, tint, f.image.data, f.flip);
    f.ctx.putImageData(f.image, 0, 0);
    ctx.drawImage(f.canvas, left - cx, top - f.lift - cy);
  }

  // ---- DOM UI -----------------------------------------------------------

  private showLocationCard(): void {
    if (!this.root) return;
    const card = el('div', { className: 'game-box location-card', attrs: { role: 'status' } }, [
      el('p', { className: 'location-name', text: this.data.title }),
    ]);
    const note = this.host?.locationNote?.() ?? null;
    if (note) card.append(el('p', { className: 'location-subtitle', text: note }));
    card.style.setProperty('--fade', `${CARD_FADE}s`);
    card.style.setProperty('--hold', `${CARD_HOLD}s`);
    card.addEventListener('animationend', () => card.remove());
    this.root.append(card);
  }
}
