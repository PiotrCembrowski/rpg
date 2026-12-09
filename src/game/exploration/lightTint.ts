export const LIGHT_MIN_FACTOR = 0.55;
export const LIGHT_MAX_FACTOR = 1.1;

/**
 * Brightness factor for a light-map level (0–255): linear 0.55 → 1.1,
 * clamped, in whole percent (so tinted sprites can be cached per value).
 */
export function lightFactorPercent(level: number): number {
  const l = Math.max(0, Math.min(255, level));
  const f = LIGHT_MIN_FACTOR + (l / 255) * (LIGHT_MAX_FACTOR - LIGHT_MIN_FACTOR);
  return Math.round(Math.max(LIGHT_MIN_FACTOR, Math.min(LIGHT_MAX_FACTOR, f)) * 100);
}

/** Multiply RGB by percent/100 (floored, capped at 255); alpha untouched. In place. */
export function tintRgba(rgba: Uint8ClampedArray, percent: number): void {
  for (let i = 0; i < rgba.length; i += 4) {
    rgba[i] = Math.min(255, Math.floor((rgba[i]! * percent) / 100));
    rgba[i + 1] = Math.min(255, Math.floor((rgba[i + 1]! * percent) / 100));
    rgba[i + 2] = Math.min(255, Math.floor((rgba[i + 2]! * percent) / 100));
  }
}

/**
 * Light map sampler + per-level cache of tinted copies of a sprite sheet.
 * Tinting is a pure multiply — never a blur.
 */
export class LightTinter {
  private readonly cache = new Map<number, HTMLCanvasElement>();
  private source: ImageData | null = null;

  constructor(
    private readonly sheet: CanvasImageSource & { width: number; height: number },
    private readonly lightMap: { width: number; height: number; data: Uint8Array } | null,
  ) {}

  /** Light level (0–255) at a point; 255 when the scene has no light map. */
  levelAt(x: number, y: number): number {
    const m = this.lightMap;
    if (!m) return 255;
    const ix = Math.max(0, Math.min(m.width - 1, Math.round(x)));
    const iy = Math.max(0, Math.min(m.height - 1, Math.round(y)));
    return m.data[iy * m.width + ix] ?? 255;
  }

  /** Sheet tinted for the light at `feet`. */
  sheetFor(feetX: number, feetY: number): CanvasImageSource {
    return this.sheetForLevel(this.levelAt(feetX, feetY));
  }

  /** Sheet tinted for a light level (0–255). */
  sheetForLevel(level: number): CanvasImageSource {
    const pct = lightFactorPercent(level);
    let c = this.cache.get(pct);
    if (!c) {
      c = document.createElement('canvas');
      c.width = this.sheet.width;
      c.height = this.sheet.height;
      const ctx = c.getContext('2d', { willReadFrequently: true })!;
      if (!this.source) {
        ctx.drawImage(this.sheet, 0, 0);
        this.source = ctx.getImageData(0, 0, c.width, c.height);
      }
      const img = new ImageData(new Uint8ClampedArray(this.source.data), c.width, c.height);
      tintRgba(img.data, pct);
      ctx.putImageData(img, 0, 0);
      this.cache.set(pct, c);
    }
    return c;
  }
}
