import { describe, expect, it } from 'vitest';
import { NavGrid } from './navGrid';
import { findCellPath, findPath, resolveDestination, segmentClear, smoothPath } from './pathfinding';
import type { Point } from './sceneTypes';
import { WalkMask } from './walkMask';

/** Build a grid from cell rows ('.' open, '#' blocked) with 1-px cells. */
function cells(rows: string[]): NavGrid {
  return new NavGrid(WalkMask.fromRows(rows), 1);
}

/** Every point along the polyline, sampled finely, lies in a walkable cell. */
function polylineIsClear(grid: NavGrid, pts: readonly Point[]): boolean {
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1]!, b = pts[i]!;
    const n = Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) * 50) + 1;
    for (let k = 0; k <= n; k++) {
      const p = { x: a.x + ((b.x - a.x) * k) / n, y: a.y + ((b.y - a.y) * k) / n };
      if (!grid.isWalkablePoint(p)) return false;
    }
  }
  return true;
}

const ROOM = [
  '..........',
  '..........',
  '....#.....',
  '....#.....',
  '....#.....',
  '....#.....',
  '....#.....',
  '..........',
];

describe('A*', () => {
  it('finds a path around a wall through walkable cells only', () => {
    const g = cells(ROOM);
    const path = findCellPath(g, { cx: 1, cy: 4 }, { cx: 8, cy: 4 })!;
    expect(path[0]).toEqual({ cx: 1, cy: 4 });
    expect(path.at(-1)).toEqual({ cx: 8, cy: 4 });
    expect(path.every((c) => g.isWalkableCell(c.cx, c.cy))).toBe(true);
    for (let i = 1; i < path.length; i++) {
      const d = Math.max(Math.abs(path[i]!.cx - path[i - 1]!.cx), Math.abs(path[i]!.cy - path[i - 1]!.cy));
      expect(d).toBe(1); // 8-connected steps
    }
  });

  it('uses diagonals (8 directions)', () => {
    const g = cells(['.....', '.....', '.....', '.....', '.....']);
    expect(findCellPath(g, { cx: 0, cy: 0 }, { cx: 4, cy: 4 })).toHaveLength(5);
  });

  it('never squeezes diagonally between two blocked cells', () => {
    const g = cells(['.#', '#.']);
    expect(findCellPath(g, { cx: 0, cy: 0 }, { cx: 1, cy: 1 })).toBeNull();
  });

  it('returns null when the goal is walled off', () => {
    const g = cells(['..#..', '..#..', '..#..']);
    expect(findCellPath(g, { cx: 0, cy: 1 }, { cx: 4, cy: 1 })).toBeNull();
  });
});

describe('line of sight', () => {
  const g = cells(ROOM);

  it('is blocked by a wall in between', () => {
    expect(segmentClear(g, { x: 1.5, y: 4.5 }, { x: 8.5, y: 4.5 })).toBe(false);
  });

  it('is clear in open space', () => {
    expect(segmentClear(g, { x: 1.5, y: 0.5 }, { x: 8.5, y: 1.5 })).toBe(true);
  });

  it('refuses to slip through a blocked corner exactly', () => {
    const c = cells(['.#', '#.']);
    expect(segmentClear(c, { x: 0.5, y: 0.5 }, { x: 1.5, y: 1.5 })).toBe(false);
  });

  it('catches a wall that only clips a corner of the segment', () => {
    const c = cells(['...', '.#.', '...']);
    expect(segmentClear(c, { x: 0.5, y: 0.9 }, { x: 2.5, y: 1.2 })).toBe(false);
  });
});

describe('smoothed paths', () => {
  it('drops unneeded waypoints and stays off blocked cells', () => {
    const g = cells(ROOM);
    const raw = findCellPath(g, { cx: 1, cy: 4 }, { cx: 8, cy: 4 })!.map((c) => g.cellCenter(c));
    const smooth = smoothPath(g, raw);
    expect(smooth.length).toBeLessThan(raw.length);
    expect(smooth.length).toBeGreaterThanOrEqual(3); // must bend around the wall
    expect(polylineIsClear(g, smooth)).toBe(true);
  });

  it('is a straight line when nothing is in the way', () => {
    const g = cells(['......', '......', '......']);
    expect(findPath(g, { x: 0.5, y: 0.5 }, { x: 5.5, y: 2.5 })).toEqual([{ x: 5.5, y: 2.5 }]);
  });

  it('never passes through blocked cells on random mazes', () => {
    let seed = 7;
    const rnd = () => ((seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
    for (let trial = 0; trial < 30; trial++) {
      const rows = Array.from({ length: 24 }, () => Array.from({ length: 32 }, () => (rnd() < 0.25 ? '#' : '.')).join(''));
      const g = cells(rows);
      const open: Point[] = [];
      for (let y = 0; y < 24; y++) for (let x = 0; x < 32; x++) if (rows[y]![x] === '.') open.push({ x: x + 0.5, y: y + 0.5 });
      const from = open[0]!;
      const to = open.at(-1)!;
      const path = findPath(g, from, to);
      if (!path) continue;
      expect(path.at(-1)).toEqual(to);
      expect(polylineIsClear(g, [from, ...path])).toBe(true);
    }
  });
});

describe('resolveDestination', () => {
  const g = cells([
    '..........',
    '..........',
    '...####...',
    '...####...',
    '..........',
  ]);

  it('keeps a walkable, reachable target as is', () => {
    expect(resolveDestination(g, { x: 0.5, y: 0.5 }, { x: 8.5, y: 4.5 })).toEqual({ point: { x: 8.5, y: 4.5 }, exact: true });
  });

  it('moves a blocked target to the nearest walkable point', () => {
    const d = resolveDestination(g, { x: 0.5, y: 0.5 }, { x: 4.2, y: 2.3 })!;
    expect(d.exact).toBe(false);
    expect(g.isWalkablePoint(d.point)).toBe(true);
    // Nearest cell is straight above the click, at (4, 1).
    expect(g.cellAt(d.point)).toEqual({ cx: 4, cy: 1 });
  });

  it('ignores walkable islands the hero cannot reach', () => {
    const island = cells(['..#...', '..#.#.', '..#...', '..####']);
    // (4,1) is blocked; the nearest open cells are on the closed-off island,
    // so the hero is sent to the nearest point on his own side instead.
    const d = resolveDestination(island, { x: 0.5, y: 0.5 }, { x: 4.5, y: 1.5 })!;
    expect(d.point.x).toBeLessThan(2);
  });
});
