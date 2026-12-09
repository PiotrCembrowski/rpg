import { describe, expect, it } from 'vitest';
import sceneJson from '../../../assets/scenes/undercroft/scene.json';
import { Camera } from './camera';
import { depthSort } from './depth';
import { EXAMINE_MARGIN, placeExamineBox } from './examineBox';
import { pointInPolygon, polygonBounds, polygonOutlinePixels } from './geometry';
import { MOVE_MARKER, rasterRing, selectionRing } from './glyphs';
import { lightFactorPercent, tintRgba } from './lightTint';
import { followPath, moveWithCollision, snapTo8 } from './movement';
import { parseSceneData } from './parseScene';
import { WalkMask } from './walkMask';

const scene = parseSceneData(sceneJson);

describe('depth sort by baseY', () => {
  const statue = { id: 'statue', baseY: 292, layer: 0 as const };
  const altar = { id: 'altar', baseY: 188, layer: 0 as const };
  const hero = (y: number) => ({ id: 'hero', baseY: y, layer: 1 as const });

  it('draws the hero before (behind) the statue when he stands north of it', () => {
    expect(depthSort([statue, altar, hero(250)]).map((d) => d.id)).toEqual(['altar', 'hero', 'statue']);
  });

  it('draws the hero after (in front of) the statue when he stands south of it', () => {
    expect(depthSort([statue, altar, hero(306)]).map((d) => d.id)).toEqual(['altar', 'statue', 'hero']);
  });

  it('puts props before actors on the same line, otherwise keeps input order', () => {
    expect(depthSort([hero(292), statue]).map((d) => d.id)).toEqual(['statue', 'hero']);
    const a = { id: 'a', baseY: 5, layer: 0 as const };
    const b = { id: 'b', baseY: 5, layer: 0 as const };
    expect(depthSort([b, a]).map((d) => d.id)).toEqual(['b', 'a']);
  });
});

describe('point-in-polygon hotspots', () => {
  const statue = scene.hotspots.find((h) => h.id === 'statue')!.polygon;
  const chasm = scene.hotspots.find((h) => h.id === 'chasm')!.polygon;

  it('hits inside and misses outside', () => {
    expect(pointInPolygon({ x: 230, y: 200 }, statue)).toBe(true);
    expect(pointInPolygon({ x: 190, y: 200 }, statue)).toBe(false);
    expect(pointInPolygon({ x: 600, y: 330 }, chasm)).toBe(true);
    expect(pointInPolygon({ x: 500, y: 300 }, chasm)).toBe(false); // in the concave notch
  });

  it('works for a concave shape', () => {
    const u = [{ x: 0, y: 0 }, { x: 3, y: 0 }, { x: 3, y: 3 }, { x: 2, y: 3 }, { x: 2, y: 1 }, { x: 1, y: 1 }, { x: 1, y: 3 }, { x: 0, y: 3 }];
    expect(pointInPolygon({ x: 0.5, y: 2 }, u)).toBe(true);
    expect(pointInPolygon({ x: 1.5, y: 2 }, u)).toBe(false);
  });

  it('outlines a polygon in whole pixels, closed', () => {
    const px = polygonOutlinePixels([{ x: 0, y: 0 }, { x: 4, y: 0 }, { x: 4, y: 2 }]);
    expect(px.every((p) => Number.isInteger(p.x) && Number.isInteger(p.y))).toBe(true);
    expect(px).toContainEqual({ x: 2, y: 0 });
    expect(px).toContainEqual({ x: 4, y: 1 });
    expect(new Set(px.map((p) => `${p.x},${p.y}`)).size).toBe(px.length);
  });
});

describe('examine box placement', () => {
  const screen = { w: 640, h: 360 };
  const box = { w: 200, h: 32 };
  const inside = (p: { x: number; y: number }) =>
    p.x >= EXAMINE_MARGIN && p.y >= EXAMINE_MARGIN && p.x + box.w <= screen.w - EXAMINE_MARGIN && p.y + box.h <= screen.h - EXAMINE_MARGIN;

  it('sits centred above the hotspot when there is room', () => {
    const p = placeExamineBox({ x: 300, y: 200, w: 40, h: 40 }, box, screen);
    expect(p).toEqual({ x: 220, y: 164 });
  });

  it.each([
    ['left', { x: 0, y: 200, w: 20, h: 20 }],
    ['right', { x: 630, y: 200, w: 10, h: 20 }],
    ['top', { x: 300, y: 2, w: 40, h: 30 }],
    ['bottom', { x: 300, y: 350, w: 40, h: 10 }],
    ['top-left corner', { x: -10, y: -10, w: 5, h: 5 }],
    ['bottom-right corner', { x: 660, y: 400, w: 5, h: 5 }],
  ])('stays fully on screen at the %s edge', (_edge, anchor) => {
    expect(inside(placeExamineBox(anchor, box, screen))).toBe(true);
  });

  it('keeps every Undercroft hotspot box on screen', () => {
    for (const h of scene.hotspots) expect(inside(placeExamineBox(polygonBounds(h.polygon), box, screen)), h.id).toBe(true);
  });

  it('pins an oversized box to the top-left margin', () => {
    expect(placeExamineBox({ x: 300, y: 200, w: 1, h: 1 }, { w: 700, h: 400 }, screen)).toEqual({ x: 4, y: 4 });
  });
});

describe('camera', () => {
  it('stays put when the scene is the size of the screen', () => {
    const c = new Camera(640, 360, 640, 360);
    c.follow({ x: 600, y: 20 });
    expect([c.x, c.y]).toEqual([0, 0]);
  });

  it('follows the hero and clamps to the edges of a larger scene', () => {
    const c = new Camera(640, 360, 1600, 900);
    c.follow({ x: 800, y: 450 });
    expect([c.x, c.y]).toEqual([480, 270]);
    c.follow({ x: 10, y: 10 });
    expect([c.x, c.y]).toEqual([0, 0]);
    c.follow({ x: 1590, y: 890 });
    expect([c.x, c.y]).toEqual([960, 540]);
    expect(c.screenToWorld({ x: 1, y: 2 })).toEqual({ x: 961, y: 542 });
  });

  it('uses whole-pixel offsets', () => {
    const c = new Camera(640, 360, 1600, 900);
    c.follow({ x: 800.4, y: 450.6 });
    expect(Number.isInteger(c.x) && Number.isInteger(c.y)).toBe(true);
  });
});

describe('light tint', () => {
  it('maps 0–255 to 0.55–1.1', () => {
    expect(lightFactorPercent(0)).toBe(55);
    expect(lightFactorPercent(255)).toBe(110);
    expect(lightFactorPercent(-20)).toBe(55);
    expect(lightFactorPercent(999)).toBe(110);
  });

  it('multiplies colour, floors, caps at 255 and keeps alpha', () => {
    const px = new Uint8ClampedArray([100, 200, 250, 128]);
    tintRgba(px, 88);
    expect([...px]).toEqual([88, 176, 220, 128]);
    const bright = new Uint8ClampedArray([240, 10, 0, 255]);
    tintRgba(bright, 110);
    expect([...bright]).toEqual([255, 11, 0, 255]);
  });
});

describe('direct movement', () => {
  it('snaps input to 8 directions', () => {
    expect(snapTo8({ x: 1, y: 0 })).toEqual({ x: 1, y: 0 });
    const d = snapTo8({ x: 1, y: -1 })!;
    expect(d.x).toBeCloseTo(Math.SQRT1_2);
    expect(d.y).toBeCloseTo(-Math.SQRT1_2);
    expect(snapTo8({ x: 0.9, y: 0.2 })).toEqual({ x: 1, y: 0 });
    expect(snapTo8({ x: 0.1, y: 0.1 })).toBeNull();
  });

  const wall = WalkMask.fromRows([
    '..........',
    '..........',
    '..........',
    '##########',
  ]);

  it('slides along a wall instead of stopping', () => {
    const p = moveWithCollision(wall, { x: 2.5, y: 2.5 }, 0.5, 0.5); // down-right into the wall
    expect(p.y).toBe(2.5);
    expect(p.x).toBeCloseTo(3);
  });

  it('does not enter blocked pixels', () => {
    expect(moveWithCollision(wall, { x: 2.5, y: 2.5 }, 0, 0.6)).toEqual({ x: 2.5, y: 2.5 });
  });

  it('slides up a 45° pixel staircase when pushing straight into it', () => {
    const slope = WalkMask.fromRows(['..........', '.........#', '........##', '.......###', '......####', '.....#####', '....######']);
    let p = { x: 4.5, y: 5.5 };
    for (let i = 0; i < 40; i++) {
      p = moveWithCollision(slope, p, 0.25, 0); // hold "right"
      expect(slope.isWalkable(p.x, p.y)).toBe(true);
    }
    expect(p.y).toBeLessThan(2); // travelled up along the edge
    expect(p.x).toBeGreaterThan(6.5);
  });

  it('does not slide sideways when pushing straight into a flat wall', () => {
    let p = { x: 5.5, y: 2.5 };
    for (let i = 0; i < 20; i++) p = moveWithCollision(wall, p, 0, 0.25);
    expect(p.x).toBe(5.5);
    expect(wall.isWalkable(p.x, p.y)).toBe(true);
  });

  it('follows waypoints at the given distance', () => {
    const r = followPath({ x: 0, y: 0 }, [{ x: 3, y: 0 }, { x: 3, y: 4 }], 5);
    expect(r.pos).toEqual({ x: 3, y: 2 });
    expect(r.path).toEqual([{ x: 3, y: 4 }]);
    expect(r.heading).toEqual({ x: 0, y: 1 });
  });
});

describe('UI glyphs', () => {
  it('uses the authored 36×13 selection ring, centred on the feet', () => {
    const r = selectionRing(36, 13);
    expect(r.rows).toHaveLength(14);
    expect(r.rows.every((row) => row.length === 37)).toBe(true);
    expect(r.rows[r.origin.y]![r.origin.x]).toBe('.');
    expect(r.origin.x).toBe(18);
  });

  it('rasterises other ring sizes', () => {
    const r = rasterRing(20, 8);
    expect(r.rows.join('')).toContain('O');
    expect(r.rows.join('')).toContain('i');
  });

  it('has a symmetric move marker centred on the destination', () => {
    const rows = MOVE_MARKER.rows;
    for (const row of rows) expect(row).toBe([...row].reverse().join(''));
    expect(rows).toEqual([...rows].reverse());
    expect([MOVE_MARKER.origin.x * 2 + 1, MOVE_MARKER.origin.y * 2 + 1]).toEqual([rows[0]!.length, rows.length]);
  });
});
