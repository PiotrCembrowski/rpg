/**
 * Pixel walkability from walkmask.png: white = the feet may stand here.
 * `data` holds one byte per pixel, 1 = walkable.
 */
export class WalkMask {
  constructor(
    readonly width: number,
    readonly height: number,
    readonly data: Uint8Array,
  ) {
    if (data.length !== width * height) throw new Error('WalkMask size mismatch');
  }

  /** Build from RGBA pixels (e.g. ImageData.data); bright pixels are walkable. */
  static fromRgba(width: number, height: number, rgba: ArrayLike<number>): WalkMask {
    const data = new Uint8Array(width * height);
    for (let i = 0; i < data.length; i++) data[i] = (rgba[i * 4] ?? 0) >= 128 ? 1 : 0;
    return new WalkMask(width, height, data);
  }

  /** Build from rows of text, '#' or '.' = blocked / walkable (for tests). */
  static fromRows(rows: readonly string[]): WalkMask {
    const h = rows.length;
    const w = rows[0]?.length ?? 0;
    const data = new Uint8Array(w * h);
    rows.forEach((r, y) => {
      for (let x = 0; x < w; x++) data[y * w + x] = r[x] === '.' ? 1 : 0;
    });
    return new WalkMask(w, h, data);
  }

  isWalkable(x: number, y: number): boolean {
    const ix = Math.floor(x);
    const iy = Math.floor(y);
    if (ix < 0 || iy < 0 || ix >= this.width || iy >= this.height) return false;
    return this.data[iy * this.width + ix] === 1;
  }
}
