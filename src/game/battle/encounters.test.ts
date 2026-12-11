import { describe, expect, it } from 'vitest';
import type { SceneEncounterZone } from '../exploration/sceneTypes';
import { ENCOUNTER_TABLES, EncounterTracker, GRACE_PX, pickGroup, STEP_PX, zoneAt, type EncounterTable } from './encounters';

const square = (x0: number, y0: number, x1: number, y1: number) => [
  { x: x0, y: y0 },
  { x: x1, y: y0 },
  { x: x1, y: y1 },
  { x: x0, y: y1 },
];

const ZONES: SceneEncounterZone[] = [
  { id: 'street', table: null, polygon: square(0, 0, 100, 100) },
  { id: 'woods', table: 'always', polygon: square(0, 0, 400, 400) },
];
const ALWAYS: Record<string, EncounterTable> = {
  always: { id: 'always', rate: 1, arena: 'forest', groups: [{ enemies: ['skeleton'], weight: 1 }] },
};

describe('encounter zones', () => {
  it('the first zone holding the point counts (safe streets are listed before the woods)', () => {
    expect(zoneAt(ZONES, { x: 50, y: 50 })?.id).toBe('street');
    expect(zoneAt(ZONES, { x: 200, y: 50 })?.id).toBe('woods');
    expect(zoneAt(ZONES, { x: 500, y: 50 })).toBeNull();
  });

  it('nothing happens on safe ground, however far you walk', () => {
    const t = new EncounterTracker(ZONES, () => 0, ALWAYS);
    for (let i = 0; i < 100; i++) expect(t.walk({ x: 50, y: 50 }, STEP_PX)).toBeNull();
  });

  it('after arriving (or a fight) the first stretch is always quiet', () => {
    const t = new EncounterTracker(ZONES, () => 0, ALWAYS);
    expect(t.walk({ x: 200, y: 200 }, GRACE_PX - 1)).toBeNull();
    expect(t.walk({ x: 200, y: 200 }, STEP_PX + 1)).toBe(ALWAYS.always);
    // The fight calms the ground again.
    expect(t.walk({ x: 200, y: 200 }, GRACE_PX - 1)).toBeNull();
    t.calm(0);
    expect(t.walk({ x: 200, y: 200 }, STEP_PX - 1)).toBeNull();
    expect(t.walk({ x: 200, y: 200 }, 1)).toBe(ALWAYS.always);
  });

  it('each step rolls the zone rate', () => {
    let roll = 0.99;
    const t = new EncounterTracker(ZONES, () => roll, ALWAYS);
    t.calm(0);
    const table = { ...ALWAYS.always!, rate: 0.5 };
    const half = new EncounterTracker(ZONES, () => roll, { always: table });
    half.calm(0);
    expect(half.walk({ x: 200, y: 200 }, STEP_PX * 10)).toBeNull();
    roll = 0.2;
    expect(half.walk({ x: 200, y: 200 }, STEP_PX)).toBe(table);
    expect(t).toBeDefined();
  });

  it('groups are picked by weight', () => {
    const table = ENCOUNTER_TABLES.water!;
    expect(pickGroup(table, () => 0)).toEqual(['drowned']);
    expect(pickGroup(table, () => 0.5)).toEqual(['drowned', 'drowned']);
    expect(pickGroup(table, () => 0.999)).toEqual(['drowned', 'drowned', 'drowned']);
  });

  it('the water holds only the drowned; woods and outskirts skeletons and wraiths; ghouls dig in the graveyard', () => {
    const kinds = (id: string) => new Set(ENCOUNTER_TABLES[id]!.groups.flatMap((g) => g.enemies));
    expect([...kinds('water')]).toEqual(['drowned']);
    for (const id of ['forest', 'outskirts']) expect([...kinds(id)].sort()).toEqual(['skeleton', 'wraith']);
    expect([...kinds('graveyard')].sort()).toEqual(['ghoul', 'skeleton', 'wraith']);
  });
});
