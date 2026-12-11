import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { HERO_IDS } from '../heroes/heroTypes';
import { BATTLE_SPRITES, FORMATION, battleSprite, demoGroup, enemySlots, heroSlot, parseBattleSprites, parseFormation, strikeOffset } from './battleArt';
import { dashEase, OATH } from './BattleScreen';
import { ENEMIES, type EnemyId } from './combatants';
import { ENCOUNTER_TABLES } from './encounters';

const asset = (path: string) => resolve(__dirname, '../../../assets', path);
const png = (path: string) => {
  const b = readFileSync(asset(path));
  return { w: b.readUInt32BE(16), h: b.readUInt32BE(20) };
};

describe('battle art: sprites.json', () => {
  it('has a 128×128 sprite and a 24×24 portrait for every hero and every enemy', () => {
    const ids = [...HERO_IDS, ...(Object.keys(ENEMIES) as EnemyId[]), 'aldric_strike' as const];
    for (const id of ids) {
      const s = battleSprite(id);
      expect(existsSync(asset(s.file)), s.file).toBe(true);
      expect(png(s.file)).toEqual({ w: 128, h: 128 });
      if (id === 'aldric_strike') continue;
      expect(s.portrait, id).not.toBeNull();
      expect(png(s.portrait!.file)).toEqual({ w: 24, h: 24 });
    }
    expect(BATTLE_SPRITES.anchor).toEqual([64, 124]);
  });

  it('faces the right way: heroes left, the dead right', () => {
    for (const id of HERO_IDS) expect(battleSprite(id).faces).toBe('left');
    for (const id of Object.keys(ENEMIES) as EnemyId[]) expect(battleSprite(id).faces).toBe('right');
  });

  it('only the wraith floats; lights sit inside the sprite', () => {
    for (const [id, s] of BATTLE_SPRITES.sprites) {
      expect(s.floats, id).toBe(id === 'wraith');
      for (const l of s.lights) {
        expect(l.x).toBeGreaterThanOrEqual(0);
        expect(l.x).toBeLessThan(128);
        expect(l.y).toBeGreaterThanOrEqual(0);
        expect(l.y).toBeLessThan(128);
      }
    }
  });

  it('rejects broken data with the path in the message', () => {
    expect(() => parseBattleSprites({ canvas: [128, 128], anchor: [64], sprites: {} })).toThrow(/anchor/);
    expect(() => parseFormation({ enemies: [], heroes: [] })).toThrow(/Invalid battle art/);
  });
});

describe('battle art: formation.json', () => {
  it('puts the dead on the left and the company on the right, inside 640×360', () => {
    for (const e of FORMATION.enemies) expect(e.x).toBeLessThan(320);
    for (const h of FORMATION.heroes) expect(h.x).toBeGreaterThan(320);
    for (const s of [...FORMATION.enemies, ...FORMATION.heroes]) {
      expect(s.y).toBeLessThanOrEqual(360);
      expect(Number.isInteger(s.x) && Number.isInteger(s.y)).toBe(true);
    }
    for (const id of HERO_IDS) expect(heroSlot(id)).toBeDefined();
  });

  it('fills the front row first, left to right', () => {
    expect(enemySlots(1).map((s) => s.slot)).toEqual(['E_front_1']);
    expect(enemySlots(2).map((s) => s.slot)).toEqual(['E_front_1', 'E_front_2']);
    expect(enemySlots(4).map((s) => s.slot)).toEqual(['E_front_1', 'E_front_2', 'E_back_1', 'E_back_2']);
    expect(() => enemySlots(5)).toThrow(/slots/);
  });

  it('every encounter group fits the formation', () => {
    for (const t of Object.values(ENCOUNTER_TABLES)) for (const g of t.groups) expect(() => enemySlots(g.enemies.length)).not.toThrow();
  });

  it('the demo group lands each enemy in the slot the handoff names', () => {
    const group = demoGroup();
    const slots = enemySlots(group.length);
    expect(group).toEqual(['ghoul', 'skeleton', 'wraith', 'skeleton']);
    slots.forEach((s, i) => expect(FORMATION.demo[s.slot]).toBe(group[i]));
  });

  it('Oath Strike: Aldric plants his feet at strike_at, 38 px right of his target', () => {
    const target = FORMATION.enemies.find((e) => e.slot === 'E_front_2')!;
    expect(target.x + strikeOffset()).toBe(FORMATION.oathStrike.strikeAt[0]);
    expect(FORMATION.oathStrike.targetNudge[0]).toBe(OATH.knockback);
  });
});

describe('Oath Strike timing', () => {
  it('beats land in order', () => {
    expect(OATH.dash[0]).toBeLessThan(OATH.dash[1]);
    expect(OATH.swap).toBeLessThan(OATH.impact);
    expect(OATH.impact).toBeLessThan(OATH.number);
    expect(OATH.arc[0]).toBe(OATH.impact);
    expect(OATH.ret[0]).toBeGreaterThan(OATH.arc[1]);
  });

  it('the dash eases in, then runs on at the speed it reached', () => {
    expect(dashEase(0)).toBe(0);
    expect(dashEase(1)).toBeCloseTo(1, 10);
    // Continuous at the half, and linear after it.
    expect(dashEase(0.5 - 1e-9)).toBeCloseTo(dashEase(0.5), 6);
    expect(dashEase(0.75) - dashEase(0.5)).toBeCloseTo(dashEase(1) - dashEase(0.75), 10);
    expect(dashEase(0.25)).toBeLessThan(0.25);
  });
});
