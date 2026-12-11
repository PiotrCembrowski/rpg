import type { BakedLight } from './bakedTypes';

export type Rgb = [number, number, number];

/** Height above the feet where a character is lit (about the chest). */
export const LIGHT_SAMPLE_HEIGHT = 40;
export const TINT_MIN = 0.25;
export const TINT_MAX = 1.35;
/** Warm lights flicker a character's light by up to this much. */
export const FLICKER = 0.04;

/** Lights by coarse ground cell, so a lookup only visits lights that can reach. */
export class LightIndex {
  private readonly buckets = new Map<number, number[]>();

  constructor(
    readonly lights: readonly BakedLight[],
    readonly bucket = 256,
  ) {
    lights.forEach((l, i) => {
      const b = this.bucket;
      for (let by = Math.floor((l.y - l.radius) / b); by <= Math.floor((l.y + l.radius) / b); by++) {
        for (let bx = Math.floor((l.x - l.radius) / b); bx <= Math.floor((l.x + l.radius) / b); bx++) {
          const k = key(bx, by);
          let list = this.buckets.get(k);
          if (!list) this.buckets.set(k, (list = []));
          list.push(i);
        }
      }
    });
  }

  /** Indices of the lights whose square of influence covers (x, y). */
  near(x: number, y: number): readonly number[] {
    return this.buckets.get(key(Math.floor(x / this.bucket), Math.floor(y / this.bucket))) ?? [];
  }
}

function key(bx: number, by: number): number {
  return (by + 4096) * 8192 + (bx + 4096);
}

/** A warm light (r > g > b) flickers; cold moonlight and blue lamps don't. */
export function isWarm(l: BakedLight): boolean {
  return l.color[0] > l.color[1] && l.color[1] > l.color[2];
}

/**
 * RGB multiplier for a character whose feet are at (x, y, z):
 *
 *   c = ambient·1.2 + Σ color·f·√f / (1 + q²)·0.9   (f = 1 − d/radius, q = d / (radius/2))
 *   tint = clamp(c·1.8, 0.25, 1.35)
 *
 * d is measured to (x, y, z + 40). `gain(i)` scales light i (flicker).
 */
export function lightTint(
  ambient: readonly [number, number, number],
  index: LightIndex,
  x: number,
  y: number,
  z: number,
  gain: (i: number) => number = () => 1,
): Rgb {
  const c: Rgb = [ambient[0] * 1.2, ambient[1] * 1.2, ambient[2] * 1.2];
  const sz = z + LIGHT_SAMPLE_HEIGHT;
  for (const i of index.near(x, y)) {
    const l = index.lights[i]!;
    const d = Math.hypot(x - l.x, y - l.y, sz - l.z);
    if (d >= l.radius) continue;
    const f = 1 - d / l.radius;
    const q = d / (0.5 * l.radius);
    const k = ((f * Math.sqrt(f)) / (1 + q * q)) * 0.9 * gain(i);
    c[0] += l.color[0] * k;
    c[1] += l.color[1] * k;
    c[2] += l.color[2] * k;
  }
  return [clampTint(c[0] * 1.8), clampTint(c[1] * 1.8), clampTint(c[2] * 1.8)];
}

function clampTint(v: number): number {
  return Math.max(TINT_MIN, Math.min(TINT_MAX, v));
}

/** Slow, smooth noise in −1..1 for light `i` at time t (two detuned sines). */
export function flickerNoise(i: number, t: number): number {
  const a = i * 2.399963;
  return 0.6 * Math.sin(t * 1.9 + a) + 0.4 * Math.sin(t * 3.17 + a * 1.7);
}
