import { describe, expect, it } from 'vitest';
import { readGrayPng } from '../../test/pngGray';
import { depthSort, propDepthAt, WIDE_PROP } from '../exploration/depth';
import { spawnPointFor } from '../exploration/ExplorationScene';
import { pointInPolygon } from '../exploration/geometry';
import { NavGrid } from '../exploration/navGrid';
import { resolveDestination } from '../exploration/pathfinding';
import { SCENES, sceneKeyForPath } from '../exploration/sceneRegistry';
import type { SceneData } from '../exploration/sceneTypes';
import { WalkMask } from '../exploration/walkMask';
import { GameState } from './GameState';
import { MANOR, MANOR_GRAPH } from './manor';
import { linkLetter, mapLinkMarks, mapRooms, visitedRoomAt } from './mapModel';
import { planPlaceholder } from './placeholderRoom';

const ROOT = new URL('../../../assets/', import.meta.url).pathname;

/** The six finished rooms: node, scene data and real walk mask. */
const rooms = MANOR.nodes
  .filter((n) => n.scene)
  .map((n) => {
    const entry = SCENES.get(sceneKeyForPath(n.scene!)!)!;
    const png = readGrayPng(`${ROOT}${entry.dir}/${entry.data.layers.walkMask}`);
    const mask = new WalkMask(png.width, png.height, Uint8Array.from(png.data, (v) => (v >= 128 ? 1 : 0)));
    return { node: n, data: entry.data, mask };
  });

describe('exit → spawn matching', () => {
  it('a new game or teleport starts at player.start, or at the first exit when the room has none', () => {
    for (const { data } of rooms) expect(spawnPointFor(data, null)?.at).toEqual(data.player.start ?? data.exits[0]!.spawn);
  });

  it('arriving from a room spawns at the exit that leads back to it', () => {
    for (const { data } of rooms) {
      for (const e of data.exits) {
        const spawn = spawnPointFor(data, e.target);
        const back = data.exits.find((x) => x.target === e.target)!;
        expect(spawn?.at, `${data.id} from ${e.target}`).toEqual(back.spawn);
      }
    }
  });

  it('falls back to the first exit when no exit leads back (the one-way drop)', () => {
    const ballroom = rooms.find((r) => r.node.id === 'G5')!.data;
    expect(ballroom.exits.some((e) => e.target === 'U1')).toBe(false);
    expect(spawnPointFor(ballroom, 'U1')?.at).toEqual(ballroom.exits[0]!.spawn);
  });

  it('foyer stairs lead to the upper landing', () => {
    const foyer = rooms.find((r) => r.node.id === 'G1')!.data;
    expect(foyer.exits.filter((e) => e.target === 'U_landing').length).toBeGreaterThan(0);
  });
});

describe('real walk masks', () => {
  it('spawn points, start points and interact points are walkable and reachable', () => {
    for (const { data, mask } of rooms) {
      const grid = new NavGrid(mask);
      const start = spawnPointFor(data, null)!.at;
      expect(mask.isWalkable(start.x, start.y), `${data.id} start`).toBe(true);
      const pts = [...data.exits.map((e) => ['exit ' + e.id, e.spawn!] as const), ...data.hotspots.map((h) => ['hotspot ' + h.id, h.interactPoint] as const)];
      for (const [what, p] of pts) {
        expect(mask.isWalkable(p.x, p.y), `${data.id} ${what}`).toBe(true);
        const dest = resolveDestination(grid, start, p);
        expect(dest, `${data.id} ${what} reachable`).not.toBeNull();
      }
    }
  });

  it('furniture blocks the floor; clicking it resolves to a nearby open point', () => {
    const dining = rooms.find((r) => r.node.id === 'G11')!;
    const chair = { x: 324, y: 252 };
    expect(dining.mask.isWalkable(chair.x, chair.y)).toBe(false);
    const dest = resolveDestination(new NavGrid(dining.mask), spawnPointFor(dining.data, null)!.at, chair)!;
    expect(dining.mask.isWalkable(dest.point.x, dest.point.y)).toBe(true);
    expect(Math.hypot(dest.point.x - chair.x, dest.point.y - chair.y)).toBeLessThan(12);
  });
});

describe('prop depth rule', () => {
  const hero = (feetY: number) => ({ id: 'hero', baseY: feetY, layer: 1 as const });
  const prop = (id: string, baseY: number) => ({ id, baseY, layer: 0 as const });

  it('a prop covers the hero only when its baseY is below his feet', () => {
    const order = (feetY: number) => depthSort([prop('pew', 240), hero(feetY), prop('pillar', 200)]).map((d) => d.id);
    expect(order(230)).toEqual(['pillar', 'hero', 'pew']);
    expect(order(250)).toEqual(['pillar', 'pew', 'hero']);
    expect(order(190)).toEqual(['hero', 'pillar', 'pew']);
    // Ties: the hero is drawn over a prop on the same line.
    expect(depthSort([hero(240), prop('pew', 240)]).map((d) => d.id)).toEqual(['pew', 'hero']);
  });

  it('every scene prop has a baseY at or below its top; foreground props are flagged', () => {
    for (const { data } of rooms) {
      for (const p of data.props) {
        if (p.foreground) continue;
        expect(p.baseY, `${data.id} ${p.id}`).toBeGreaterThanOrEqual(p.y);
      }
    }
    const ballroom = rooms.find((r) => r.node.id === 'G5')!.data;
    expect(ballroom.props.filter((p) => p.foreground).length).toBeGreaterThan(0);
  });

  it('wide props use the footprint front edge in the hero column; narrow props keep baseY', () => {
    // A U-shaped footprint: blocked rows 100–200 at the sides, only 100–150 in the middle.
    const walk = (x: number, y: number) => !(y >= 100 && (y < 151 || ((x < 40 || x >= 160) && y < 201)));
    const wide = { y: 60, baseY: 200, width: WIDE_PROP + 104 };
    expect(propDepthAt(walk, wide, 100)).toBe(150);
    expect(propDepthAt(walk, wide, 20)).toBe(200);
    expect(propDepthAt(walk, { ...wide, width: 40 }, 100)).toBe(200);
  });
});

describe('placeholder rooms', () => {
  const g3 = MANOR_GRAPH.node('G3');
  const exits = MANOR_GRAPH.neighbours('G3').map((to) => ({ to, label: MANOR_GRAPH.node(to).name }));

  it('one labelled exit per connection, spread out, with walkable spawns', () => {
    const plan = planPlaceholder(g3, exits, g3.description);
    expect(plan.data.id).toBe('G3');
    expect(plan.data.exits.map((e) => e.target)).toEqual(exits.map((e) => e.to));
    expect(plan.data.exits.map((e) => e.label)).toEqual(exits.map((e) => e.label));
    for (const e of plan.data.exits) expect(plan.walkMask.isWalkable(e.spawn!.x, e.spawn!.y)).toBe(true);
    const centres = plan.data.exits.map((e) => e.polygon.reduce((a, p) => a + p.x, 0) / e.polygon.length);
    expect(new Set(centres.map(Math.round)).size).toBe(centres.length);
  });

  it('the description is the only hotspot, on a plinth the hero walks around', () => {
    const plan = planPlaceholder(g3, exits, 'A test description.');
    expect(plan.data.hotspots).toHaveLength(1);
    const h = plan.data.hotspots[0]!;
    expect(h.examine).toBe('A test description.');
    expect(plan.walkMask.isWalkable(h.interactPoint.x, h.interactPoint.y)).toBe(true);
    const c = { x: h.polygon.reduce((a, p) => a + p.x, 0) / h.polygon.length, y: h.polygon.reduce((a, p) => a + p.y, 0) / h.polygon.length };
    expect(pointInPolygon(c, h.polygon)).toBe(true);
    expect(planPlaceholder(g3, exits, null).data.hotspots).toHaveLength(0);
  });

  it('every node without art gets a placeholder with a walkable start and an exit per neighbour', () => {
    for (const n of MANOR.nodes.filter((x) => !x.scene)) {
      const ex = MANOR_GRAPH.neighbours(n.id).map((to) => ({ to, label: to }));
      const data: SceneData = planPlaceholder(n, ex, n.description).data;
      expect(data.exits, n.id).toHaveLength(ex.length);
      const plan = planPlaceholder(n, ex, n.description);
      expect(plan.walkMask.isWalkable(data.player.start!.x, data.player.start!.y), n.id).toBe(true);
    }
  });
});

describe('map model', () => {
  it('marks visited and current rooms; hover finds only visited rooms', () => {
    const s = new GameState({ node: 'G7', visited: ['G1', 'hall', 'G7'] });
    const ground = mapRooms(MANOR_GRAPH, s, 'ground');
    expect(ground.length).toBe(MANOR.nodes.filter((n) => n.floor === 'ground').length);
    const lib = ground.find((r) => r.id === 'G7')!;
    expect(lib).toMatchObject({ visited: true, current: true });
    expect(ground.find((r) => r.id === 'G5')).toMatchObject({ visited: false, current: false });
    expect(visitedRoomAt(ground, lib.center!)?.id).toBe('G7');
    const ballroom = ground.find((r) => r.id === 'G5')!;
    expect(visitedRoomAt(ground, ballroom.center!)).toBeNull();
    // Rooms inside the hall are found before the hall itself.
    const hall = ground.find((r) => r.id === 'hall')!;
    expect(ground.indexOf(hall)).toBeLessThan(ground.indexOf(lib));
  });

  it('link letters A–F, discovered by visiting (secret ones only by use)', () => {
    expect(['A', 'B1', 'B2', 'C', 'F', 'front_door'].map(linkLetter)).toEqual(['A', 'B', 'B', 'C', 'F', null]);
    const s = new GameState({ node: 'G7', visited: ['G7', 'G1'] });
    const letters = () => mapLinkMarks(MANOR_GRAPH, s, 'ground').map((m) => m.letter).sort();
    expect(letters()).toEqual(['A']);
    s.useLink('C');
    expect(letters()).toEqual(['A', 'C']);
    expect(mapLinkMarks(MANOR_GRAPH, s, 'upper').map((m) => m.letter)).toEqual(['A']);
  });
});
