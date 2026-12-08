import { describe, expect, it } from 'vitest';
import heroesJson from '../../../assets/sprites/heroes/heroes.json';
import { titleLineup } from '../title/backdrop';
import { getHero, HEROES, HEROES_MANIFEST } from './heroes';
import {
  buildHeroSprites,
  feetFromTopLeft,
  frameAt,
  getAnimation,
  topLeftFromFeet,
  type HeroSprite,
} from './heroSprites';
import { parseHeroesManifest } from './parseHeroes';

const clone = () => JSON.parse(JSON.stringify(heroesJson)) as { heroes: Array<Record<string, unknown>> };

describe('hero definitions from heroes.json', () => {
  it('defines the four heroes in file order', () => {
    expect(HEROES.map((h) => h.id)).toEqual(['aldric', 'elira', 'malachai', 'garron']);
  });

  it('keeps base stats as given', () => {
    expect(getHero('aldric')).toEqual({
      id: 'aldric',
      name: 'Aldric',
      class: 'Warrior',
      stats: { hp: 10, strength: 9, defense: 10, speed: 3, faith: 7 },
      faithAnchor: 'oath',
      passives: ['OATHBOUND: below 30% HP, immune to Domination and +3 Faith'],
    });
    expect(getHero('malachai').stats.faith).toBe(10);
    expect(getHero('elira').passives).toHaveLength(2);
    expect(getHero('garron').faithAnchor).toBe('duty');
  });

  it('has no Magic attribute anywhere', () => {
    for (const hero of HEROES) {
      expect(Object.keys(hero.stats).sort()).toEqual(['defense', 'faith', 'hp', 'speed', 'strength']);
      expect(JSON.stringify(hero).toLowerCase()).not.toContain('"magic"');
    }
  });

  it('rejects a Magic stat', () => {
    const raw = clone();
    (raw.heroes[0] as { stats: Record<string, number> }).stats.magic = 5;
    expect(() => parseHeroesManifest(raw)).toThrow(/Magic/);
  });

  it('rejects stats outside 1–10', () => {
    const raw = clone();
    (raw.heroes[1] as { stats: Record<string, number> }).stats.speed = 11;
    expect(() => parseHeroesManifest(raw)).toThrow(/heroes\[1\]\.stats\.speed/);
  });

  it('rejects unknown classes and anchors', () => {
    const a = clone();
    a.heroes[0]!.class = 'Mage';
    expect(() => parseHeroesManifest(a)).toThrow(/class/);
    const b = clone();
    b.heroes[0]!.faithAnchor = 'luck';
    expect(() => parseHeroesManifest(b)).toThrow(/faithAnchor/);
  });
});

describe('hero sprites', () => {
  const sprites = buildHeroSprites(HEROES_MANIFEST);
  const sprite = (id: 'aldric' | 'elira' | 'malachai' | 'garron'): HeroSprite => {
    const s = sprites.get(id);
    if (!s) throw new Error(id);
    return s;
  };

  it('anchors bottom-centre on the feet row', () => {
    expect(sprite('aldric').anchor).toEqual({ x: 20, y: 60 });
  });

  it('round-trips feet and top-left on whole pixels', () => {
    const s = sprite('elira');
    expect(topLeftFromFeet(s, { x: 176, y: 172 })).toEqual({ x: 156, y: 112 });
    expect(feetFromTopLeft(s, { x: 156, y: 112 })).toEqual({ x: 176, y: 172 });
    expect(topLeftFromFeet(s, { x: 176.4, y: 171.6 })).toEqual({ x: 156, y: 112 });
  });

  it('uses the sheet frames from heroes.json for idle', () => {
    expect(frameAt(getAnimation(sprite('malachai'), 'idle'), 0)).toEqual({ x: 80, y: 0, w: 40, h: 64 });
  });

  it('falls back to idle for animations that are not drawn yet', () => {
    const s = sprite('garron');
    expect(getAnimation(s, 'walk')).toBe(s.animations.idle);
    expect(getAnimation(s, 'attack')).toBe(s.animations.idle);
  });

  it('steps multi-frame animations', () => {
    const f = (x: number) => ({ x, y: 64, w: 40, h: 64 });
    const anim = { frames: [f(0), f(40), f(80)], frameDuration: 0.1, loop: true };
    expect(frameAt(anim, 0.05)).toEqual(f(0));
    expect(frameAt(anim, 0.15)).toEqual(f(40));
    expect(frameAt(anim, 0.35)).toEqual(f(0));
    expect(frameAt({ ...anim, loop: false }, 5)).toEqual(f(80));
  });
});

describe('title line-up', () => {
  it('draws Elira, Aldric, Father Malachai, Garron back-to-front at the spec positions', () => {
    expect(titleLineup()).toEqual([
      { id: 'elira', topLeft: { x: 156, y: 112 } },
      { id: 'aldric', topLeft: { x: 188, y: 112 } },
      { id: 'malachai', topLeft: { x: 222, y: 112 } },
      { id: 'garron', topLeft: { x: 256, y: 112 } },
    ]);
  });

  it('puts every hero on one ground line', () => {
    const sprites = buildHeroSprites(HEROES_MANIFEST);
    const ground = titleLineup().map(({ id, topLeft }) => feetFromTopLeft(sprites.get(id)!, topLeft).y);
    expect(new Set(ground)).toEqual(new Set([172]));
  });
});
