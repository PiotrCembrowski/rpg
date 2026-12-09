import { describe, expect, it } from 'vitest';
import sceneJson from '../../../assets/scenes/undercroft/scene.json';
import { readGrayPng } from '../../test/pngGray';
import { pointInPolygon } from './geometry';
import { lightFactorPercent } from './lightTint';
import { NavGrid } from './navGrid';
import { findPath, resolveDestination } from './pathfinding';
import { parseSceneData } from './parseScene';
import type { Point } from './sceneTypes';
import { WalkMask } from './walkMask';

const DIR = new URL('../../../assets/scenes/undercroft/', import.meta.url).pathname;
const scene = parseSceneData(sceneJson);
const maskPng = readGrayPng(`${DIR}walkmask.png`);
const mask = new WalkMask(maskPng.width, maskPng.height, Uint8Array.from(maskPng.data, (v) => (v >= 128 ? 1 : 0)));
const grid = new NavGrid(mask);
const light = readGrayPng(`${DIR}lightmap.png`);
const lightAt = (x: number, y: number) => light.data[y * light.width + x]!;

function blockedPixelsOnRoute(from: Point, route: readonly Point[]): number {
  let bad = 0;
  let a = from;
  for (const b of route) {
    const n = Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) * 4) + 1;
    for (let k = 0; k <= n; k++) {
      if (!mask.isWalkable(a.x + ((b.x - a.x) * k) / n, a.y + ((b.y - a.y) * k) / n)) bad++;
    }
    a = b;
  }
  return bad;
}

describe('The Undercroft (real assets)', () => {
  it('decodes the masks at the scene size', () => {
    expect([maskPng.width, maskPng.height]).toEqual([640, 360]);
    expect([light.width, light.height]).toEqual([640, 360]);
    // Totals cross-checked against an independent decoder.
    expect(maskPng.data.reduce((s, v) => s + v, 0)).toBe(24310170);
    expect(light.data.reduce((s, v) => s + v, 0)).toBe(16706874);
  });

  it('has the hero start, the mockup move target and every interact point on walkable cells', () => {
    expect(grid.isWalkablePoint(scene.player.start)).toBe(true);
    expect(grid.isWalkablePoint({ x: 520, y: 300 })).toBe(true);
    for (const h of scene.hotspots) expect(grid.isWalkablePoint(h.interactPoint), h.id).toBe(true);
  });

  it('blocks the statue base, the altar, the rocks and the chasm', () => {
    for (const [name, p] of [
      ['statue base', { x: 238, y: 290 }],
      ['altar', { x: 470, y: 180 }],
      ['rock', { x: 60, y: 120 }],
      ['chasm', { x: 600, y: 330 }],
    ] as const) {
      expect(mask.isWalkable(p.x, p.y), name).toBe(false);
      expect(grid.isWalkablePoint(p), name).toBe(false);
    }
  });

  it('routes from the start to every hotspot without touching a blocked pixel', () => {
    for (const h of scene.hotspots) {
      const route = findPath(grid, scene.player.start, h.interactPoint);
      expect(route, h.id).not.toBeNull();
      expect(blockedPixelsOnRoute(scene.player.start, route!), h.id).toBe(0);
    }
  });

  it('stops at the nearest walkable point when the statue, altar or chasm is clicked', () => {
    for (const target of [{ x: 238, y: 290 }, { x: 470, y: 180 }, { x: 600, y: 330 }, { x: 60, y: 120 }]) {
      const d = resolveDestination(grid, scene.player.start, target)!;
      expect(d.exact).toBe(false);
      expect(grid.isWalkablePoint(d.point)).toBe(true);
      expect(Math.hypot(d.point.x - target.x, d.point.y - target.y)).toBeLessThan(80);
      const route = findPath(grid, scene.player.start, d.point)!;
      expect(blockedPixelsOnRoute(scene.player.start, route)).toBe(0);
    }
  });

  it('makes the hero darker in shadow and brighter in the moonbeam', () => {
    const shadow = lightFactorPercent(lightAt(80, 300));
    const start = lightFactorPercent(lightAt(430, 292));
    const moon = lightFactorPercent(lightAt(265, 240));
    expect(shadow).toBeLessThan(start);
    expect(moon).toBeGreaterThan(start);
    expect(start).toBe(88); // the factor the mockup was rendered with
  });

  it('puts each hotspot interact point outside its own polygon (he walks up to it)', () => {
    for (const h of scene.hotspots) expect(pointInPolygon(h.interactPoint, h.polygon), h.id).toBe(false);
  });
});
