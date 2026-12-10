/**
 * A small hand-made bitmap font for the battle screen: 5×7 capitals,
 * 4-wide lowercase with descenders, digits and the punctuation the battle
 * text uses. Drawn pixel by pixel (no smoothing, no web font), so it sits
 * on the pixel grid at any integer scale.
 *
 * Each glyph is a list of rows, space-separated, from the cap line down:
 * `#` is ink, `.` is empty, `_` is an empty row. Rows 0–6 are above the
 * baseline, rows 7–8 hold descenders.
 */
const GLYPHS: Readonly<Record<string, string>> = {
  A: '.###. #...# #...# ##### #...# #...# #...#',
  B: '####. #...# #...# ####. #...# #...# ####.',
  C: '.###. #...# #.... #.... #.... #...# .###.',
  D: '####. #...# #...# #...# #...# #...# ####.',
  E: '##### #.... #.... ####. #.... #.... #####',
  F: '##### #.... #.... ####. #.... #.... #....',
  G: '.###. #...# #.... #.### #...# #...# .####',
  H: '#...# #...# #...# ##### #...# #...# #...#',
  I: '### .#. .#. .#. .#. .#. ###',
  J: '..### ...#. ...#. ...#. #..#. #..#. .##..',
  K: '#...# #..#. #.#.. ##... #.#.. #..#. #...#',
  L: '#.... #.... #.... #.... #.... #.... #####',
  M: '#...# ##.## #.#.# #.#.# #...# #...# #...#',
  N: '#...# ##..# #.#.# #..## #...# #...# #...#',
  O: '.###. #...# #...# #...# #...# #...# .###.',
  P: '####. #...# #...# ####. #.... #.... #....',
  Q: '.###. #...# #...# #...# #.#.# #..#. .##.#',
  R: '####. #...# #...# ####. #.#.. #..#. #...#',
  S: '.###. #...# #.... .###. ....# #...# .###.',
  T: '##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..',
  U: '#...# #...# #...# #...# #...# #...# .###.',
  V: '#...# #...# #...# #...# #...# .#.#. ..#..',
  W: '#...# #...# #...# #.#.# #.#.# ##.## #...#',
  X: '#...# #...# .#.#. ..#.. .#.#. #...# #...#',
  Y: '#...# #...# .#.#. ..#.. ..#.. ..#.. ..#..',
  Z: '##### ....# ...#. ..#.. .#... #.... #####',
  a: '_ _ .##. ...# .### #..# .###',
  b: '#... #... ###. #..# #..# #..# ###.',
  c: '_ _ .##. #..# #... #..# .##.',
  d: '...# ...# .### #..# #..# #..# .###',
  e: '_ _ .##. #..# #### #... .###',
  f: '..## .#.. ###. .#.. .#.. .#.. .#..',
  g: '_ _ .### #..# #..# #..# .### ...# .##.',
  h: '#... #... ###. #..# #..# #..# #..#',
  i: '# _ # # # # #',
  j: '..# _ ..# ..# ..# ..# ..# #.# .#.',
  k: '#... #... #..# #.#. ##.. #.#. #..#',
  l: '#. #. #. #. #. #. .#',
  m: '_ _ ####. #.#.# #.#.# #.#.# #.#.#',
  n: '_ _ ###. #..# #..# #..# #..#',
  o: '_ _ .##. #..# #..# #..# .##.',
  p: '_ _ ###. #..# #..# #..# ###. #... #...',
  q: '_ _ .### #..# #..# #..# .### ...# ...#',
  r: '_ _ #.# ##. #.. #.. #..',
  s: '_ _ .### #... .##. ...# ###.',
  t: '.#. .#. ### .#. .#. .#. ..#',
  u: '_ _ #..# #..# #..# #..# .###',
  v: '_ _ #...# #...# .#.#. .#.#. ..#..',
  w: '_ _ #...# #...# #.#.# #.#.# .#.#.',
  x: '_ _ #..# #..# .##. #..# #..#',
  y: '_ _ #..# #..# #..# #..# .### ...# .##.',
  z: '_ _ #### ...# .##. #... ####',
  é: '..#. .#.. .##. #..# #### #... .###',
  0: '.###. #...# #...# #...# #...# #...# .###.',
  1: '..#.. .##.. ..#.. ..#.. ..#.. ..#.. .###.',
  2: '.###. #...# ....# ...#. ..#.. .#... #####',
  3: '.###. #...# ....# ..##. ....# #...# .###.',
  4: '...#. ..##. .#.#. #..#. ##### ...#. ...#.',
  5: '##### #.... ####. ....# ....# #...# .###.',
  6: '.###. #.... #.... ####. #...# #...# .###.',
  7: '##### ....# ...#. ..#.. .#... .#... .#...',
  8: '.###. #...# #...# .###. #...# #...# .###.',
  9: '.###. #...# #...# .#### ....# ....# .###.',
  '.': '_ _ _ _ _ _ #',
  ',': '_ _ _ _ _ _ # #',
  '!': '# # # # # _ #',
  '?': '.###. #...# ....# ...#. ..#.. _ ..#..',
  "'": '# #',
  '’': '# #',
  '‘': '# #',
  '"': '#.# #.#',
  '“': '#.# #.#',
  '”': '#.# #.#',
  ':': '_ _ # _ _ # _',
  ';': '_ _ # _ _ # #',
  '-': '_ _ _ ### _ _ _',
  '–': '_ _ _ #### _ _ _',
  '—': '_ _ _ ##### _ _ _',
  '+': '_ ..#.. ..#.. ##### ..#.. ..#.. _',
  '×': '_ _ #...# .#.#. ..#.. .#.#. #...#',
  '/': '....# ...#. ...#. ..#.. .#... .#... #....',
  '(': '.# #. #. #. #. #. .#',
  ')': '#. .# .# .# .# .# #.',
  '%': '##..# ##.#. ...#. ..#.. .#... .#.## #..##',
  '…': '_ _ _ _ _ _ #.#.#',
  '<': '_ ...# ..#. .#.. ..#. ...# _',
  '>': '_ #... .#.. ..#. .#.. #... _',
  '#': '.#.#. ##### .#.#. .#.#. .#.#. ##### .#.#.',
  '&': '.##.. #..#. .##.. .#... #.#.# #..#. .##.#',
  '*': '_ #.#.# .###. ##### .###. #.#.# _',
};

export const FONT_HEIGHT = 9;
/** Cap height: what sits above the baseline. */
export const CAP_HEIGHT = 7;
export const LINE_HEIGHT = 11;
const SPACE_WIDTH = 3;
const LETTER_SPACING = 1;

interface Glyph {
  readonly w: number;
  /** Ink pixels as [x, y] pairs. */
  readonly ink: ReadonlyArray<readonly [number, number]>;
}

function parse(src: string): Glyph {
  const rows = src.split(' ').map((r) => (r === '_' ? '' : r));
  const w = Math.max(...rows.map((r) => r.length));
  const ink: Array<readonly [number, number]> = [];
  rows.forEach((r, y) => {
    for (let x = 0; x < r.length; x++) if (r[x] === '#') ink.push([x, y]);
  });
  return { w, ink };
}

const FONT = new Map<string, Glyph>(Object.entries(GLYPHS).map(([c, s]) => [c, parse(s)]));

/** Characters the font cannot draw (they come out as `?`). */
export function missingGlyphs(text: string): string[] {
  return [...new Set([...text].filter((c) => c !== ' ' && c !== '\n' && !FONT.has(c)))];
}

function glyph(c: string): Glyph {
  return FONT.get(c) ?? FONT.get('?')!;
}

/** Width in font pixels (before scale) of one line. */
export function textWidth(text: string): number {
  let w = 0;
  for (const c of text) w += (c === ' ' ? SPACE_WIDTH : glyph(c).w) + LETTER_SPACING;
  return Math.max(0, w - LETTER_SPACING);
}

/** Break `text` into lines no wider than `max` font pixels. */
export function wrapText(text: string, max: number): string[] {
  const lines: string[] = [];
  for (const para of text.split('\n')) {
    let line = '';
    for (const word of para.split(' ')) {
      const next = line ? `${line} ${word}` : word;
      if (line && textWidth(next) > max) {
        lines.push(line);
        line = word;
      } else line = next;
    }
    lines.push(line);
  }
  return lines;
}

export interface TextStyle {
  readonly color: string;
  /** Integer scale; default 1. */
  readonly scale?: number;
  /** One-pixel drop shadow (down and right) in this colour. */
  readonly shadow?: string;
  /** One-pixel outline all round in this colour (drawn under the shadow). */
  readonly outline?: string;
  /** Lighter colour for the top rows (a two-tone gradient), as in title text. */
  readonly top?: string;
}

const cache = new Map<string, HTMLCanvasElement>();

/** The text rendered once into a small canvas (cached), outline and shadow included. */
export function textImage(text: string, style: TextStyle): HTMLCanvasElement {
  const key = `${text}\u0000${style.color}|${style.scale ?? 1}|${style.shadow ?? ''}|${style.outline ?? ''}|${style.top ?? ''}`;
  let c = cache.get(key);
  if (c) return c;
  const s = style.scale ?? 1;
  const pad = style.outline ? 1 : 0;
  const w = textWidth(text) + pad * 2 + (style.shadow ? 1 : 0);
  const h = FONT_HEIGHT + pad * 2 + (style.shadow ? 1 : 0);
  c = document.createElement('canvas');
  c.width = Math.max(1, w * s);
  c.height = h * s;
  const g = c.getContext('2d')!;
  const plot = (dx: number, dy: number, color: string | ((y: number) => string)) => {
    let x = pad;
    for (const ch of text) {
      if (ch === ' ') {
        x += SPACE_WIDTH + LETTER_SPACING;
        continue;
      }
      const gl = glyph(ch);
      for (const [gx, gy] of gl.ink) {
        g.fillStyle = typeof color === 'string' ? color : color(gy);
        g.fillRect((x + gx + dx) * s, (pad + gy + dy) * s, s, s);
      }
      x += gl.w + LETTER_SPACING;
    }
  };
  if (style.outline) {
    for (const [dx, dy] of [[-1, 0], [1, 0], [0, -1], [0, 1], [-1, -1], [1, -1], [-1, 1], [1, 1]] as const) plot(dx, dy, style.outline);
    if (style.shadow) plot(1, 2, style.outline);
  }
  if (style.shadow) plot(1, 1, style.shadow);
  plot(0, 0, style.top ? (y) => (y < 3 ? style.top! : style.color) : style.color);
  if (cache.size > 400) cache.clear();
  cache.set(key, c);
  return c;
}

export type Align = 'left' | 'center' | 'right';

/**
 * Draw one line with its top-left (or top-centre / top-right) at x, y.
 * Returns the drawn width in canvas pixels.
 */
export function drawText(ctx: CanvasRenderingContext2D, text: string, x: number, y: number, style: TextStyle, align: Align = 'left'): number {
  if (!text) return 0;
  const img = textImage(text, style);
  const s = style.scale ?? 1;
  const pad = style.outline ? s : 0;
  const dx = align === 'center' ? Math.round(x - img.width / 2) : align === 'right' ? Math.round(x - img.width + pad) : Math.round(x - pad);
  ctx.drawImage(img, dx, Math.round(y - pad));
  return img.width;
}
