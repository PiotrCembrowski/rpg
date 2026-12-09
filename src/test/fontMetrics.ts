import { readFileSync } from 'node:fs';
import { inflateSync } from 'node:zlib';

/**
 * Advance widths from a WOFF (1.0) font — enough to measure dialogue text
 * in tests the way the browser lays it out, without a font library. Reads
 * `head` (units per em), `hhea` (metric count), `hmtx` and a format 4 `cmap`.
 * Kerning (GPOS) is ignored; callers keep a pixel or two of slack.
 */
export function readWoffAdvances(path: string): { unitsPerEm: number; advance: (codePoint: number) => number | null } {
  const buf = readFileSync(path);
  if (buf.toString('ascii', 0, 4) !== 'wOFF') throw new Error(`${path}: not a WOFF file`);
  const count = buf.readUInt16BE(12);
  const tables = new Map<string, Buffer>();
  for (let i = 0; i < count; i++) {
    const e = 44 + i * 20;
    const tag = buf.toString('ascii', e, e + 4);
    const offset = buf.readUInt32BE(e + 4);
    const compLength = buf.readUInt32BE(e + 8);
    const origLength = buf.readUInt32BE(e + 12);
    const data = buf.subarray(offset, offset + compLength);
    tables.set(tag, compLength < origLength ? inflateSync(data) : data);
  }
  const table = (tag: string): Buffer => {
    const t = tables.get(tag);
    if (!t) throw new Error(`${path}: no ${tag} table`);
    return t;
  };

  const unitsPerEm = table('head').readUInt16BE(18);
  const numberOfHMetrics = table('hhea').readUInt16BE(34);
  const hmtx = table('hmtx');
  const advanceOf = (glyph: number): number => hmtx.readUInt16BE(Math.min(glyph, numberOfHMetrics - 1) * 4);

  const cmap = table('cmap');
  let sub = -1;
  for (let i = 0; i < cmap.readUInt16BE(2); i++) {
    const platform = cmap.readUInt16BE(4 + i * 8);
    const encoding = cmap.readUInt16BE(6 + i * 8);
    const offset = cmap.readUInt32BE(8 + i * 8);
    if (((platform === 3 && encoding === 1) || platform === 0) && cmap.readUInt16BE(offset) === 4) sub = offset;
  }
  if (sub < 0) throw new Error(`${path}: no format 4 cmap`);
  const segX2 = cmap.readUInt16BE(sub + 6);
  const ends = sub + 14;
  const starts = ends + segX2 + 2;
  const deltas = starts + segX2;
  const rangeOffsets = deltas + segX2;

  const glyphFor = (cp: number): number => {
    for (let s = 0; s < segX2 / 2; s++) {
      if (cp > cmap.readUInt16BE(ends + s * 2)) continue;
      const start = cmap.readUInt16BE(starts + s * 2);
      if (cp < start) return 0;
      const delta = cmap.readInt16BE(deltas + s * 2);
      const ro = cmap.readUInt16BE(rangeOffsets + s * 2);
      if (ro === 0) return (cp + delta) & 0xffff;
      const g = cmap.readUInt16BE(rangeOffsets + s * 2 + ro + (cp - start) * 2);
      return g === 0 ? 0 : (g + delta) & 0xffff;
    }
    return 0;
  };

  return {
    unitsPerEm,
    advance: (cp) => {
      const g = glyphFor(cp);
      return g === 0 ? null : advanceOf(g);
    },
  };
}

/** A measure function (logical pixels at `sizePx`) from a WOFF file; throws on a missing glyph. */
export function woffMeasure(path: string, sizePx: number): (text: string) => number {
  const font = readWoffAdvances(path);
  return (text) => {
    let units = 0;
    for (const ch of text) {
      const a = font.advance(ch.codePointAt(0)!);
      if (a === null) throw new Error(`${path}: no glyph for "${ch}"`);
      units += a;
    }
    return (units / font.unitsPerEm) * sizePx;
  };
}
