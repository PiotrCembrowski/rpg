import type { Point } from './sceneTypes';
import type { WalkMask } from './walkMask';

export const NAV_CELL_SIZE = 4;

export interface Cell {
  readonly cx: number;
  readonly cy: number;
}

/**
 * Coarse navigation grid over a walk mask. A cell is walkable only if every
 * pixel in it is walkable, so paths through walkable cells never touch a
 * blocked pixel.
 */
export class NavGrid {
  readonly cols: number;
  readonly rows: number;
  readonly walkable: Uint8Array;

  constructor(
    mask: WalkMask,
    readonly cellSize = NAV_CELL_SIZE,
  ) {
    this.cols = Math.ceil(mask.width / cellSize);
    this.rows = Math.ceil(mask.height / cellSize);
    this.walkable = new Uint8Array(this.cols * this.rows);
    for (let cy = 0; cy < this.rows; cy++) {
      for (let cx = 0; cx < this.cols; cx++) {
        let ok = 1;
        for (let y = cy * cellSize; ok && y < (cy + 1) * cellSize; y++) {
          for (let x = cx * cellSize; x < (cx + 1) * cellSize; x++) {
            if (!mask.isWalkable(x, y)) { ok = 0; break; }
          }
        }
        this.walkable[cy * this.cols + cx] = ok;
      }
    }
  }

  inBounds(cx: number, cy: number): boolean {
    return cx >= 0 && cy >= 0 && cx < this.cols && cy < this.rows;
  }

  isWalkableCell(cx: number, cy: number): boolean {
    return this.inBounds(cx, cy) && this.walkable[cy * this.cols + cx] === 1;
  }

  cellAt(p: Point): Cell {
    return { cx: Math.floor(p.x / this.cellSize), cy: Math.floor(p.y / this.cellSize) };
  }

  isWalkablePoint(p: Point): boolean {
    const c = this.cellAt(p);
    return this.isWalkableCell(c.cx, c.cy);
  }

  cellCenter(c: Cell): Point {
    return { x: (c.cx + 0.5) * this.cellSize, y: (c.cy + 0.5) * this.cellSize };
  }

  index(c: Cell): number {
    return c.cy * this.cols + c.cx;
  }

  /** Cells reachable from `start` (8-way, no corner cutting). */
  reachableFrom(start: Cell): Uint8Array {
    const seen = new Uint8Array(this.cols * this.rows);
    if (!this.isWalkableCell(start.cx, start.cy)) return seen;
    const queue = [this.index(start)];
    seen[queue[0]!] = 1;
    while (queue.length) {
      const i = queue.pop()!;
      const cx = i % this.cols;
      const cy = (i - cx) / this.cols;
      for (const [dx, dy] of NEIGHBOURS_8) {
        const nx = cx + dx, ny = cy + dy;
        if (!this.canStep(cx, cy, dx, dy)) continue;
        const ni = ny * this.cols + nx;
        if (!seen[ni]) { seen[ni] = 1; queue.push(ni); }
      }
    }
    return seen;
  }

  /** Can we move one cell by (dx, dy)? Diagonals may not cut blocked corners. */
  canStep(cx: number, cy: number, dx: number, dy: number): boolean {
    if (!this.isWalkableCell(cx + dx, cy + dy)) return false;
    if (dx !== 0 && dy !== 0) return this.isWalkableCell(cx + dx, cy) && this.isWalkableCell(cx, cy + dy);
    return true;
  }

  /**
   * Walkable cell nearest to `p` (by distance from `p` to the cell's area).
   * If `allowed` is given, only cells marked there are considered — pass the
   * hero's reachable set so the answer is always somewhere he can get to.
   */
  nearestWalkableCell(p: Point, allowed?: Uint8Array): Cell | null {
    let best: Cell | null = null;
    let bestD = Infinity;
    const s = this.cellSize;
    for (let cy = 0; cy < this.rows; cy++) {
      for (let cx = 0; cx < this.cols; cx++) {
        const i = cy * this.cols + cx;
        if (this.walkable[i] !== 1 || (allowed && !allowed[i])) continue;
        const nx = Math.max(cx * s, Math.min(p.x, (cx + 1) * s));
        const ny = Math.max(cy * s, Math.min(p.y, (cy + 1) * s));
        const d = (nx - p.x) ** 2 + (ny - p.y) ** 2;
        if (d < bestD) { bestD = d; best = { cx, cy }; }
      }
    }
    return best;
  }

  /**
   * Point inside `cell` closest to `p`, kept a fraction of a pixel inside so
   * it rounds to a pixel of that cell.
   */
  clampToCell(p: Point, cell: Cell): Point {
    const s = this.cellSize;
    const clamp = (v: number, lo: number) => Math.max(lo + 0.5, Math.min(v, lo + s - 0.5));
    return { x: clamp(p.x, cell.cx * s), y: clamp(p.y, cell.cy * s) };
  }
}

export const NEIGHBOURS_8: ReadonlyArray<readonly [number, number]> = [
  [1, 0], [-1, 0], [0, 1], [0, -1],
  [1, 1], [1, -1], [-1, 1], [-1, -1],
];
