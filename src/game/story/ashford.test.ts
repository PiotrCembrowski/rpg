import { existsSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { ENCOUNTER_TABLES, zoneAt } from '../battle/encounters';
import { BAKED_DIR, BAKED_SCENES, PLAYER_SPRITE } from '../baked/bakedRegistry';
import { inRect, WalkGrid } from '../baked/world';
import { bakedArrival, isLocation, migrateWorld, openingLine } from '../manor/ManorSession';
import { MANOR_GRAPH } from '../manor/manor';
import { conditionForText } from '../manor/locks';
import { SCENES } from '../exploration/sceneRegistry';
import { readGrayPng } from '../../test/pngGray';
import { ASHFORD_PLACES, DEFEAT_LOCATION, DEFEAT_SPAWN, LEGACY_ASHFORD, townLine } from './ashford';
import { STORY_LOCATIONS } from './story';

const ASSETS = new URL('../../../assets/', import.meta.url).pathname;
const INTERIORS = ['council', 'tavern', 'chapel', 'herbalist', 'library', 'cottage', 'storeroom'];

function scene(id: string) {
  const d = BAKED_SCENES.get(id);
  expect(d, id).toBeDefined();
  return d!;
}

function gridOf(id: string): WalkGrid {
  const d = scene(id);
  const walk = readGrayPng(`${ASSETS}${BAKED_DIR}/${id}/${d.walk.image}`);
  const floor = readGrayPng(`${ASSETS}${BAKED_DIR}/${id}/${d.floorImage}`);
  expect([floor.width, floor.height]).toEqual([walk.width, walk.height]);
  expect([walk.width * d.walk.cell, walk.height * d.walk.cell]).toEqual([d.world.w, d.world.h]);
  return WalkGrid.fromBytes(walk.width, walk.height, d.walk.cell, walk.data, floor.data);
}

const town = () => scene('ashford');

describe('Ashford (baked scenes)', () => {
  it('has the town and seven buildings, each with story data', () => {
    expect([...BAKED_SCENES.keys()].sort()).toEqual(['ashford', ...INTERIORS].sort());
    expect(town().kind).toBe('exterior');
    for (const id of INTERIORS) expect(scene(id).kind, id).toBe('interior');
    for (const id of BAKED_SCENES.keys()) {
      expect(ASHFORD_PLACES.has(id), id).toBe(true);
      expect(isLocation(id), id).toBe(true);
    }
  });

  it('the old 2D town is no longer loaded', () => {
    for (const key of SCENES.keys()) expect(key.startsWith('ashford_'), key).toBe(false);
    for (const id of Object.keys(LEGACY_ASHFORD)) expect(STORY_LOCATIONS.has(id), id).toBe(false);
  });

  it('every way out leads somewhere that exists, or is shut with a known text', () => {
    for (const d of BAKED_SCENES.values()) {
      for (const e of d.exits) {
        if (e.locked) {
          expect(conditionForText(e.locked), e.locked).not.toBeNull();
          continue;
        }
        expect(isLocation(e.to), `${d.id} ${e.id} → ${e.to}`).toBe(true);
        const target = BAKED_SCENES.get(e.to);
        if (target) expect(target.spawn.has(e.spawn!), `${d.id} ${e.id} spawn ${e.spawn}`).toBe(true);
      }
    }
  });

  it('the door mapping of the handoff: every building is entered from the town and leads back out', () => {
    const doors = Object.fromEntries(town().exits.filter((e) => BAKED_SCENES.has(e.to)).map((e) => [e.id, e.to]));
    expect(doors).toEqual({
      hall_door: 'council',
      tavern_door: 'tavern',
      chapel_door: 'chapel',
      herbalist_door: 'herbalist',
      library_door: 'library',
      cottage_door: 'cottage',
      storeroom_door: 'storeroom',
    });
    for (const [doorId, room] of Object.entries(doors)) {
      const back = scene(room).exits.filter((e) => e.to === 'ashford');
      expect(back.length, room).toBe(1);
      // Leaving puts the player back outside the same door.
      expect(back[0]!.spawn).toBe(doorId);
      // Town doors need the action key; arriving back outside doesn't send the player straight in again.
      expect(town().exits.find((e) => e.id === doorId)!.edge).toBe(false);
    }
  });

  it('the town keeps the old roads: east to Morlaine House, west and north shut', () => {
    const exit = (id: string) => town().exits.find((e) => e.id === id)!;
    expect(exit('road_east')).toMatchObject({ to: 'E1', edge: true, locked: null });
    expect(MANOR_GRAPH.has('E1')).toBe(true);
    expect(exit('road_west').locked).not.toBeNull();
    expect(exit('road_north').locked).not.toBeNull();
    expect(bakedArrival(town(), 'E1')).toEqual(town().spawn.get('road_east'));
    expect(bakedArrival(town(), 'chapel_square')).toEqual(town().spawn.get('chapel_door'));
    expect(bakedArrival(scene('tavern'), 'ashford')).toEqual(scene('tavern').spawn.get('door'));
    expect(bakedArrival(town(), null)).toBeNull();
    expect(ASHFORD_PLACES.get('ashford')).toMatchObject({ departExit: 'road_east', departedFlag: 'party_left_ashford' });
  });

  it('every spawn is on open floor with room for the body, outside any edge exit', () => {
    for (const d of BAKED_SCENES.values()) {
      const grid = gridOf(d.id);
      for (const [key, p] of d.spawn) {
        expect(grid.circleFree(p.x, p.y, 6), `${d.id} spawn ${key}`).toBe(true);
        for (const e of d.exits) if (e.edge) expect(inRect(e.rect, p), `${d.id} ${key} in ${e.id}`).toBe(false);
      }
    }
  });

  it('each exit can be reached: its rect holds walkable floor', () => {
    for (const d of BAKED_SCENES.values()) {
      const grid = gridOf(d.id);
      for (const e of d.exits) {
        const [x0, y0, x1, y1] = e.rect;
        let open = false;
        for (let y = y0; y <= y1 && !open; y += 2) for (let x = x0; x <= x1 && !open; x += 2) open = grid.circleFree(x, y, 6);
        expect(open, `${d.id} ${e.id}`).toBe(true);
      }
    }
  });

  it('everyone has a sprite and words; the inn and the chapel let the company rest', () => {
    for (const d of BAKED_SCENES.values()) {
      const place = ASHFORD_PLACES.get(d.id)!;
      for (const n of d.npcs) {
        expect(existsSync(`${ASSETS}${BAKED_DIR}/${n.sprite}`), n.sprite).toBe(true);
        expect(place.people[n.preset], `${d.id} ${n.preset}`).toBeDefined();
        expect(townLine(d.id, n.preset).text.length).toBeGreaterThan(0);
      }
      if (place.rest) expect(d.npcs.some((n) => n.preset === place.rest!.preset), d.id).toBe(true);
    }
    expect(existsSync(`${ASSETS}${BAKED_DIR}/${PLAYER_SPRITE}`)).toBe(true);
    expect(ASHFORD_PLACES.get('tavern')!.rest).toEqual({ preset: 'barkeep', label: 'Rest' });
    expect(ASHFORD_PLACES.get('chapel')!.rest).toEqual({ preset: 'priest', label: 'Pray' });
    expect(scene(DEFEAT_LOCATION).spawn.has(DEFEAT_SPAWN)).toBe(true);
  });

  it('only the town has fights; streets, the square and every doorstep are safe', () => {
    for (const id of INTERIORS) expect(scene(id).encounters, id).toEqual([]);
    const zones = town().encounters;
    for (const z of zones) expect(ENCOUNTER_TABLES[z.table!], z.id).toBeDefined();
    for (const [key, p] of town().spawn) if (key !== 'road_east') expect(zoneAt(zones, p)?.table ?? null, key).toBeNull();
    const tableOf = (id: string) => zones.find((z) => z.id === id)?.table;
    expect(tableOf('graveyard')).toBe('graveyard');
    expect(tableOf('riverbank')).toBe('water');
    expect(tableOf('west_road')).toBe('forest');
    expect(tableOf('east_road')).toBe('outskirts');
  });

  it('saves from the old town resume in the new scenes', () => {
    for (const to of Object.values(LEGACY_ASHFORD)) expect(BAKED_SCENES.has(to), to).toBe(true);
    const old = { node: 'ashford_inn', timeOfDay: 'night' as const, flags: [], inventory: [], visited: ['ashford_town', 'ashford_inn', 'E1'], usedLinks: [], pos: [1, 2, 3] as const };
    const m = migrateWorld(old);
    expect(m.node).toBe('tavern');
    expect(m.pos).toBeUndefined();
    expect(m.visited).toEqual(['E1', 'ashford', 'tavern']);
    const fresh = { ...old, node: 'ashford', pos: [1879, 2473, 6] as const };
    expect(migrateWorld(fresh)).toBe(fresh);
  });

  it('announces what the company is up against', () => {
    expect(openingLine(['wraith'])).toBe('A Wraith drifts out of the dark!');
    expect(openingLine(['skeleton', 'wraith', 'skeleton'])).toBe('The dead close in: two Skeletons and a Wraith!');
    expect(openingLine(['drowned', 'drowned', 'drowned'])).toBe('The dead close in: three Drowned!');
  });
});
