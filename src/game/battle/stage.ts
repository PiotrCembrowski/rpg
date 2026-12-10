import { Particles } from './fx/particles';
import type { Lighting } from './fx/sprites';

/**
 * The battle stage: a 320×180 night scene in five parallax layers
 * (assets/battle/<stage>/, painted by tools/battle-kit/stages.py), drawn at
 * 2× into the 640×360 frame. The camera sways a few pixels during the
 * fight, and each layer follows it at its own depth. On top: the stage's
 * own life (fireflies, falling leaves, fog, will-o'-wisps, bats, water
 * shimmer, twinkling stars) and a dithered vignette.
 */

export const STAGE_W = 320;
export const STAGE_H = 180;
export const HORIZON = 104;
/** How far the camera may pan either way (stage pixels). */
export const CAMERA_RANGE = 16;

export const LAYERS = ['sky', 'far', 'mid', 'ground', 'front'] as const;
export type LayerName = (typeof LAYERS)[number];
export const PARALLAX: Readonly<Record<LayerName, number>> = { sky: 0.1, far: 0.3, mid: 0.6, ground: 1, front: 1.4 };

/** Margin each layer image has on both sides (so the pan never shows an edge). */
export function layerPad(layer: LayerName): number {
  return Math.ceil(CAMERA_RANGE * PARALLAX[layer]) + 2;
}

/** Where a layer's left edge goes for camera offset `cam` (whole pixels). */
export function layerX(layer: LayerName, cam: number): number {
  return -layerPad(layer) - Math.round(cam * PARALLAX[layer]);
}

export type StageId = 'forest' | 'lakeshore' | 'graveyard' | 'outskirts';

export interface StageDef {
  readonly id: StageId;
  /** The moon in the sky (stage pixels), for rim light and reflections. */
  readonly moon: readonly [number, number];
  readonly ambient: readonly [number, number, number];
  readonly rim: readonly [number, number, number];
  readonly fog: string;
  readonly fireflies: number;
  readonly leaves: number;
  readonly wisps: number;
  readonly bats: boolean;
  /** Rows of the mid layer that are open water. */
  readonly water: readonly [number, number] | null;
  /** Colour of the ground dust kicked up by blows. */
  readonly dust: readonly string[];
}

export const STAGES: Readonly<Record<StageId, StageDef>> = {
  forest: {
    id: 'forest',
    moon: [70, 30],
    ambient: [198, 208, 228],
    rim: [196, 218, 244],
    fog: '#3c5068',
    fireflies: 16,
    leaves: 7,
    wisps: 0,
    bats: false,
    water: null,
    dust: ['#5b6e4c', '#3c4c34', '#26301f'],
  },
  lakeshore: {
    id: 'lakeshore',
    moon: [160, 34],
    ambient: [182, 196, 230],
    rim: [204, 222, 255],
    fog: '#34466a',
    fireflies: 0,
    leaves: 0,
    wisps: 0,
    bats: false,
    water: [103, 124],
    dust: ['#6a5e46', '#4a4030', '#2e281e'],
  },
  graveyard: {
    id: 'graveyard',
    moon: [54, 32],
    ambient: [196, 186, 216],
    rim: [214, 204, 244],
    fog: '#4a4262',
    fireflies: 0,
    leaves: 0,
    wisps: 3,
    bats: true,
    water: null,
    dust: ['#5e6252', '#3e4236', '#262820'],
  },
  outskirts: {
    id: 'outskirts',
    moon: [250, 28],
    ambient: [196, 206, 226],
    rim: [216, 224, 252],
    fog: '#3a4864',
    fireflies: 9,
    leaves: 3,
    wisps: 0,
    bats: true,
    water: null,
    dust: ['#5e6a44', '#3e4a2e', '#26301c'],
  },
};

export function isStageId(id: string): id is StageId {
  return id in STAGES;
}

/** Image paths (under assets/) of a stage's layers. */
export function stageLayerPaths(id: StageId): Record<LayerName, string> {
  return Object.fromEntries(LAYERS.map((l) => [l, `battle/${id}/${l}.png`])) as Record<LayerName, string>;
}

/** Light for a fighter standing at x: the rim faces the moon. */
export function lightingAt(def: StageDef, x: number): Lighting {
  return { ambient: def.ambient, rim: def.rim, moonSide: def.moon[0] < x ? -1 : 1 };
}

const BAYER4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
const bayer = (x: number, y: number) => (BAYER4[(y & 3) * 4 + (x & 3)]! + 0.5) / 16;

function makeCanvas(w: number, h: number): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  const g = c.getContext('2d')!;
  return [c, g];
}

/** A tileable strip of dithered fog, `w` wide (repeats seamlessly). */
function fogStrip(w: number, h: number, color: string, seed: number, density: number): HTMLCanvasElement {
  const [c, g] = makeCanvas(w, h);
  g.fillStyle = color;
  const k = (Math.PI * 2) / w;
  for (let y = 0; y < h; y++) {
    const fall = Math.sin((y / (h - 1)) * Math.PI); // thickest in the middle rows
    for (let x = 0; x < w; x++) {
      const n = (Math.sin(x * k * 2 + seed) + Math.sin(x * k * 5 + seed * 2.3 + y * 0.15) * 0.6 + Math.sin(x * k * 9 - seed + y * 0.3) * 0.3 + 1.9) / 3.8;
      if (n * fall * density > bayer(x, y)) g.fillRect(x, y, 1, 1);
    }
  }
  return c;
}

function vignette(): HTMLCanvasElement {
  const [c, g] = makeCanvas(STAGE_W, STAGE_H);
  g.fillStyle = '#04030a';
  for (let y = 0; y < STAGE_H; y++) {
    for (let x = 0; x < STAGE_W; x++) {
      const dx = (x - STAGE_W / 2) / (STAGE_W / 2);
      const dy = (y - STAGE_H * 0.5) / (STAGE_H / 2);
      const d = Math.sqrt(dx * dx * 0.75 + dy * dy * 0.9);
      const t = (d - 0.92) * 2.2;
      if (t > bayer(x, y)) g.fillRect(x, y, 1, 1);
    }
  }
  return c;
}

interface Firefly {
  x: number;
  y: number;
  phase: number;
  speed: number;
  front: boolean;
}
interface Leaf {
  x: number;
  y: number;
  vy: number;
  phase: number;
  color: string;
}
interface Wisp {
  x: number;
  y: number;
  phase: number;
}
interface Bat {
  x: number;
  y: number;
  vx: number;
  phase: number;
}
interface Star {
  x: number;
  y: number;
  phase: number;
  speed: number;
}

export class Stage {
  private t = 0;
  private readonly fx = new Particles(200);
  private readonly fogFar: HTMLCanvasElement;
  private readonly fogNear: HTMLCanvasElement;
  private readonly shade: HTMLCanvasElement;
  private readonly flies: Firefly[] = [];
  private readonly leaves: Leaf[] = [];
  private readonly wisps: Wisp[] = [];
  private readonly bats: Bat[] = [];
  private batTimer = 3;
  private readonly stars: Star[] = [];

  constructor(
    readonly def: StageDef,
    private readonly layers: Readonly<Record<LayerName, CanvasImageSource>>,
    private readonly motion: boolean,
    private readonly rng: () => number = Math.random,
  ) {
    this.fogFar = fogStrip(256, 18, def.fog, 1.7, 0.55);
    this.fogNear = fogStrip(320, 22, def.fog, 4.1, 0.38);
    this.shade = vignette();
    const r = rng;
    for (let i = 0; i < def.fireflies; i++) this.flies.push({ x: r() * STAGE_W, y: HORIZON + 4 + r() * 70, phase: r() * 10, speed: 0.4 + r() * 0.6, front: r() < 0.3 });
    for (let i = 0; i < def.leaves; i++) this.leaves.push(this.newLeaf(r() * STAGE_H));
    for (let i = 0; i < def.wisps; i++) this.wisps.push({ x: 30 + r() * 260, y: HORIZON + 2 + r() * 14, phase: r() * 10 });
    this.findStars();
  }

  /** The brightest sky pixels twinkle. */
  private findStars(): void {
    const img = this.layers.sky;
    if (!(img instanceof HTMLImageElement || img instanceof HTMLCanvasElement) || !img.width) return;
    const [c, g] = makeCanvas(img.width, HORIZON - 20);
    g.drawImage(img, 0, 0);
    let data: Uint8ClampedArray;
    try {
      data = g.getImageData(0, 0, c.width, c.height).data;
    } catch {
      return;
    }
    const pad = layerPad('sky');
    const [mx, my] = this.def.moon;
    const found: Star[] = [];
    for (let y = 0; y < c.height; y++) {
      for (let x = 0; x < c.width; x++) {
        const i = (y * c.width + x) * 4;
        const l = data[i]! * 0.3 + data[i + 1]! * 0.59 + data[i + 2]! * 0.11;
        if (l > 170 && Math.hypot(x - pad - mx, y - my) > 22) found.push({ x: x - pad, y, phase: this.rng() * 10, speed: 1.5 + this.rng() * 2.5 });
      }
    }
    // A handful, spread out.
    for (let i = found.length - 1; i > 0; i--) {
      const j = Math.floor(this.rng() * (i + 1));
      [found[i], found[j]] = [found[j]!, found[i]!];
    }
    this.stars.push(...found.slice(0, 14));
  }

  private newLeaf(y = -4): Leaf {
    const cols = ['#6a5a2c', '#4e5a2a', '#7a4a26', '#3e4c26'];
    return { x: this.rng() * (STAGE_W + 40) - 20, y, vy: 8 + this.rng() * 8, phase: this.rng() * 10, color: cols[Math.floor(this.rng() * cols.length)]! };
  }

  update(dt: number): void {
    if (!this.motion) return;
    this.t += dt;
    for (const l of this.leaves) {
      l.y += l.vy * dt;
      l.x += Math.sin(this.t * 1.7 + l.phase) * 10 * dt + 4 * dt;
      if (l.y > STAGE_H + 4) Object.assign(l, this.newLeaf());
    }
    for (const w of this.wisps) {
      if (this.rng() < dt * 14) {
        const p = this.wispPos(w);
        this.fx.add({ x: p.x + (this.rng() - 0.5) * 2, y: p.y, vy: -6 - this.rng() * 5, vx: (this.rng() - 0.5) * 3, life: 0.6 + this.rng() * 0.5, colors: ['#9ff0e0', '#4fb0a8', '#2a6a70'], glow: true, front: false });
      }
    }
    if (this.def.bats) {
      this.batTimer -= dt;
      if (this.batTimer <= 0) {
        this.batTimer = 7 + this.rng() * 9;
        const left = this.rng() < 0.5;
        const n = 1 + Math.floor(this.rng() * 3);
        for (let i = 0; i < n; i++) this.bats.push({ x: left ? -10 - i * 9 : STAGE_W + 10 + i * 9, y: 26 + this.rng() * 40 + i * 4, vx: (left ? 1 : -1) * (34 + this.rng() * 16), phase: this.rng() * 6 });
      }
      for (let i = this.bats.length - 1; i >= 0; i--) {
        const b = this.bats[i]!;
        b.x += b.vx * dt;
        if (b.x < -30 || b.x > STAGE_W + 30) this.bats.splice(i, 1);
      }
    }
    this.fx.update(dt);
  }

  private wispPos(w: Wisp): { x: number; y: number } {
    return { x: w.x + Math.sin(this.t * 0.4 + w.phase) * 18, y: w.y + Math.sin(this.t * 1.3 + w.phase * 2) * 3 };
  }

  /** Sky to ground: everything behind the fighters. */
  drawBack(ctx: CanvasRenderingContext2D, cam: number): void {
    const t = this.t;
    ctx.drawImage(this.layers.sky as CanvasImageSource, layerX('sky', cam), 0);
    const skyShift = Math.round(cam * PARALLAX.sky);
    for (const s of this.stars) {
      const v = Math.sin(t * s.speed + s.phase);
      if (v < 0.55) continue;
      const x = s.x - skyShift;
      ctx.fillStyle = v > 0.9 ? '#ffffff' : '#c8d2f0';
      ctx.fillRect(x, s.y, 1, 1);
      if (v > 0.9) {
        ctx.fillStyle = '#6c78a8';
        ctx.fillRect(x - 1, s.y, 1, 1);
        ctx.fillRect(x + 1, s.y, 1, 1);
        ctx.fillRect(x, s.y - 1, 1, 1);
        ctx.fillRect(x, s.y + 1, 1, 1);
      }
    }
    for (const b of this.bats) {
      const x = Math.round(b.x - cam * PARALLAX.far);
      const y = Math.round(b.y + Math.sin(t * 3 + b.phase) * 2);
      const up = Math.floor(t * 9 + b.phase) % 2 === 0;
      ctx.fillStyle = '#07060c';
      ctx.fillRect(x - 1, y, 3, 1);
      if (up) {
        ctx.fillRect(x - 3, y - 1, 2, 1);
        ctx.fillRect(x + 2, y - 1, 2, 1);
      } else {
        ctx.fillRect(x - 3, y + 1, 2, 1);
        ctx.fillRect(x + 2, y + 1, 2, 1);
      }
    }
    ctx.drawImage(this.layers.far as CanvasImageSource, layerX('far', cam), 0);
    const midX = layerX('mid', cam);
    ctx.drawImage(this.layers.mid as CanvasImageSource, midX, 0);
    if (this.def.water && this.motion) this.drawWater(ctx, midX, cam);
    // Fog where the land meets the sky.
    this.drawFog(ctx, this.fogFar, Math.round(t * 3 + cam * 0.5), HORIZON - 12, 0.5);
    ctx.drawImage(this.layers.ground as CanvasImageSource, layerX('ground', cam), 0);
    ctx.save();
    this.fx.draw(ctx, false);
    ctx.restore();
    for (const w of this.wisps) {
      const p = this.wispPos(w);
      const x = Math.round(p.x - cam * 0.8);
      const y = Math.round(p.y);
      const pulse = Math.sin(t * 5 + w.phase) > 0;
      ctx.globalCompositeOperation = 'lighter';
      ctx.fillStyle = '#1f5a5a';
      ctx.fillRect(x - 2, y - 1, 5, 3);
      ctx.fillRect(x - 1, y - 2, 3, 5);
      ctx.fillStyle = pulse ? '#a8fff0' : '#6ad8c8';
      ctx.fillRect(x - 1, y - 1, 2, 2);
      ctx.globalCompositeOperation = 'source-over';
    }
    for (const f of this.flies) if (!f.front) this.drawFly(ctx, f, cam);
  }

  /** In front of the fighters: near leaves and fireflies, low fog, front layer, vignette. */
  drawFront(ctx: CanvasRenderingContext2D, cam: number): void {
    for (const f of this.flies) if (f.front) this.drawFly(ctx, f, cam);
    for (const l of this.leaves) {
      ctx.fillStyle = l.color;
      const x = Math.round(l.x - cam * 1.2);
      const y = Math.round(l.y);
      ctx.fillRect(x, y, 2, 1);
      if (Math.sin(this.t * 4 + l.phase) > 0) ctx.fillRect(x + 1, y - 1, 1, 1);
    }
    this.drawFog(ctx, this.fogNear, Math.round(-this.t * 5 + cam * 1.2), STAGE_H - 26, 0.32);
    ctx.drawImage(this.layers.front as CanvasImageSource, layerX('front', cam), 0);
    ctx.drawImage(this.shade, 0, 0);
  }

  private drawFog(ctx: CanvasRenderingContext2D, strip: HTMLCanvasElement, offset: number, y: number, alpha: number): void {
    if (!this.motion) offset = 0;
    const w = strip.width;
    let x = -(((offset % w) + w) % w);
    ctx.globalAlpha = alpha;
    for (; x < STAGE_W; x += w) ctx.drawImage(strip, x, y);
    ctx.globalAlpha = 1;
  }

  private drawFly(ctx: CanvasRenderingContext2D, f: Firefly, cam: number): void {
    const t = this.t * f.speed + f.phase;
    const x = Math.round(f.x + Math.sin(t * 0.7) * 14 + Math.sin(t * 1.9) * 4 - cam * (f.front ? 1.2 : 0.9));
    const y = Math.round(f.y + Math.sin(t * 1.1) * 6);
    const glow = Math.sin(t * 2.3) * 0.5 + 0.5;
    if (glow < 0.25) return;
    ctx.globalCompositeOperation = 'lighter';
    ctx.fillStyle = '#3a4a10';
    ctx.fillRect(x - 1, y, 3, 1);
    ctx.fillRect(x, y - 1, 1, 3);
    ctx.fillStyle = glow > 0.7 ? '#f4ff9a' : '#b8d050';
    ctx.fillRect(x, y, 1, 1);
    ctx.globalCompositeOperation = 'source-over';
  }

  /** Water rows waver: each row is redrawn a pixel to either side; glints near the moon's road. */
  private drawWater(ctx: CanvasRenderingContext2D, midX: number, cam: number): void {
    const [y0, y1] = this.def.water!;
    const img = this.layers.mid as CanvasImageSource;
    const w = STAGE_W + layerPad('mid') * 2;
    for (let y = y0; y < y1; y++) {
      const dx = Math.round(Math.sin(this.t * 1.4 + y * 0.8) * (0.6 + (y - y0) / (y1 - y0)));
      if (dx) ctx.drawImage(img, 0, y, w, 1, midX + dx, y, w, 1);
    }
    const mx = this.def.moon[0] - Math.round(cam * PARALLAX.mid);
    for (let i = 0; i < 6; i++) {
      const k = Math.floor(this.t * 2 + i * 1.7);
      const gy = y0 + 2 + ((k * 7 + i * 5) % (y1 - y0 - 3));
      const spread = 3 + (gy - y0) * 0.9;
      const gx = Math.round(mx + Math.sin(k * 12.9898 + i) * spread);
      if (Math.sin(this.t * 6 + i) > 0.2) {
        ctx.fillStyle = '#eef4ff';
        ctx.fillRect(gx, gy, 2, 1);
      }
    }
  }
}
