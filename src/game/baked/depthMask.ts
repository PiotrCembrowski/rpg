/**
 * Per-pixel depth test of characters against a baked background.
 *
 * The scene's depth map holds x + y + z (world units) of the visible surface
 * at every background pixel (0 = nothing). A character is a vertical
 * billboard standing at its feet (x, y, z), so its pixel on screen row py has
 *
 *   spriteDepth = x + y + z + (fsy − py)       (fsy = feet screen y)
 *
 * and is drawn only where sceneDepth ≤ spriteDepth + 2.
 */
export interface DepthMap {
  readonly width: number;
  readonly height: number;
  readonly data: Uint16Array;
}

export interface Pixels {
  readonly width: number;
  readonly height: number;
  readonly data: Uint8ClampedArray;
}

export const DEPTH_TOLERANCE = 2;

/** Decode depth_rg.png pixels (RGBA, R*256 + G) into depths. */
export function decodeDepthRg(rgba: Uint8ClampedArray, out: Uint16Array, offset = 0): void {
  for (let i = 0, o = offset; i < rgba.length; i += 4, o++) out[o] = rgba[i]! * 256 + rgba[i + 1]!;
}

/**
 * Where a sprite of w×h is drawn for feet at (fsx, fsy): centred, its feet
 * 4 px above its bottom row. Rounds halves to even, as the handoff's
 * reference renderer (Python's round) does, so odd-width sprites land on the
 * same pixel as in the reference images.
 */
export function spriteTopLeft(fsx: number, fsy: number, w: number, h: number): { left: number; top: number } {
  return { left: roundHalfEven(fsx - w / 2), top: roundHalfEven(fsy - (h - 4)) };
}

export function roundHalfEven(v: number): number {
  const f = Math.floor(v);
  const d = v - f;
  if (d < 0.5) return f;
  if (d > 0.5) return f + 1;
  return f % 2 === 0 ? f : f + 1;
}

/**
 * Write the visible, tinted part of `sprite` into `out` (same size, RGBA).
 * `base` is x + y + z of the feet; `left`/`top` where the sprite is drawn
 * in background pixels; `flip` mirrors it. Pixels off the background are kept.
 */
export function maskSprite(
  sprite: Pixels,
  depth: DepthMap,
  left: number,
  top: number,
  fsy: number,
  base: number,
  tint: readonly [number, number, number],
  out: Uint8ClampedArray,
  flip = false,
): void {
  const { width: w, height: h, data: src } = sprite;
  const W = depth.width;
  const H = depth.height;
  const d = depth.data;
  const [tr, tg, tb] = tint;
  for (let j = 0; j < h; j++) {
    const py = top + j;
    const limit = base + (fsy - py) + DEPTH_TOLERANCE;
    const rowIn = py >= 0 && py < H;
    for (let i = 0; i < w; i++) {
      const o = (j * w + i) * 4;
      const s = (j * w + (flip ? w - 1 - i : i)) * 4;
      const a = src[s + 3]!;
      if (a === 0) {
        out[o + 3] = 0;
        continue;
      }
      const px = left + i;
      if (rowIn && px >= 0 && px < W && d[py * W + px]! > limit) {
        out[o + 3] = 0;
        continue;
      }
      out[o] = src[s]! * tr;
      out[o + 1] = src[s + 1]! * tg;
      out[o + 2] = src[s + 2]! * tb;
      out[o + 3] = a;
    }
  }
}

/** Contact shadow: a 25×7 ellipse centred on the feet. */
export const SHADOW_W = 25;
export const SHADOW_H = 7;
/** Black at this alpha multiplies what is under it by 0.6. */
export const SHADOW_ALPHA = 102;

/**
 * The contact shadow at feet (fsx, fsy), as RGBA in `out` (SHADOW_W ×
 * SHADOW_H, top-left at (floor(fsx) − 12, floor(fsy) − 3)). It lies on the
 * ground, so a pixel one row lower is 2 units deeper (x and y both +1): a
 * shadow pixel shows where sceneDepth ≤ base + 2·(py − fsy) + 2, i.e. not
 * where a wall, trunk or fence stands in front of the ground there.
 */
export function maskShadow(depth: DepthMap, fsx: number, fsy: number, base: number, out: Uint8ClampedArray): void {
  const cx = Math.floor(fsx);
  const cy = Math.floor(fsy);
  const W = depth.width;
  for (let j = -3; j <= 3; j++) {
    const py = cy + j;
    const limit = base + 2 * (py - fsy) + DEPTH_TOLERANCE;
    for (let i = -12; i <= 12; i++) {
      const o = ((j + 3) * SHADOW_W + (i + 12)) * 4;
      const inside = (i / 12) ** 2 + (j / 3.5) ** 2 <= 1;
      const px = cx + i;
      const onMap = py >= 0 && py < depth.height && px >= 0 && px < W;
      const visible = inside && (!onMap || depth.data[py * W + px]! <= limit);
      out[o] = 0;
      out[o + 1] = 0;
      out[o + 2] = 0;
      out[o + 3] = visible ? SHADOW_ALPHA : 0;
    }
  }
}
