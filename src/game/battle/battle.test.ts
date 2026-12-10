import { describe, expect, it } from 'vitest';
import { GameState, parseGameState } from '../manor/GameState';
import { Battle, baseDamage, fleeChance, GUARD_FACTOR, type BattleEvent } from './battle';
import { ENEMIES, heroBattleDef } from './combatants';

/** Always returns the same value (0.5: no crit, mid variance, first targets). */
const fixed =
  (v = 0.5) =>
  () =>
    v;

/** Plays the battle with every hero attacking the first living foe. */
function autoplay(b: Battle, max = 200): BattleEvent[] {
  const all: BattleEvent[] = [];
  for (let i = 0; i < max && !b.outcome; i++) {
    const f = b.next()!;
    all.push(...(f.side === 'party' ? b.command({ kind: 'attack', target: b.living('enemy')[0]!.key }) : b.enemyTurn()));
  }
  return all;
}

describe('combatants', () => {
  it('turns the 1–10 hero ratings into battle numbers', () => {
    expect(heroBattleDef('aldric')).toMatchObject({ maxHp: 80, attack: 22, defense: 10, speed: 3, faith: 7, weapon: 'slash' });
    expect(heroBattleDef('elira')).toMatchObject({ maxHp: 44, attack: 18, speed: 10, weapon: 'pierce' });
    expect(heroBattleDef('malachai')).toMatchObject({ name: 'Malachai', weapon: 'holy', skill: { id: 'prayer', target: 'allAllies' } });
    expect(heroBattleDef('garron').skill.id).toBe('hold_the_line');
  });

  it('the dead have their weaknesses: wraiths fear holy blows, skeletons shrug off arrows', () => {
    const wraith = { defense: 0, resist: ENEMIES.wraith.resist, faith: 0, side: 'enemy' as const };
    expect(baseDamage(10, 'holy', wraith)).toBe(20);
    expect(baseDamage(10, 'slash', wraith)).toBe(5);
    const skel = { defense: 0, resist: ENEMIES.skeleton.resist, faith: 0, side: 'enemy' as const };
    expect(baseDamage(10, 'pierce', skel)).toBe(5);
    expect(baseDamage(10, 'blunt', skel)).toBe(15);
  });

  it('defence scales damage down, and faith blunts the cold of the grave', () => {
    const plain = { defense: 6, resist: {}, faith: 0, side: 'enemy' as const };
    expect(baseDamage(36, 'slash', plain)).toBeCloseTo(24);
    expect(baseDamage(36, 'slash', plain, true)).toBe(36);
    const priest = { defense: 0, resist: {}, faith: 10, side: 'party' as const };
    expect(baseDamage(10, 'cold', priest)).toBeCloseTo(6);
  });
});

describe('Battle', () => {
  it('names twins A and B, and starts everyone at full health unless the save says otherwise', () => {
    const b = new Battle(['skeleton', 'skeleton', 'wraith'], { elira: 10 }, fixed());
    expect(b.enemies.map((e) => [e.key, e.name])).toEqual([
      ['skeleton_1', 'Skeleton A'],
      ['skeleton_2', 'Skeleton B'],
      ['wraith_1', 'Wraith'],
    ]);
    expect(b.fighter('elira').hp).toBe(10);
    expect(b.fighter('aldric').hp).toBe(80);
    expect(new Battle(['drowned'], { garron: 999 }).fighter('garron').hp).toBe(68);
  });

  it('the quickest act first each round', () => {
    const b = new Battle(['drowned', 'wraith'], {}, fixed());
    const order: string[] = [];
    for (let i = 0; i < 6; i++) {
      const f = b.next()!;
      order.push(f.key);
      if (f.side === 'party') b.command({ kind: 'defend' });
      else b.enemyTurn();
    }
    expect(order).toEqual(['elira', 'wraith_1', 'garron', 'malachai', 'aldric', 'drowned_1']);
    expect(b.round).toBe(1);
    expect(b.next()!.key).toBe('elira');
    expect(b.round).toBe(2);
  });

  it('an attack hurts the chosen foe; killing the last one wins and lifts the fallen', () => {
    const b = new Battle(['wraith'], { garron: 0 }, fixed());
    expect(b.next()!.key).toBe('elira');
    const ev = b.command({ kind: 'attack', target: 'wraith_1' });
    // 18 × 24/28 × 0.5 (wraiths resist arrows) ≈ 7.7 → 8.
    expect(ev).toContainEqual({ kind: 'hit', actor: 'elira', target: 'wraith_1', amount: 8, crit: false, effect: 'resist' });
    expect(b.fighter('wraith_1').hp).toBe(20);
    const rest = autoplay(b);
    expect(b.outcome).toBe('victory');
    expect(rest.at(-1)).toMatchObject({ kind: 'end', outcome: 'victory' });
    expect(rest.some((e) => e.kind === 'fall' && e.target === 'wraith_1')).toBe(true);
    expect(b.fighter('garron').hp).toBe(1);
    expect(b.next()).toBeNull();
  });

  it('defending halves the next blow', () => {
    const hurt = (guard: boolean) => {
      // Elira (hurt, so the skeleton goes for her) acts first and braces or not.
      const b = new Battle(['skeleton'], { elira: 40 }, fixed(0.1));
      for (;;) {
        const f = b.next()!;
        if (f.side === 'enemy') break;
        b.command(guard ? { kind: 'defend' } : { kind: 'attack', target: 'skeleton_1' });
      }
      const hit = b.enemyTurn().find((e) => e.kind === 'hit')!;
      return hit.kind === 'hit' ? hit.amount : 0;
    };
    expect(hurt(true)).toBeCloseTo(hurt(false) * GUARD_FACTOR, 0);
  });

  it('a skill rests for its cooldown, counted on the hero’s own turns', () => {
    const b = new Battle(['drowned', 'drowned', 'drowned'], {}, fixed());
    const eliraTurn = () => {
      for (;;) {
        const f = b.next()!;
        if (f.key === 'elira') return f;
        if (f.side === 'party') b.command({ kind: 'defend' });
        else b.enemyTurn();
      }
    };
    eliraTurn();
    expect(b.canUseSkill()).toBe(true);
    const volley = b.command({ kind: 'skill' });
    expect(volley.filter((e) => e.kind === 'hit')).toHaveLength(3);
    eliraTurn();
    expect(b.canUseSkill()).toBe(false);
    expect(() => b.command({ kind: 'skill' })).toThrow();
    b.command({ kind: 'defend' });
    eliraTurn();
    expect(b.canUseSkill()).toBe(false);
    b.command({ kind: 'defend' });
    eliraTurn();
    expect(b.canUseSkill()).toBe(true);
  });

  it("Malachai's prayer heals the company and raises the fallen", () => {
    const b = new Battle(['drowned'], { aldric: 10, elira: 0 }, fixed());
    for (;;) {
      const f = b.next()!;
      if (f.key === 'malachai') break;
      if (f.side === 'party') b.command({ kind: 'defend' });
      else b.enemyTurn();
    }
    const hpBefore = b.fighter('aldric').hp;
    const ev = b.command({ kind: 'skill' });
    expect(b.fighter('aldric').hp).toBe(Math.min(80, hpBefore + 38));
    expect(b.fighter('elira').hp).toBe(19);
    expect(ev.filter((e) => e.kind === 'heal').map((e) => (e.kind === 'heal' ? e.target : ''))).toContain('elira');
  });

  it("Garron's line halves what the dead deal to everyone until his next turn", () => {
    const b = new Battle(['skeleton'], {}, fixed(0.1));
    let lineHit = 0;
    for (;;) {
      const f = b.next()!;
      if (f.side === 'enemy') {
        const hit = b.enemyTurn().find((e) => e.kind === 'hit');
        if (hit?.kind === 'hit') lineHit = hit.amount;
        break;
      }
      b.command(f.key === 'garron' ? { kind: 'skill' } : { kind: 'attack', target: 'skeleton_1' });
    }
    const plain = new Battle(['skeleton'], {}, fixed(0.1));
    let plainHit = 0;
    for (;;) {
      const f = plain.next()!;
      if (f.side === 'enemy') {
        const hit = plain.enemyTurn().find((e) => e.kind === 'hit');
        if (hit?.kind === 'hit') plainHit = hit.amount;
        break;
      }
      plain.command({ kind: 'attack', target: 'skeleton_1' });
    }
    expect(lineHit).toBeLessThan(plainHit);
  });

  it('fleeing works by chance: quicker companies get away more easily', () => {
    const run = (roll: number) => {
      const b = new Battle(['drowned'], {}, fixed(roll));
      b.next();
      return { events: b.command({ kind: 'flee' }), outcome: b.outcome };
    };
    expect(run(0.1).outcome).toBe('fled');
    const fail = run(0.99);
    expect(fail.outcome).toBeNull();
    expect(fail.events).toContainEqual({ kind: 'say', text: 'The dead cut them off!' });
    const slow = new Battle(['wraith', 'wraith'], {}).living('enemy');
    const quick = new Battle(['drowned'], {}).living('enemy');
    const party = new Battle(['drowned'], {}).living('party');
    expect(fleeChance(party, quick)).toBeGreaterThan(fleeChance(party, slow));
  });

  it('the company falls when nobody is left standing', () => {
    const b = new Battle(['drowned', 'drowned', 'drowned'], { aldric: 1, elira: 1, malachai: 1, garron: 1 }, fixed());
    for (let i = 0; i < 40 && !b.outcome; i++) {
      const f = b.next()!;
      if (f.side === 'party') b.command({ kind: 'defend' });
      else b.enemyTurn();
    }
    expect(b.outcome).toBe('defeat');
    expect(Object.values(b.partyHp())).toEqual([0, 0, 0, 0]);
  });

  it('a whole fight against each table plays to an end', () => {
    for (const group of [['drowned', 'drowned'], ['skeleton', 'wraith', 'skeleton'], ['wraith', 'wraith']] as const) {
      let seed = 7;
      const rng = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
      const b = new Battle(group, {}, rng);
      autoplay(b);
      expect(b.outcome).not.toBeNull();
    }
  });

  it('acts say what they are and whom they target', () => {
    const b = new Battle(['skeleton', 'skeleton'], {}, fixed());
    while (b.next()!.side !== 'party');
    const hero = b.current!;
    const [act] = b.command({ kind: 'attack', target: 'skeleton_2' });
    expect(act).toMatchObject({ kind: 'act', actor: hero.key, move: 'attack', targets: ['skeleton_2'] });
  });

  it('forecasts the turn order: the rest of the round, then by speed', () => {
    const b = new Battle(['wraith', 'drowned'], {}, fixed());
    const first = b.next()!;
    const next = b.upcoming(10);
    expect(next).toHaveLength(10);
    expect(next).not.toContain(undefined);
    // This round: everyone but the one acting, fastest first.
    expect(next.slice(0, 5).map((f) => f.key).sort()).toEqual(b.all.filter((f) => f !== first).map((f) => f.key).sort());
    expect(next.slice(0, 5).every((f, i, a) => i === 0 || a[i - 1]!.speed >= f.speed)).toBe(true);
    // The round after starts with the fastest of all.
    expect(next[5]!.speed).toBe(Math.max(...b.all.map((f) => f.speed)));
  });
});

describe('GameState: party hit points', () => {
  it('keeps only hurt heroes, saves them, and rest heals everyone', () => {
    const s = new GameState({ node: 'ashford_town' });
    let changes = 0;
    s.subscribe(() => changes++);
    s.setPartyHp({ aldric: 80, elira: 12, malachai: 50, garron: 0 }, { aldric: 80, elira: 44, malachai: 50, garron: 68 });
    expect(Object.fromEntries(s.partyHp)).toEqual({ elira: 12, garron: 0 });
    expect(changes).toBe(1);
    const back = new GameState(parseGameState(JSON.parse(JSON.stringify(s.toJSON())))!);
    expect(Object.fromEntries(back.partyHp)).toEqual({ elira: 12, garron: 0 });
    s.healParty();
    expect(s.partyHp.size).toBe(0);
    expect(parseGameState({ ...s.toJSON(), partyHp: { elira: 'x' } })).toBeNull();
    expect(parseGameState({ ...s.toJSON(), partyHp: undefined })).not.toBeNull();
  });
});
