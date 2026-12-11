/**
 * Light that stays on the pixel grid: glows, pools of light on the ground,
 * the screen flash, contact shadows and silhouettes. Brightening is added in
 * whole logical pixels with 4×4 Bayer dithering, quantised to a few steps
 * (no soft blur). Stamps depend on where they land modulo 4 (the dither is
 * fixed to the screen), so they are cached per (light, strength, x mod 4,
 * y mod 4) and redrawn only when one of those changes.
 */

export const BAYER4: readonly number[] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

/** Threshold at screen pixel (x, y), 0..15/16. */
export function bayer(x: number, y: number): number {
  return BAYER4[(((y % 4) + 4) % 4) * 4 + (((x % 4) + 4) % 4)]! / 16;
}

export function hexRgb(c: string): [number, number, number] {
  const n = parseInt(c.slice(1), 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}

export interface Stamp {
  readonly canvas: HTMLCanvasElement;
  /** Draw at (cx − ox, cy − oy). */
  readonly ox: number;
  readonly oy: number;
}

const cache = new Map<string, Stamp>();

function make(w: number, h: number): [HTMLCanvasElement, CanvasRenderingContext2D, ImageData] {
  const c = document.createElement('canvas');
  c.width = Math.max(1, w);
  c.height = Math.max(1, h);
  const g = c.getContext('2d')!;
  return [c, g, g.createImageData(c.width, c.height)];
}

function cached(key: string, build: () => Stamp): Stamp {
  let s = cache.get(key);
  if (!s) {
    if (cache.size > 600) cache.clear();
    s = build();
    cache.set(key, s);
  }
  return s;
}

/** Strength steps so flicker reuses stamps. */
export function quantK(k: number): number {
  return Math.round(k * 40) / 40;
}

/**
 * Sprite glow around a light at screen pixel (cx, cy):
 *   g = clamp(1 − d/(r·2.2))² · k · 0.55, gq = floor(g·5 + B)/5, rgb += color·gq·0.45.
 * Draw with "lighter". It covers whatever is under it: the ground and the background too.
 */
export function glowStamp(cx: number, cy: number, r: number, color: string, k: number): Stamp {
  const kq = quantK(k);
  const mx = ((cx % 4) + 4) % 4;
  const my = ((cy % 4) + 4) % 4;
  return cached(`g|${r}|${color}|${kq}|${mx}|${my}`, () => {
    const R = Math.ceil(r * 2.2);
    const [c, g, img] = make(R * 2 + 1, R * 2 + 1);
    const [cr, cg, cb] = hexRgb(color);
    for (let j = 0; j <= R * 2; j++) {
      for (let i = 0; i <= R * 2; i++) {
        const d = Math.hypot(i - R, j - R);
        const v = Math.max(0, 1 - d / (r * 2.2));
        const gl = v * v * kq * 0.55;
        const gq = Math.floor(gl * 5 + bayer(mx + i - R, my + j - R)) / 5;
        if (gq <= 0) continue;
        const o = (j * c.width + i) * 4;
        img.data[o] = Math.min(255, cr * gq * 0.45);
        img.data[o + 1] = Math.min(255, cg * gq * 0.45);
        img.data[o + 2] = Math.min(255, cb * gq * 0.45);
        img.data[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
    return { canvas: c, ox: R, oy: R };
  });
}

/**
 * A pool of light on the ground centred at (cx, cy), w wide and flattened:
 *   d = √(((x−cx)/w)² + ((y−cy)/(w·0.28))²), g = clamp(1 − d)^1.5 · k, gq = floor(g·4 + B)/4,
 *   rgb += color·gq·0.35. Draw with "lighter", under the shadows and the fighters.
 */
export function groundStamp(cx: number, cy: number, w: number, color: string, k: number): Stamp {
  const kq = quantK(k);
  const mx = ((cx % 4) + 4) % 4;
  const my = ((cy % 4) + 4) % 4;
  return cached(`p|${w}|${color}|${kq}|${mx}|${my}`, () => {
    const rx = Math.ceil(w);
    const ry = Math.ceil(w * 0.28);
    const [c, g, img] = make(rx * 2 + 1, ry * 2 + 1);
    const [cr, cg, cb] = hexRgb(color);
    for (let j = 0; j <= ry * 2; j++) {
      for (let i = 0; i <= rx * 2; i++) {
        const d = Math.sqrt(((i - rx) / w) ** 2 + ((j - ry) / (w * 0.28)) ** 2);
        const gl = Math.pow(Math.max(0, 1 - d), 1.5) * kq;
        const gq = Math.floor(gl * 4 + bayer(mx + i - rx, my + j - ry)) / 4;
        if (gq <= 0) continue;
        const o = (j * c.width + i) * 4;
        img.data[o] = Math.min(255, cr * gq * 0.35);
        img.data[o + 1] = Math.min(255, cg * gq * 0.35);
        img.data[o + 2] = Math.min(255, cb * gq * 0.35);
        img.data[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
    return { canvas: c, ox: rx, oy: ry };
  });
}

/**
 * The impact flash: a dithered radial glow (rx × ry) at full strength
 * `strength`; fade it with globalAlpha under "lighter". The centre must be
 * passed in screen pixels so the dither lines up.
 */
export function flashStamp(cx: number, cy: number, rx: number, ry: number, strength: number): Stamp {
  const mx = ((cx % 4) + 4) % 4;
  const my = ((cy % 4) + 4) % 4;
  return cached(`f|${rx}|${ry}|${strength}|${mx}|${my}`, () => {
    const hw = rx * 2;
    const hh = ry * 2;
    const [c, g, img] = make(hw * 2 + 1, hh * 2 + 1);
    for (let j = 0; j <= hh * 2; j++) {
      for (let i = 0; i <= hw * 2; i++) {
        const fl = Math.exp(-(((i - hw) / rx) ** 2 + ((j - hh) / ry) ** 2)) * strength;
        // Brightens by roughly (36 + a dim scene's 60)·fl, dithered in 8 steps.
        const q = Math.floor(fl * 8 * 2.2 + bayer(mx + i - hw, my + j - hh)) / (8 * 2.2);
        if (q <= 0) continue;
        const o = (j * c.width + i) * 4;
        img.data[o] = Math.min(255, 255 * q * 0.42);
        img.data[o + 1] = Math.min(255, 246 * q * 0.42);
        img.data[o + 2] = Math.min(255, 214 * q * 0.42);
        img.data[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
    return { canvas: c, ox: hw, oy: hh };
  });
}

/**
 * A column of light falling onto (cx, bottom): `hw` half-width, `h` tall,
 * brightest along its middle and at its foot; dithered in 4 steps and added
 * (draw with "lighter"). Malachai's holy strikes.
 */
export function columnStamp(cx: number, bottom: number, hw: number, h: number, color: string, k: number): Stamp {
  const kq = quantK(k);
  const mx = ((cx % 4) + 4) % 4;
  const my = ((bottom % 4) + 4) % 4;
  return cached(`c|${hw}|${h}|${color}|${kq}|${mx}|${my}`, () => {
    const [c, g, img] = make(hw * 2 + 1, h + 1);
    const [cr, cg, cb] = hexRgb(color);
    for (let j = 0; j <= h; j++) {
      const foot = 0.55 + 0.45 * (j / h);
      for (let i = 0; i <= hw * 2; i++) {
        const across = Math.max(0, 1 - Math.abs(i - hw) / (hw + 0.5));
        const gl = Math.pow(across, 1.3) * foot * kq;
        const gq = Math.floor(gl * 4 + bayer(mx + i - hw, my + j - h)) / 4;
        if (gq <= 0) continue;
        const o = (j * c.width + i) * 4;
        img.data[o] = Math.min(255, cr * gq * 0.7);
        img.data[o + 1] = Math.min(255, cg * gq * 0.7);
        img.data[o + 2] = Math.min(255, cb * gq * 0.7);
        img.data[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
    return { canvas: c, ox: hw, oy: h };
  });
}

/**
 * Contact shadow for a fighter `w` wide: an inner ellipse w × 7 (y−4..y+3)
 * in rgba(2,3,4,0.67) over an outer one (w+12) × 11 in rgba(2,3,4,0.24),
 * rasterised on whole pixels.
 */
export function shadowStamp(w: number): Stamp {
  return cached(`s|${w}`, () => {
    const ow = w + 12;
    const [c, g, img] = make(ow + 1, 13);
    const ox = Math.floor(ow / 2);
    const oy = 6;
    const inside = (x: number, y: number, cx: number, cy: number, rx: number, ry: number) => ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1;
    for (let j = 0; j < c.height; j++) {
      for (let i = 0; i < c.width; i++) {
        const x = i - ox;
        const y = j - oy;
        let a = 0;
        if (inside(x, y, 0.5, 0, ow / 2, 5.75)) a = 0.24;
        if (inside(x, y, 0.5, 0, w / 2, 3.75)) a = 1 - (1 - 0.67) * (1 - 0.24);
        if (!a) continue;
        const o = (j * c.width + i) * 4;
        img.data.set([2, 3, 4, Math.round(a * 255)], o);
      }
    }
    g.putImageData(img, 0, 0);
    return { canvas: c, ox, oy };
  });
}

const silhouettes = new WeakMap<CanvasImageSource, Map<string, HTMLCanvasElement>>();

/** Every opaque pixel of `img` in one colour (hit flashes, afterimages). */
export function silhouette(img: HTMLImageElement | HTMLCanvasElement, rgb: string): HTMLCanvasElement {
  let byColor = silhouettes.get(img);
  if (!byColor) silhouettes.set(img, (byColor = new Map()));
  let c = byColor.get(rgb);
  if (!c) {
    c = document.createElement('canvas');
    c.width = img.width;
    c.height = img.height;
    const g = c.getContext('2d')!;
    g.drawImage(img, 0, 0);
    const d = g.getImageData(0, 0, c.width, c.height);
    const [r, gg, b] = hexRgb(rgb);
    for (let i = 0; i < d.data.length; i += 4) {
      if (d.data[i + 3]! > 0) {
        d.data[i] = r;
        d.data[i + 1] = gg;
        d.data[i + 2] = b;
        d.data[i + 3] = 255;
      }
    }
    g.putImageData(d, 0, 0);
    byColor.set(rgb, c);
  }
  return c;
}

/**
 * Per-pixel order in which a dying sprite drops away: darkest first, broken
 * up by the Bayer matrix ('dark'), or from the bottom row up ('rise', the
 * wraith). A pixel is gone once the threshold passes its key.
 */
export function dissolveKeys(img: HTMLImageElement | HTMLCanvasElement, mode: 'dark' | 'rise'): Float32Array {
  const c = document.createElement('canvas');
  c.width = img.width;
  c.height = img.height;
  const g = c.getContext('2d')!;
  g.drawImage(img, 0, 0);
  const d = g.getImageData(0, 0, c.width, c.height).data;
  const keys = new Float32Array(c.width * c.height);
  for (let y = 0; y < c.height; y++) {
    for (let x = 0; x < c.width; x++) {
      const i = y * c.width + x;
      const l = (d[i * 4]! * 0.3 + d[i * 4 + 1]! * 0.59 + d[i * 4 + 2]! * 0.11) / 255;
      const b = bayer(x, y);
      keys[i] = mode === 'dark' ? Math.min(0.999, l * 1.6) * 0.6 + b * 0.4 : (1 - y / c.height) * 0.75 + b * 0.25;
    }
  }
  return keys;
}

/** `img` with every pixel whose key is below `t` cleared, into `out` (reused). */
export function dissolved(img: HTMLImageElement | HTMLCanvasElement, keys: Float32Array, t: number, out: HTMLCanvasElement): HTMLCanvasElement {
  out.width = img.width;
  out.height = img.height;
  const g = out.getContext('2d')!;
  g.drawImage(img, 0, 0);
  const d = g.getImageData(0, 0, out.width, out.height);
  for (let i = 0; i < keys.length; i++) if (keys[i]! < t) d.data[i * 4 + 3] = 0;
  g.putImageData(d, 0, 0);
  return out;
}
