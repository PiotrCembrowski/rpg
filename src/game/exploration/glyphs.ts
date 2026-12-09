import type { Point } from './sceneTypes';

/**
 * Pixel-art bitmaps for the exploration UI, drawn into the pixel buffer.
 * Each is rows of characters; `palette` maps characters to colours, other
 * characters are transparent.
 */
export interface Bitmap {
  readonly rows: readonly string[];
  /** Pixel of the bitmap that sits on the anchor point (feet / destination). */
  readonly origin: Point;
}

export function drawBitmap(
  ctx: CanvasRenderingContext2D,
  bmp: Bitmap,
  at: Point,
  palette: Readonly<Record<string, string>>,
): void {
  const x0 = Math.round(at.x) - bmp.origin.x;
  const y0 = Math.round(at.y) - bmp.origin.y;
  bmp.rows.forEach((row, y) => {
    for (let x = 0; x < row.length; x++) {
      const c = palette[row[x]!];
      if (!c) continue;
      ctx.fillStyle = c;
      ctx.fillRect(x0 + x, y0 + y, 1, 1);
    }
  });
}

/**
 * Hand-placed 36×13 selection ring (37×14 pixels inclusive, as in the
 * Undercroft mockup). O = outer gold line, i = inner dark line.
 */
const SELECTION_RING_36x13: Bitmap = {
  origin: { x: 18, y: 5 },
  rows: [
    '............OOOOOOOOOOOOO............',
    '.......OOOOOiiiiiiiiiiiiiOOOOO.......',
    '....OOOiiiii.............iiiiiOOO....',
    '...Oiii.......................iiiO...',
    '.OOi.............................iOO.',
    'O.i...............................i.O',
    'Oi.................................iO',
    'Oi.................................iO',
    'O.i...............................i.O',
    '.OOi.............................iOO.',
    '...Oiii.......................iiiO...',
    '....OOOiiiii.............iiiiiOOO....',
    '.......OOOOOiiiiiiiiiiiiiOOOOO.......',
    '............OOOOOOOOOOOOO............',
  ],
};

/** Selection ring for a w×h ellipse: the authored one for 36×13, else rasterised. */
export function selectionRing(w: number, h: number): Bitmap {
  if (w === 36 && h === 13) return SELECTION_RING_36x13;
  return rasterRing(w, h);
}

/** Generic two-line ellipse ring (outer O, inner i) for other sizes. */
export function rasterRing(w: number, h: number): Bitmap {
  const W = Math.round(w) + 1;
  const H = Math.round(h) + 1;
  const cx = W / 2;
  const cy = H / 2;
  const inside = (x: number, y: number, inset: number) => {
    const rx = W / 2 - inset;
    const ry = H / 2 - inset;
    if (rx <= 0 || ry <= 0) return false;
    return ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1;
  };
  const edge = (x: number, y: number, inset: number) =>
    inside(x, y, inset) &&
    !(inside(x + 1, y, inset) && inside(x - 1, y, inset) && inside(x, y + 1, inset) && inside(x, y - 1, inset));
  const rows: string[] = [];
  for (let y = 0; y < H; y++) {
    let r = '';
    for (let x = 0; x < W; x++) r += edge(x, y, 0) ? 'O' : edge(x, y, 1) ? 'i' : '.';
    rows.push(r);
  }
  return { rows, origin: { x: Math.floor(W / 2), y: Math.floor(H / 2) - 1 } };
}

/**
 * Move marker, as in the Undercroft mockup: a dark ring (r) with gold
 * pointers (T) above, below and to either side.
 */
export const MOVE_MARKER: Bitmap = {
  origin: { x: 14, y: 9 },
  rows: [
    '.........TTTTTTTTTTT.........',
    '...........TTTTTTT...........',
    '.........rrrrrrrrrrr.........',
    '......rrr.....T.....rrr......',
    '....rr.................rr....',
    '..rr.....................rr..',
    '.r.....T.............T.....r.',
    '.r...TTT.............TTT...r.',
    'r...TTTT.............TTTT...r',
    'r.TTTTTT.............TTTTTT.r',
    'r...TTTT.............TTTT...r',
    '.r...TTT.............TTT...r.',
    '.r.....T.............T.....r.',
    '..rr.....................rr..',
    '....rr.................rr....',
    '......rrr.....T.....rrr......',
    '.........rrrrrrrrrrr.........',
    '...........TTTTTTT...........',
    '.........TTTTTTTTTTT.........',
  ],
};

/** "Examine" mouse cursor: a small pixel eye. */
export const EXAMINE_CURSOR: Bitmap = {
  origin: { x: 5, y: 3 },
  rows: [
    '...ggggg...',
    '.gg.....gg.',
    'g...ddd...g',
    'g..ddwdd..g',
    'g...ddd...g',
    '.gg.....gg.',
    '...ggggg...',
  ],
};

export const EXAMINE_CURSOR_PALETTE = { g: '#C9A961', d: '#786439', w: '#DDD5C4' } as const;

/**
 * Render a bitmap to a PNG data URL for use as a CSS cursor, with a 1px dark
 * outline so it reads on bright webs. `scale` is CSS px per logical pixel.
 */
export function bitmapCursor(bmp: Bitmap, palette: Readonly<Record<string, string>>, scale: number): string {
  const s = Math.max(1, Math.round(scale));
  const w = (bmp.rows[0]?.length ?? 0) + 2;
  const h = bmp.rows.length + 2;
  const c = document.createElement('canvas');
  c.width = w * s;
  c.height = h * s;
  const ctx = c.getContext('2d')!;
  ctx.imageSmoothingEnabled = false;
  const outline = '#0A0908';
  bmp.rows.forEach((row, y) => {
    for (let x = 0; x < row.length; x++) {
      if (!palette[row[x]!]) continue;
      ctx.fillStyle = outline;
      ctx.fillRect(x * s, y * s, 3 * s, 3 * s);
    }
  });
  bmp.rows.forEach((row, y) => {
    for (let x = 0; x < row.length; x++) {
      const col = palette[row[x]!];
      if (!col) continue;
      ctx.fillStyle = col;
      ctx.fillRect((x + 1) * s, (y + 1) * s, s, s);
    }
  });
  const hx = (bmp.origin.x + 1) * s;
  const hy = (bmp.origin.y + 1) * s;
  return `url(${c.toDataURL()}) ${hx} ${hy}, pointer`;
}
