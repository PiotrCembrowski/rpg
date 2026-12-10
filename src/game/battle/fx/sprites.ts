/**
 * Fighter sprites, prepared once per battle for the stage's light:
 *  - `lit`: the art tinted by the night's ambient colour, with a one-pixel
 *    rim of moonlight on the edges that face the moon and a darker edge on
 *    the far side (so the figures sit in the scene instead of on it);
 *  - `white`: a flat silhouette for hit flashes and afterimages;
 *  - `grey`: a cold, desaturated copy for heroes who are down.
 * The art itself is never resampled: animation moves whole rows by whole
 * pixels (breathing, leaning, a wraith's tail in the wind).
 */

export const SPRITE_W = 40;
export const SPRITE_H = 64;
/** Row of the feet in every 40×64 sprite. */
export const FEET_ROW = 60;

export interface Lighting {
  /** Multiplied into the art (the night's colour). */
  readonly ambient: readonly [number, number, number];
  /** Moonlight on the rim. */
  readonly rim: readonly [number, number, number];
  /** -1: the moon is to the left, 1: to the right. */
  readonly moonSide: -1 | 1;
}

export interface SpriteSource {
  readonly image: CanvasImageSource;
  readonly sx: number;
  readonly sy: number;
}

export interface FighterArt {
  readonly lit: HTMLCanvasElement;
  readonly white: HTMLCanvasElement;
  readonly grey: HTMLCanvasElement;
  /** Near-black silhouette (figures still in the dark as the fight opens). */
  readonly dark: HTMLCanvasElement;
  /** Lit colours of the opaque pixels, row by row (for the dissolve). */
  readonly rows: ReadonlyArray<ReadonlyArray<{ readonly x: number; readonly color: string }>>;
  /** Columns spanned by ink, for hit boxes and shadows. */
  readonly left: number;
  readonly right: number;
  /** First row with ink. */
  readonly top: number;
}

function canvas(w: number, h: number): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  const g = c.getContext('2d', { willReadFrequently: true })!;
  g.imageSmoothingEnabled = false;
  return [c, g];
}

const hex = (r: number, g: number, b: number) => `#${((1 << 24) | (r << 16) | (g << 8) | b).toString(16).slice(1)}`;

export function prepareFighter(src: SpriteSource, light: Lighting): FighterArt {
  const [base, bg] = canvas(SPRITE_W, SPRITE_H);
  bg.drawImage(src.image, src.sx, src.sy, SPRITE_W, SPRITE_H, 0, 0, SPRITE_W, SPRITE_H);
  const data = bg.getImageData(0, 0, SPRITE_W, SPRITE_H);
  const px = data.data;
  const alpha = (x: number, y: number) => (x < 0 || y < 0 || x >= SPRITE_W || y >= SPRITE_H ? 0 : px[(y * SPRITE_W + x) * 4 + 3]!);
  const lit = new ImageData(SPRITE_W, SPRITE_H);
  const white = new ImageData(SPRITE_W, SPRITE_H);
  const grey = new ImageData(SPRITE_W, SPRITE_H);
  const dark = new ImageData(SPRITE_W, SPRITE_H);
  const rows: Array<Array<{ x: number; color: string }>> = Array.from({ length: SPRITE_H }, () => []);
  let left = SPRITE_W;
  let right = 0;
  let top = SPRITE_H;
  const [ar, ag, ab] = light.ambient;
  const [rr, rg, rb] = light.rim;
  const m = light.moonSide;
  for (let y = 0; y < SPRITE_H; y++) {
    for (let x = 0; x < SPRITE_W; x++) {
      const i = (y * SPRITE_W + x) * 4;
      const a = px[i + 3]!;
      if (a < 128) continue;
      left = Math.min(left, x);
      right = Math.max(right, x);
      top = Math.min(top, y);
      let r = (px[i]! * ar) / 255;
      let g = (px[i + 1]! * ag) / 255;
      let b = (px[i + 2]! * ab) / 255;
      // Moonlit edge (facing the moon, or the top) and shaded far edge.
      const towardMoon = alpha(x + m, y) < 128 || alpha(x + m, y - 1) < 128;
      const topEdge = alpha(x, y - 1) < 128;
      const farEdge = alpha(x - m, y) < 128;
      if (towardMoon || topEdge) {
        const k = towardMoon && topEdge ? 0.55 : 0.38;
        r += (rr - r) * k;
        g += (rg - g) * k;
        b += (rb - b) * k;
      } else if (farEdge) {
        r *= 0.72;
        g *= 0.72;
        b *= 0.78;
      }
      r = Math.round(r);
      g = Math.round(g);
      b = Math.round(b);
      lit.data.set([r, g, b, 255], i);
      white.data.set([246, 242, 232, 255], i);
      dark.data.set([7, 6, 12, 255], i);
      const l = Math.round((px[i]! * 0.3 + px[i + 1]! * 0.59 + px[i + 2]! * 0.11) * 0.68);
      grey.data.set([l * 0.9, l * 0.95, l * 1.15 > 255 ? 255 : l * 1.15, 255], i);
      rows[y]!.push({ x, color: hex(r, g, b) });
    }
  }
  const make = (d: ImageData) => {
    const [c, g] = canvas(SPRITE_W, SPRITE_H);
    g.putImageData(d, 0, 0);
    return c;
  };
  base.width = 0;
  return { lit: make(lit), white: make(white), grey: make(grey), dark: make(dark), rows, left, right, top };
}

export interface Pose {
  /** Pixels the top of the sprite leans right of the feet (shear). */
  readonly lean?: number;
  /** Upper body sinks this many pixels (breathing, kneeling). */
  readonly sink?: number;
  /** Rows above this sink with the body (default 38: the waist). */
  readonly waist?: number;
  /** Per-row horizontal offset on top of the lean (tails, sway). */
  readonly wave?: (row: number) => number;
  /** Rows above this are not drawn (dissolving from the head down). */
  readonly cut?: number;
  /** Bottom rows not drawn (sinking into water or earth). */
  readonly bury?: number;
}

/**
 * Draw `img` (a 40×64 sprite) with its feet at (x, y), bent by `pose`.
 * Rows that move together are drawn as one band; the lower body first, so
 * a sinking chest covers the waist instead of leaving a gap.
 */
export function drawPosed(ctx: CanvasRenderingContext2D, img: CanvasImageSource, x: number, y: number, pose: Pose = {}): void {
  const ox = Math.round(x - SPRITE_W / 2);
  const oy = Math.round(y - FEET_ROW);
  const lean = pose.lean ?? 0;
  const sink = Math.round(pose.sink ?? 0);
  const waist = pose.waist ?? 38;
  const cut = Math.max(0, Math.round(pose.cut ?? 0));
  const shift = (r: number) => Math.round((lean * (FEET_ROW - r)) / FEET_ROW + (pose.wave ? pose.wave(r) : 0));
  const dy = (r: number) => (r < waist ? sink : 0);
  const end = SPRITE_H - Math.max(0, Math.round(pose.bury ?? 0));
  // Bands from the bottom up.
  let r = end - 1;
  while (r >= cut) {
    const sx = shift(r);
    const sy = dy(r);
    let r0 = r;
    while (r0 - 1 >= cut && shift(r0 - 1) === sx && dy(r0 - 1) === sy) r0--;
    ctx.drawImage(img, 0, r0, SPRITE_W, r - r0 + 1, ox + sx, oy + r0 + sy, SPRITE_W, r - r0 + 1);
    r = r0 - 1;
  }
}
