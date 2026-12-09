import { createRng } from '../title/ambient';
import { distanceToPolygonEdge, pointInPolygon, polygonBounds } from './geometry';
import type { Point, SceneGlow, SceneLights } from './sceneTypes';

export const FLAME_COLORS = ['#F0D080', '#E09A6A', '#D9694F'] as const;

/** Candle flame pixels flickering between three colours at irregular 8–12 Hz. */
export class CandleFlicker {
  private readonly state: Array<{ p: Point; color: number; timer: number }>;

  constructor(
    candles: readonly Point[],
    private readonly rng: () => number,
  ) {
    this.state = candles.map((p) => ({ p, color: Math.floor(rng() * 3), timer: this.interval() }));
  }

  private interval(): number {
    return 1 / (8 + this.rng() * 4);
  }

  update(dt: number): void {
    for (const s of this.state) {
      s.timer -= dt;
      while (s.timer <= 0) {
        s.color = (s.color + 1 + Math.floor(this.rng() * 2)) % 3;
        s.timer += this.interval();
      }
    }
  }

  get size(): number {
    return this.state.length;
  }

  render(ctx: CanvasRenderingContext2D, offset?: Point): void {
    for (let i = 0; i < this.state.length; i++) this.renderOne(ctx, i, offset);
  }

  /** Only the flames at these indices (e.g. those on one prop, in its depth slot). */
  renderSome(ctx: CanvasRenderingContext2D, indices: readonly number[], offset?: Point): void {
    for (const i of indices) this.renderOne(ctx, i, offset);
  }

  private renderOne(ctx: CanvasRenderingContext2D, i: number, offset?: Point): void {
    const s = this.state[i];
    if (!s) return;
    ctx.fillStyle = FLAME_COLORS[s.color]!;
    ctx.fillRect(Math.round(s.p.x) + (offset?.x ?? 0), Math.round(s.p.y) + (offset?.y ?? 0), 1, 1);
  }
}

/** 4×4 ordered-dither thresholds (0–15). */
const BAYER4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

/**
 * Soft additive glow around the altar candles. The radius pulses by ±2 px in
 * 2 px steps; the edge fades out with an ordered dither, no smooth gradient.
 * The glow lies on the floor, so it is an ellipse half as tall as it is wide.
 */
export class CandleGlow {
  private readonly cache = new Map<number, HTMLCanvasElement>();
  private offset = 0;
  private timer = 0;

  constructor(
    private readonly glow: SceneGlow,
    private readonly rng: () => number,
    /** Additive strength (0–1) at the centre. */
    private readonly strength = 0.1,
  ) {}

  update(dt: number): void {
    this.timer -= dt;
    if (this.timer <= 0) {
      const steps = [-2, 0, 2].filter((v) => v !== this.offset);
      this.offset = steps[Math.floor(this.rng() * steps.length)]!;
      this.timer = 0.15 + this.rng() * 0.35;
    }
  }

  render(ctx: CanvasRenderingContext2D): void {
    const r = this.glow.radius + this.offset;
    const sprite = this.sprite(r);
    const prev = ctx.globalCompositeOperation;
    ctx.globalCompositeOperation = 'lighter';
    ctx.drawImage(sprite, Math.round(this.glow.x) - r, Math.round(this.glow.y) - Math.ceil(r / 2));
    ctx.globalCompositeOperation = prev;
  }

  private sprite(r: number): HTMLCanvasElement {
    let c = this.cache.get(r);
    if (c) return c;
    c = document.createElement('canvas');
    const ry = Math.ceil(r / 2);
    c.width = r * 2 + 1;
    c.height = ry * 2 + 1;
    const ctx = c.getContext('2d')!;
    const img = ctx.createImageData(c.width, c.height);
    const rgb = hexToRgb(this.glow.color);
    for (let y = 0; y < c.height; y++) {
      for (let x = 0; x < c.width; x++) {
        const d = Math.hypot((x - r) / r, (y - ry) / ry); // 0 centre → 1 edge
        if (d > 1) continue;
        // Two flat bands of brightness; the rim thins out with an ordered dither.
        let k: number;
        if (d < 0.45) k = 1;
        else if (d < 0.75) k = 0.5;
        else k = BAYER4[(y % 4) * 4 + (x % 4)]! / 16 < 1 - (d - 0.75) / 0.25 ? 0.5 : 0;
        if (k === 0) continue;
        const i = (y * c.width + x) * 4;
        img.data[i] = Math.round(rgb[0] * this.strength * k);
        img.data[i + 1] = Math.round(rgb[1] * this.strength * k);
        img.data[i + 2] = Math.round(rgb[2] * this.strength * k);
        img.data[i + 3] = 255;
      }
    }
    ctx.putImageData(img, 0, 0);
    this.cache.set(r, c);
    return c;
  }
}

interface Mote {
  x: number;
  y: number;
  vx: number;
  vy: number;
  age: number;
}

/** Dust motes drifting down-right inside the moonbeam, fading at its edges. */
export class MoonbeamDust {
  readonly motes: Mote[] = [];
  private readonly bounds;

  constructor(
    private readonly beam: NonNullable<SceneLights['moonbeam']>,
    private readonly rng: () => number,
    count = 24,
  ) {
    this.bounds = polygonBounds(beam.polygon);
    for (let i = 0; i < count; i++) this.motes.push(this.spawn(true));
  }

  private spawn(anywhere: boolean): Mote {
    const b = this.bounds;
    for (let tries = 0; tries < 100; tries++) {
      const x = b.x + this.rng() * b.w;
      // New motes enter in the upper part of the beam.
      const y = b.y + this.rng() * b.h * (anywhere ? 1 : 0.4);
      if (pointInPolygon({ x, y }, this.beam.polygon)) {
        return { x, y, vx: 0.8 + this.rng() * 1.2, vy: 2 + this.rng() * 3, age: anywhere ? 10 : 0 };
      }
    }
    return { x: b.x + b.w / 2, y: b.y + 1, vx: 1, vy: 3, age: 0 };
  }

  update(dt: number): void {
    for (let i = 0; i < this.motes.length; i++) {
      const m = this.motes[i]!;
      m.x += m.vx * dt;
      m.y += m.vy * dt;
      m.age += dt;
      if (!pointInPolygon(m, this.beam.polygon)) this.motes[i] = this.spawn(false);
    }
  }

  /** Opacity in 25% steps: low near the beam's edge and while fading in. */
  alphaOf(m: Mote): number {
    const edge = Math.min(1, distanceToPolygonEdge(m, this.beam.polygon) / 10);
    const born = Math.min(1, m.age);
    return Math.round(edge * born * 4) / 4;
  }

  render(ctx: CanvasRenderingContext2D): void {
    ctx.fillStyle = this.beam.color;
    for (const m of this.motes) {
      const a = this.alphaOf(m);
      if (a <= 0) continue;
      ctx.globalAlpha = a;
      ctx.fillRect(Math.floor(m.x), Math.floor(m.y), 1, 1);
    }
    ctx.globalAlpha = 1;
  }
}

/**
 * "A breath of air" in the webs: every 4–6 s a few strand pixels of the
 * foreground move by 1 px for 2–3 frames. Works on a private copy of the
 * layer; only the touched pixels are rewritten.
 */
export class WebBreath {
  readonly canvas: HTMLCanvasElement;
  private readonly ctx: CanvasRenderingContext2D;
  private readonly original: ImageData;
  private readonly work: ImageData;
  private readonly strands: Uint32Array;
  private timer: number;
  private framesLeft = 0;
  private touched: number[] = [];

  constructor(
    fg: CanvasImageSource & { width: number; height: number },
    private readonly rng: () => number,
  ) {
    this.canvas = document.createElement('canvas');
    this.canvas.width = fg.width;
    this.canvas.height = fg.height;
    this.ctx = this.canvas.getContext('2d', { willReadFrequently: true })!;
    this.ctx.drawImage(fg, 0, 0);
    this.original = this.ctx.getImageData(0, 0, fg.width, fg.height);
    this.work = this.ctx.getImageData(0, 0, fg.width, fg.height);
    const idx: number[] = [];
    const d = this.original.data;
    for (let i = 0; i < d.length / 4; i++) if (d[i * 4 + 3]! > 0) idx.push(i);
    this.strands = Uint32Array.from(idx);
    this.timer = this.nextDelay();
  }

  private nextDelay(): number {
    return 4 + this.rng() * 2;
  }

  /** Called once per rendered frame. */
  tick(dt: number): void {
    if (this.framesLeft > 0) {
      this.framesLeft--;
      if (this.framesLeft === 0) this.restore();
      return;
    }
    this.timer -= dt;
    if (this.timer > 0 || this.strands.length === 0) return;
    this.timer = this.nextDelay();
    this.shift(4 + Math.floor(this.rng() * 5));
    this.framesLeft = 2 + Math.floor(this.rng() * 2);
  }

  private shift(count: number): void {
    const w = this.canvas.width;
    const h = this.canvas.height;
    const dir = this.rng() < 0.5 ? 1 : -1; // the whole breath blows one way
    for (let n = 0; n < count; n++) {
      const i = this.strands[Math.floor(this.rng() * this.strands.length)]!;
      const x = i % w;
      const y = (i - x) / w;
      const tx = x + dir;
      if (tx < 0 || tx >= w || y >= h) continue;
      const j = y * w + tx;
      for (let c = 0; c < 4; c++) {
        this.work.data[j * 4 + c] = this.original.data[i * 4 + c]!;
        this.work.data[i * 4 + c] = 0;
      }
      this.touched.push(i, j);
    }
    this.flush();
  }

  private restore(): void {
    for (const i of this.touched) {
      for (let c = 0; c < 4; c++) this.work.data[i * 4 + c] = this.original.data[i * 4 + c]!;
    }
    this.flush();
    this.touched = [];
  }

  private flush(): void {
    const w = this.canvas.width;
    for (const i of this.touched) {
      const x = i % w;
      this.ctx.putImageData(this.work, 0, 0, x, (i - x) / w, 1, 1);
    }
  }
}

export function hexToRgb(hex: string): [number, number, number] {
  const n = parseInt(hex.slice(1), 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}

export { createRng };
