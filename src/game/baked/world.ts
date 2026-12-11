import type { BakedSceneData, Vec3 } from './bakedTypes';

/** Screen position (in the background image) of a world point. */
export function project(proj: BakedSceneData['projection'], x: number, y: number, z: number): { sx: number; sy: number } {
  return { sx: x - y + proj.ox, sy: (x + y) / 2 - z + proj.oy };
}

/**
 * Held input (screen directions, y down) to a world direction of length ≤ 1.
 * up = (−1,−1)/√2, right = (+1,−1)/√2, down = (+1,+1)/√2, left = (−1,+1)/√2;
 * diagonals combine (screen up-right walks straight along −y).
 */
export function screenToWorldDir(sx: number, sy: number): { x: number; y: number } | null {
  let x = (sx + sy) / Math.SQRT2;
  let y = (sy - sx) / Math.SQRT2;
  const len = Math.hypot(x, y);
  if (len < 1e-6) return null;
  if (len > 1) {
    x /= len;
    y /= len;
  }
  return { x, y };
}

/** Character collision radius in world units. */
export const BODY_RADIUS = 6;

/**
 * The top-down walk grid: cell (col, row) covers x ∈ [col·cell, (col+1)·cell),
 * y ∈ [row·cell, (row+1)·cell). Outside the grid is blocked.
 */
export class WalkGrid {
  constructor(
    readonly cols: number,
    readonly rows: number,
    readonly cell: number,
    /** 1 = walkable. */
    private readonly walk: Uint8Array,
    /** Floor height per cell, in world units. */
    private readonly floor: Uint8Array,
  ) {}

  /** From walk.png / floor.png bytes (one per cell; walk 255 = walkable). */
  static fromBytes(cols: number, rows: number, cell: number, walk: ArrayLike<number>, floor: ArrayLike<number>): WalkGrid {
    return new WalkGrid(cols, rows, cell, Uint8Array.from(walk, (v) => (v >= 128 ? 1 : 0)), Uint8Array.from(floor));
  }

  walkableCell(col: number, row: number): boolean {
    return col >= 0 && row >= 0 && col < this.cols && row < this.rows && this.walk[row * this.cols + col] === 1;
  }

  walkableAt(x: number, y: number): boolean {
    return this.walkableCell(Math.floor(x / this.cell), Math.floor(y / this.cell));
  }

  /** Floor height under a point (nearest cell inside the grid). */
  floorAt(x: number, y: number): number {
    const col = Math.max(0, Math.min(this.cols - 1, Math.floor(x / this.cell)));
    const row = Math.max(0, Math.min(this.rows - 1, Math.floor(y / this.cell)));
    return this.floor[row * this.cols + col]!;
  }

  /** No blocked cell reaches inside the circle (touching is allowed). */
  circleFree(x: number, y: number, r: number): boolean {
    const c = this.cell;
    const c0 = Math.floor((x - r) / c);
    const c1 = Math.floor((x + r) / c);
    const r0 = Math.floor((y - r) / c);
    const r1 = Math.floor((y + r) / c);
    for (let row = r0; row <= r1; row++) {
      for (let col = c0; col <= c1; col++) {
        if (this.walkableCell(col, row)) continue;
        const dx = Math.max(col * c - x, 0, x - (col + 1) * c);
        const dy = Math.max(row * c - y, 0, y - (row + 1) * c);
        if (dx * dx + dy * dy < r * r) return false;
      }
    }
    return true;
  }
}

/** Something round that blocks walking (an NPC). */
export interface Blocker {
  readonly x: number;
  readonly y: number;
}

/**
 * Move a radius-`r` circle by (dx, dy), x then y separately so it slides
 * along walls. Each axis takes the longest of the full step, ½ and ¼ that
 * fits. Blockers (NPCs, also radius r) only stop moves that get closer, so a
 * body that starts overlapping one can always walk away.
 */
export function moveCircle(
  grid: WalkGrid,
  pos: { readonly x: number; readonly y: number },
  dx: number,
  dy: number,
  r = BODY_RADIUS,
  blockers: readonly Blocker[] = [],
): { x: number; y: number } {
  const free = (fromX: number, fromY: number, x: number, y: number): boolean => {
    if (!grid.circleFree(x, y, r)) return false;
    for (const b of blockers) {
      const d = Math.hypot(x - b.x, y - b.y);
      if (d < 2 * r && d < Math.hypot(fromX - b.x, fromY - b.y)) return false;
    }
    return true;
  };
  let { x, y } = pos;
  for (const f of [1, 0.5, 0.25]) {
    if (dx !== 0 && free(x, y, x + dx * f, y)) {
      x += dx * f;
      break;
    }
  }
  for (const f of [1, 0.5, 0.25]) {
    if (dy !== 0 && free(x, y, x, y + dy * f)) {
      y += dy * f;
      break;
    }
  }
  return { x, y };
}

/** Is a world point inside an exit's rect (x0 y0 x1 y1, inclusive)? */
export function inRect(rect: readonly [number, number, number, number], p: { readonly x: number; readonly y: number }): boolean {
  return p.x >= rect[0] && p.x <= rect[2] && p.y >= rect[1] && p.y <= rect[3];
}

/** Nearest free spot to `p` (searching outwards ring by ring); `p` itself when it is free. */
export function nearestFree(grid: WalkGrid, p: Vec3, r = BODY_RADIUS): Vec3 {
  if (grid.circleFree(p.x, p.y, r)) return p;
  const step = grid.cell / 2;
  for (let ring = 1; ring < 64; ring++) {
    for (let i = -ring; i <= ring; i++) {
      for (const [ox, oy] of [
        [i, -ring],
        [i, ring],
        [-ring, i],
        [ring, i],
      ] as const) {
        const x = p.x + ox * step;
        const y = p.y + oy * step;
        if (grid.circleFree(x, y, r)) return { x, y, z: grid.floorAt(x, y) };
      }
    }
  }
  return p;
}
