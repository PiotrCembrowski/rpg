import { describe, expect, it } from 'vitest';
import { ENCOUNTER_TABLES, zoneAt } from '../battle/encounters';
import { SCENES, sceneKeyForPath } from '../exploration/sceneRegistry';
import type { SceneData } from '../exploration/sceneTypes';
import { WalkMask } from '../exploration/walkMask';
import { openingLine } from '../manor/ManorSession';
import { MANOR_GRAPH } from '../manor/manor';
import { conditionForText } from '../manor/locks';
import { readGrayPng } from '../../test/pngGray';
import { ASHFORD_LOCATIONS, DEFEAT_HOTSPOT, DEFEAT_LOCATION } from './ashford';
import { STORY_LOCATIONS } from './story';

const ASSETS = new URL('../../../assets/', import.meta.url).pathname;

function sceneOf(id: string): SceneData {
  const loc = STORY_LOCATIONS.get(id)!;
  const key = sceneKeyForPath(loc.scene);
  expect(key, loc.scene).not.toBeNull();
  return SCENES.get(key!)!.data;
}

function maskOf(id: string): WalkMask {
  const loc = STORY_LOCATIONS.get(id)!;
  const png = readGrayPng(`${ASSETS}${loc.scene.replace('scene.json', 'walkmask.png')}`);
  return new WalkMask(png.width, png.height, Uint8Array.from(png.data, (v) => (v >= 128 ? 1 : 0)));
}

const town = () => sceneOf('ashford_town');
const BUILDINGS = new Set(ASHFORD_LOCATIONS.map((l) => l.id).filter((id) => id !== 'ashford_town'));

describe('Ashford: town and buildings', () => {
  it('has the town and seven buildings, each with its own scene', () => {
    expect(ASHFORD_LOCATIONS.map((l) => l.id)).toEqual([
      'ashford_town',
      'ashford_town_hall',
      'ashford_cobb_house',
      'ashford_hollin_house',
      'ashford_merchant',
      'ashford_inn',
      'ashford_hut',
      'ashford_chapel',
    ]);
    for (const l of ASHFORD_LOCATIONS) {
      expect(STORY_LOCATIONS.get(l.id)).toBe(l);
      expect(sceneOf(l.id).id).toBe(l.id);
    }
  });

  it('every way out leads somewhere that exists, or is shut with a known text', () => {
    for (const l of ASHFORD_LOCATIONS) {
      for (const e of sceneOf(l.id).exits) {
        if (e.locked) expect(conditionForText(e.locked), e.locked).not.toBeNull();
        else expect(STORY_LOCATIONS.has(e.target) || MANOR_GRAPH.has(e.target), `${l.id} → ${e.target}`).toBe(true);
      }
    }
  });

  it('every building on the map can be entered, and leads back out to the town', () => {
    const doors = town().exits.filter((e) => BUILDINGS.has(e.target));
    expect(doors.map((d) => d.target).sort()).toEqual(
      ASHFORD_LOCATIONS.filter((l) => l.id !== 'ashford_town')
        .map((l) => l.id)
        .sort(),
    );
    for (const d of doors) expect(sceneOf(d.target).exits.some((e) => e.target === 'ashford_town'), d.target).toBe(true);
    // The chapel square and the town meet both ways too.
    expect(town().exits.some((e) => e.target === 'chapel_square')).toBe(true);
    expect(sceneOf('ashford_chapel').exits.some((e) => e.target === 'chapel_square')).toBe(true);
  });

  it('everyone arrives on open floor and can reach everything they can examine', () => {
    for (const l of ASHFORD_LOCATIONS) {
      const data = sceneOf(l.id);
      const mask = maskOf(l.id);
      expect([mask.width, mask.height]).toEqual([data.logicalSize.w, data.logicalSize.h]);
      for (const e of data.exits) expect(mask.isWalkable(e.spawn!.x, e.spawn!.y), `${l.id} ${e.id} spawn`).toBe(true);
      for (const h of data.hotspots) expect(mask.isWalkable(h.interactPoint.x, h.interactPoint.y), `${l.id} ${h.id}`).toBe(true);
    }
  });

  it('the townsfolk stand in their scenes, and the inn and the chapel let the company rest', () => {
    for (const l of ASHFORD_LOCATIONS) {
      const props = new Set(sceneOf(l.id).props.map((p) => p.id));
      for (const id of Object.keys(l.people ?? {})) expect(props.has(id), `${l.id} ${id}`).toBe(true);
      for (const id of Object.keys(l.rest ?? {})) expect(sceneOf(l.id).hotspots.some((h) => h.id === id), `${l.id} ${id}`).toBe(true);
    }
    expect(STORY_LOCATIONS.get('ashford_inn')!.rest).toEqual({ stairs: 'Rest' });
    expect(sceneOf(DEFEAT_LOCATION).hotspots.some((h) => h.id === DEFEAT_HOTSPOT)).toBe(true);
  });

  it('only the town has fights; the lamplit streets and doorsteps are safe', () => {
    for (const l of ASHFORD_LOCATIONS) if (l.id !== 'ashford_town') expect(sceneOf(l.id).encounters).toEqual([]);
    const zones = town().encounters;
    for (const z of zones) if (z.table) expect(ENCOUNTER_TABLES[z.table], z.id).toBeDefined();
    for (const e of town().exits.filter((x) => BUILDINGS.has(x.target))) {
      expect(zoneAt(zones, e.spawn!)?.table ?? null, e.id).toBeNull();
    }
  });

  it('water zones meet the drowned, the woods the skeletons and wraiths', () => {
    const zones = town().encounters;
    const tableOf = (id: string) => zones.find((z) => z.id === id)?.table;
    expect(tableOf('lake_0')).toBe('water');
    expect(tableOf('creek')).toBe('water');
    expect(tableOf('north_wood')).toBe('forest');
    expect(tableOf('south_wood')).toBe('forest');
    expect(tableOf('graveyard')).toBe('graveyard');
    expect(tableOf('outskirts')).toBe('outskirts');
    expect(tableOf('town')).toBeNull();
  });

  it('announces what the company is up against', () => {
    expect(openingLine(['wraith'])).toBe('A Wraith drifts out of the dark!');
    expect(openingLine(['skeleton', 'wraith', 'skeleton'])).toBe('The dead close in: two Skeletons and a Wraith!');
    expect(openingLine(['drowned', 'drowned', 'drowned'])).toBe('The dead close in: three Drowned!');
  });
});
