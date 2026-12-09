import { describe, expect, it } from 'vitest';
import { NavGrid } from './navGrid';
import { WalkMask } from './walkMask';

// 8×8 pixels → 2×2 cells of 4 px.
const mask = WalkMask.fromRows([
  '........',
  '........',
  '........',
  '.......#', // one blocked pixel spoils the top-right cell
  '........',
  '........',
  '#.......', // and one spoils the bottom-left cell
  '........',
]);

describe('NavGrid from a walk mask', () => {
  const grid = new NavGrid(mask, 4);

  it('has one cell per 4×4 pixels', () => {
    expect([grid.cols, grid.rows]).toEqual([2, 2]);
  });

  it('marks a cell walkable only if all its pixels are white', () => {
    expect(grid.isWalkableCell(0, 0)).toBe(true);
    expect(grid.isWalkableCell(1, 0)).toBe(false);
    expect(grid.isWalkableCell(0, 1)).toBe(false);
    expect(grid.isWalkableCell(1, 1)).toBe(true);
  });

  it('treats out of bounds as blocked', () => {
    expect(grid.isWalkableCell(-1, 0)).toBe(false);
    expect(grid.isWalkableCell(2, 0)).toBe(false);
  });

  it('maps points to cells', () => {
    expect(grid.cellAt({ x: 3.9, y: 4 })).toEqual({ cx: 0, cy: 1 });
    expect(grid.cellCenter({ cx: 1, cy: 1 })).toEqual({ x: 6, y: 6 });
  });

  it('does not let diagonals cut blocked corners', () => {
    // (0,0) → (1,1) passes between two blocked cells.
    expect(grid.canStep(0, 0, 1, 1)).toBe(false);
    const reach = grid.reachableFrom({ cx: 0, cy: 0 });
    expect(reach[grid.index({ cx: 1, cy: 1 })]).toBe(0);
  });

  it('builds a mask from RGBA (bright = walkable)', () => {
    const m = WalkMask.fromRgba(2, 1, [255, 255, 255, 255, 0, 0, 0, 255]);
    expect(m.isWalkable(0, 0)).toBe(true);
    expect(m.isWalkable(1, 0)).toBe(false);
  });
});

describe('nearest walkable fallback', () => {
  const grid = new NavGrid(
    WalkMask.fromRows([
      '....####....',
      '....####....',
      '....####....',
      '....####....',
    ]),
    4,
  );

  it('picks the closest walkable cell to a blocked point', () => {
    expect(grid.nearestWalkableCell({ x: 5, y: 2 })).toEqual({ cx: 0, cy: 0 });
    expect(grid.nearestWalkableCell({ x: 7, y: 2 })).toEqual({ cx: 2, cy: 0 });
  });

  it('can be limited to reachable cells', () => {
    const allowed = new Uint8Array(3);
    allowed[0] = 1;
    expect(grid.nearestWalkableCell({ x: 7, y: 2 }, allowed)).toEqual({ cx: 0, cy: 0 });
  });

  it('clamps the requested point into that cell, inside its pixels', () => {
    const p = grid.clampToCell({ x: 5, y: 2 }, { cx: 0, cy: 0 });
    expect(p).toEqual({ x: 3.5, y: 2 });
    expect(grid.isWalkablePoint(p)).toBe(true);
  });

  it('returns null when nothing is walkable', () => {
    expect(new NavGrid(WalkMask.fromRows(['####', '####', '####', '####'])).nearestWalkableCell({ x: 1, y: 1 })).toBeNull();
  });
});
