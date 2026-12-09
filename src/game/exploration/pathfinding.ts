import { NEIGHBOURS_8, type Cell, type NavGrid } from './navGrid';
import type { Point } from './sceneTypes';

const SQRT2 = Math.SQRT2;

/** A* over the nav grid, 8 directions, octile heuristic, no corner cutting. */
export function findCellPath(grid: NavGrid, start: Cell, goal: Cell): Cell[] | null {
  if (!grid.isWalkableCell(start.cx, start.cy) || !grid.isWalkableCell(goal.cx, goal.cy)) return null;
  const n = grid.cols * grid.rows;
  const g = new Float64Array(n).fill(Infinity);
  const came = new Int32Array(n).fill(-1);
  const closed = new Uint8Array(n);
  const s = grid.index(start);
  const t = grid.index(goal);
  const h = (i: number) => {
    const dx = Math.abs((i % grid.cols) - goal.cx);
    const dy = Math.abs(Math.floor(i / grid.cols) - goal.cy);
    return Math.max(dx, dy) + (SQRT2 - 1) * Math.min(dx, dy);
  };
  const open = new MinHeap();
  g[s] = 0;
  open.push(s, h(s));
  while (open.size) {
    const i = open.pop();
    if (i === t) break;
    if (closed[i]) continue;
    closed[i] = 1;
    const cx = i % grid.cols;
    const cy = (i - cx) / grid.cols;
    for (const [dx, dy] of NEIGHBOURS_8) {
      if (!grid.canStep(cx, cy, dx, dy)) continue;
      const ni = (cy + dy) * grid.cols + cx + dx;
      if (closed[ni]) continue;
      const cost = g[i]! + (dx !== 0 && dy !== 0 ? SQRT2 : 1);
      if (cost < g[ni]!) {
        g[ni] = cost;
        came[ni] = i;
        open.push(ni, cost + h(ni));
      }
    }
  }
  if (s !== t && came[t] === -1) return null;
  const path: Cell[] = [];
  for (let i = t; i !== -1; i = i === s ? -1 : came[i]!) {
    path.push({ cx: i % grid.cols, cy: Math.floor(i / grid.cols) });
  }
  return path.reverse();
}

/**
 * True if the straight segment a→b only crosses walkable cells. Exact grid
 * traversal (Amanatides–Woo); when the segment passes exactly through a cell
 * corner both side cells must be walkable.
 */
export function segmentClear(grid: NavGrid, a: Point, b: Point): boolean {
  const s = grid.cellSize;
  let cx = Math.floor(a.x / s);
  let cy = Math.floor(a.y / s);
  const ex = Math.floor(b.x / s);
  const ey = Math.floor(b.y / s);
  if (!grid.isWalkableCell(cx, cy)) return false;
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const stepX = Math.sign(dx);
  const stepY = Math.sign(dy);
  const tDeltaX = stepX !== 0 ? s / Math.abs(dx) : Infinity;
  const tDeltaY = stepY !== 0 ? s / Math.abs(dy) : Infinity;
  let tMaxX = stepX > 0 ? ((cx + 1) * s - a.x) / dx : stepX < 0 ? (cx * s - a.x) / dx : Infinity;
  let tMaxY = stepY > 0 ? ((cy + 1) * s - a.y) / dy : stepY < 0 ? (cy * s - a.y) / dy : Infinity;
  const EPS = 1e-9;
  let guard = grid.cols + grid.rows + 4;
  while ((cx !== ex || cy !== ey) && guard-- > 0) {
    if (Math.abs(tMaxX - tMaxY) < EPS) {
      if (tMaxX > 1) break;
      // Through a corner: both neighbours must be open, then the diagonal.
      if (!grid.isWalkableCell(cx + stepX, cy) || !grid.isWalkableCell(cx, cy + stepY)) return false;
      cx += stepX;
      cy += stepY;
      tMaxX += tDeltaX;
      tMaxY += tDeltaY;
    } else if (tMaxX < tMaxY) {
      if (tMaxX > 1) break;
      cx += stepX;
      tMaxX += tDeltaX;
    } else {
      if (tMaxY > 1) break;
      cy += stepY;
      tMaxY += tDeltaY;
    }
    if (!grid.isWalkableCell(cx, cy)) return false;
  }
  return true;
}

/** String-pulling: keep only the waypoints needed for line of sight. */
export function smoothPath(grid: NavGrid, points: readonly Point[]): Point[] {
  if (points.length <= 2) return [...points];
  const out: Point[] = [points[0]!];
  let anchor = 0;
  while (anchor < points.length - 1) {
    let next = anchor + 1;
    for (let j = points.length - 1; j > anchor + 1; j--) {
      if (segmentClear(grid, points[anchor]!, points[j]!)) { next = j; break; }
    }
    out.push(points[next]!);
    anchor = next;
  }
  return out;
}

export interface Destination {
  /** Where the hero will actually stop (walkable, reachable). */
  readonly point: Point;
  /** False when the requested point was blocked/unreachable and was moved. */
  readonly exact: boolean;
}

/**
 * Where to walk when the player asks for `target`: the point itself if it is
 * on a walkable cell the hero can reach, otherwise the nearest point of the
 * nearest such cell.
 */
export function resolveDestination(grid: NavGrid, from: Point, target: Point): Destination | null {
  const startCell = startCellFor(grid, from);
  if (!startCell) return null;
  const reachable = grid.reachableFrom(startCell);
  const tc = grid.cellAt(target);
  if (grid.inBounds(tc.cx, tc.cy) && reachable[grid.index(tc)]) return { point: target, exact: true };
  const cell = grid.nearestWalkableCell(target, reachable);
  return cell ? { point: grid.clampToCell(target, cell), exact: false } : null;
}

/** The hero's cell, or the nearest walkable one if he stands on a blocked cell. */
export function startCellFor(grid: NavGrid, from: Point): Cell | null {
  const c = grid.cellAt(from);
  return grid.isWalkableCell(c.cx, c.cy) ? c : grid.nearestWalkableCell(from);
}

/**
 * Full click-to-move route: A* on cells, then smoothed. Returns waypoints
 * after `from` (the last one is `to`), or null if there is no route.
 * `to` must lie on a walkable cell (see resolveDestination).
 */
export function findPath(grid: NavGrid, from: Point, to: Point): Point[] | null {
  const startCell = startCellFor(grid, from);
  if (!startCell) return null;
  const goalCell = grid.cellAt(to);
  const cells = findCellPath(grid, startCell, goalCell);
  if (!cells) return null;
  const fromOnGrid = grid.isWalkablePoint(from);
  const pts: Point[] = [fromOnGrid ? from : grid.cellCenter(startCell)];
  for (let i = 1; i < cells.length - 1; i++) pts.push(grid.cellCenter(cells[i]!));
  pts.push(to);
  const smooth = smoothPath(grid, pts);
  // If the hero stood on a blocked pixel, first step back onto the grid.
  if (!fromOnGrid) return smooth;
  return smooth.slice(1);
}

/** Binary min-heap of (index, priority). */
class MinHeap {
  private ids: number[] = [];
  private pri: number[] = [];

  get size(): number {
    return this.ids.length;
  }

  push(id: number, p: number): void {
    this.ids.push(id);
    this.pri.push(p);
    let i = this.ids.length - 1;
    while (i > 0) {
      const parent = (i - 1) >> 1;
      if (this.pri[parent]! <= p) break;
      this.swap(i, parent);
      i = parent;
    }
  }

  pop(): number {
    const top = this.ids[0]!;
    const lastId = this.ids.pop()!;
    const lastP = this.pri.pop()!;
    if (this.ids.length) {
      this.ids[0] = lastId;
      this.pri[0] = lastP;
      let i = 0;
      for (;;) {
        const l = 2 * i + 1;
        const r = l + 1;
        let m = i;
        if (l < this.ids.length && this.pri[l]! < this.pri[m]!) m = l;
        if (r < this.ids.length && this.pri[r]! < this.pri[m]!) m = r;
        if (m === i) break;
        this.swap(i, m);
        i = m;
      }
    }
    return top;
  }

  private swap(a: number, b: number): void {
    [this.ids[a], this.ids[b]] = [this.ids[b]!, this.ids[a]!];
    [this.pri[a], this.pri[b]] = [this.pri[b]!, this.pri[a]!];
  }
}
