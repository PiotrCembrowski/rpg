import { pointInPolygon } from '../exploration/geometry';
import type { Point, SceneEncounterZone } from '../exploration/sceneTypes';
import type { EnemyId } from './combatants';
import type { ArenaId } from './arena';

/** Which dead walk where: groups to pick from (by weight), and how often they strike. */
export interface EncounterTable {
  readonly id: string;
  /** Chance of a fight per step walked in this zone. */
  readonly rate: number;
  /** Where the fight is drawn (see battle/arena.ts). */
  readonly arena: ArenaId;
  readonly groups: ReadonlyArray<{ readonly enemies: readonly EnemyId[]; readonly weight: number }>;
}

/** Distance (logical px) that counts as one step. */
export const STEP_PX = 16;
/** No fight for this far after arriving somewhere or after a fight. */
export const GRACE_PX = 160;

/**
 * Ashford's tables. Water: the drowned (the Black Mere, the mill pond, the
 * creek). Woods and the edges of town: skeletons and wraiths. The graveyard
 * is the worst of it, and ghouls dig there. Lamplit streets (zones with no table) are safe.
 */
export const ENCOUNTER_TABLES: Readonly<Record<string, EncounterTable>> = {
  water: {
    id: 'water',
    rate: 0.06,
    arena: 'lakeshore',
    groups: [
      { enemies: ['drowned'], weight: 3 },
      { enemies: ['drowned', 'drowned'], weight: 4 },
      { enemies: ['drowned', 'drowned', 'drowned'], weight: 2 },
    ],
  },
  forest: {
    id: 'forest',
    rate: 0.06,
    arena: 'forest',
    groups: [
      { enemies: ['skeleton', 'skeleton'], weight: 3 },
      { enemies: ['wraith'], weight: 2 },
      { enemies: ['skeleton', 'wraith'], weight: 3 },
      { enemies: ['wraith', 'wraith'], weight: 1 },
      { enemies: ['skeleton', 'wraith', 'skeleton'], weight: 1 },
    ],
  },
  graveyard: {
    id: 'graveyard',
    rate: 0.07,
    arena: 'graveyard',
    groups: [
      { enemies: ['skeleton', 'skeleton', 'skeleton'], weight: 2 },
      { enemies: ['skeleton', 'wraith', 'skeleton'], weight: 3 },
      { enemies: ['wraith', 'wraith'], weight: 2 },
      { enemies: ['skeleton'], weight: 1 },
      { enemies: ['ghoul', 'skeleton'], weight: 2 },
      { enemies: ['ghoul', 'skeleton', 'wraith'], weight: 1 },
    ],
  },
  outskirts: {
    id: 'outskirts',
    rate: 0.035,
    arena: 'outskirts',
    groups: [
      { enemies: ['skeleton'], weight: 3 },
      { enemies: ['wraith'], weight: 2 },
      { enemies: ['skeleton', 'wraith'], weight: 2 },
    ],
  },
};

/** The zone a point is in: the first listed whose polygon holds it. */
export function zoneAt(zones: readonly SceneEncounterZone[], p: Point): SceneEncounterZone | null {
  return zones.find((z) => pointInPolygon(p, z.polygon)) ?? null;
}

export function pickGroup(table: EncounterTable, rng: () => number): readonly EnemyId[] {
  const total = table.groups.reduce((s, g) => s + g.weight, 0);
  let r = rng() * total;
  for (const g of table.groups) {
    r -= g.weight;
    if (r < 0) return g.enemies;
  }
  return table.groups[table.groups.length - 1]!.enemies;
}

/**
 * Random encounters, Pokémon style: nothing is shown on the map; every step
 * walked in a zone with a table rolls that table's rate.
 */
export class EncounterTracker {
  private carried = 0;
  private grace: number;

  constructor(
    private readonly zones: readonly SceneEncounterZone[],
    private readonly rng: () => number = Math.random,
    private readonly tables: Readonly<Record<string, EncounterTable>> = ENCOUNTER_TABLES,
  ) {
    this.grace = GRACE_PX;
  }

  /** No fights for the next `px` walked. */
  calm(px = GRACE_PX): void {
    this.grace = px;
    this.carried = 0;
  }

  /** The hero walked `dist` px and now stands at `at`: the table to fight from, or null. */
  walk(at: Point, dist: number): EncounterTable | null {
    if (dist <= 0) return null;
    if (this.grace > 0) {
      const used = Math.min(this.grace, dist);
      this.grace -= used;
      dist -= used;
      if (dist <= 0) return null;
    }
    this.carried += dist;
    const zone = zoneAt(this.zones, at);
    const table = zone?.table ? this.tables[zone.table] : undefined;
    while (this.carried >= STEP_PX) {
      this.carried -= STEP_PX;
      if (table && this.rng() < table.rate) {
        this.calm();
        return table;
      }
    }
    return null;
  }
}
