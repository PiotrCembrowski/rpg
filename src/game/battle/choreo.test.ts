import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { Battle, type BattleEvent } from './battle';
import { bannerFor, easeBack, groupEvents, styleOf, Timeline } from './choreo';
import { ENEMIES, heroBattleDef } from './combatants';
import { ENCOUNTER_TABLES } from './encounters';
import { missingGlyphs, textWidth, wrapText } from './fx/pixelFont';
import { CAMERA_RANGE, LAYERS, PARALLAX, STAGES, STAGE_H, STAGE_W, layerPad, layerX, stageLayerPaths } from './stage';
import { HERO_IDS } from '../heroes/heroTypes';

describe('choreography: grouping events into actions', () => {
  it('an act takes the hits, heals and falls after it', () => {
    const events: BattleEvent[] = [
      { kind: 'act', actor: 'elira', move: 'volley', targets: ['skeleton_1', 'wraith_1'], text: 'Elira: Volley!' },
      { kind: 'hit', actor: 'elira', target: 'skeleton_1', amount: 3, crit: false, effect: 'resist' },
      { kind: 'hit', actor: 'elira', target: 'wraith_1', amount: 9, crit: false, effect: null },
      { kind: 'fall', target: 'wraith_1', text: 'Wraith falls apart.' },
      { kind: 'act', actor: 'skeleton_1', move: 'attack', targets: ['aldric'], text: '…' },
      { kind: 'hit', actor: 'skeleton_1', target: 'aldric', amount: 4, crit: false, effect: null },
      { kind: 'say', text: 'Hm.' },
      { kind: 'end', outcome: 'victory', text: 'Done.' },
    ];
    const steps = groupEvents(events);
    expect(steps.map((s) => s.kind)).toEqual(['action', 'action', 'say', 'end']);
    expect(steps[0]!.kind === 'action' && steps[0]!.effects.map((e) => e.kind)).toEqual(['hit', 'hit', 'fall']);
    expect(steps[1]!.kind === 'action' && steps[1]!.effects).toHaveLength(1);
  });

  it('a hit with no act before it is a bug', () => {
    expect(() => groupEvents([{ kind: 'heal', target: 'elira', amount: 3 }])).toThrow(/no action/);
  });

  it('a whole fight groups cleanly, every action with a staging', () => {
    let seed = 11;
    const rng = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    const b = new Battle(['skeleton', 'wraith', 'drowned'], {}, rng);
    const moves = ['attack', 'skill', 'defend', 'attack'] as const;
    let n = 0;
    while (!b.outcome && n < 400) {
      const f = b.next()!;
      const events = f.side === 'enemy' ? b.enemyTurn() : b.command(moves[n % 4] === 'skill' && !b.canUseSkill(f) ? { kind: 'attack', target: '' } : moves[n % 4] === 'attack' ? { kind: 'attack', target: '' } : { kind: moves[n % 4] as 'skill' | 'defend' });
      for (const step of groupEvents(events)) {
        if (step.kind !== 'action') continue;
        const actor = b.fighter(step.act.actor);
        expect(styleOf(actor, step.act.move)).toBeTruthy();
        for (const t of step.act.targets) expect(() => b.fighter(t)).not.toThrow();
      }
      n++;
    }
    expect(b.outcome).not.toBeNull();
  });

  it('styles: who does what', () => {
    const hero = (id: (typeof HERO_IDS)[number]) => ({ hero: id, enemy: null });
    const foe = (id: keyof typeof ENEMIES) => ({ hero: null, enemy: ENEMIES[id] });
    expect(styleOf(hero('aldric'), 'attack')).toBe('melee');
    expect(styleOf(hero('elira'), 'attack')).toBe('arrow');
    expect(styleOf(hero('malachai'), 'attack')).toBe('orb');
    expect(styleOf(hero('aldric'), 'oath_strike')).toBe('oath');
    expect(styleOf(hero('garron'), 'hold_the_line')).toBe('line');
    expect(styleOf(foe('wraith'), 'attack')).toBe('rake');
    expect(styleOf(foe('wraith'), 'special')).toBe('chill');
    expect(styleOf(foe('drowned'), 'special')).toBe('drag');
    expect(styleOf(foe('skeleton'), 'special')).toBe('bash');
    expect(bannerFor({ kind: 'act', actor: 'x', move: 'special', targets: [], text: '' }, { skill: null, enemy: ENEMIES.skeleton })).toBe('Shield Bash');
    expect(bannerFor({ kind: 'act', actor: 'x', move: 'attack', targets: [], text: '' }, { skill: heroBattleDef('aldric').skill, enemy: null })).toBeNull();
  });
});

describe('choreography: timeline', () => {
  it('fires cues once, in order, and tweens from the value at their start', () => {
    const o = { x: 10 };
    const log: string[] = [];
    const tl = new Timeline()
      .at(0.2, () => log.push('b'))
      .at(0.1, () => log.push('a'))
      .tween(o, 'x', 20, 0.5, 0.5, (t) => t);
    o.x = 0; // moved before the tween starts: it starts from here
    tl.update(0.3);
    expect(log).toEqual(['a', 'b']);
    tl.update(0.45);
    expect(o.x).toBeCloseTo(10, 5);
    expect(tl.done).toBe(false);
    tl.update(1);
    expect(o.x).toBe(20);
    expect(tl.done).toBe(true);
    expect(log).toEqual(['a', 'b']);
  });

  it('finish() runs everything to the end', () => {
    const o = { x: 0 };
    let fired = 0;
    const tl = new Timeline().tween(o, 'x', 5, 1, 1).at(3, () => fired++);
    tl.finish();
    expect(o.x).toBe(5);
    expect(fired).toBe(1);
    expect(tl.done).toBe(true);
    expect(easeBack(0)).toBeCloseTo(0, 5);
    expect(easeBack(1)).toBeCloseTo(1, 5);
  });
});

describe('pixel font', () => {
  it('can draw every line the battle shows', () => {
    const lines: string[] = ['VICTORY', 'THE COMPANY HAS FALLEN', 'ESCAPED', 'PRESS CONFIRM', 'CRITICAL!', 'WEAK!', 'RESIST', 'TURN', 'DOWN', 'HP 123/456 +78'];
    lines.push('Strike one foe.', 'Half damage until this hero’s next turn.', 'Try to break away from the fight.', 'Choose a foe. Back to cancel.');
    lines.push('The dead lie still again.', 'The company got away.', 'Darkness takes them…', 'The company tries to break away…', 'The dead cut them off!');
    for (const id of HERO_IDS) {
      const d = heroBattleDef(id);
      lines.push(d.name, d.name.toUpperCase(), d.skill.name, d.skill.help, `${d.name}'s turn.`, `${d.name}: ${d.skill.name}!`, `${d.name} prays over the company.`, `${d.name} plants his spear: Hold the line!`);
    }
    for (const e of Object.values(ENEMIES)) lines.push(e.name, `${e.name} A`, e.plural, e.special.name, e.blow.verb, e.appears, `${e.name} falls apart.`);
    const missing = new Set(lines.flatMap((l) => missingGlyphs(l)));
    expect([...missing]).toEqual([]);
  });

  it('measures and wraps', () => {
    expect(textWidth('')).toBe(0);
    expect(textWidth('A')).toBe(5);
    expect(textWidth('AA')).toBe(11);
    expect(textWidth('i')).toBe(1);
    const lines = wrapText('the dead lie still again', textWidth('the dead lie'));
    expect(lines).toEqual(['the dead lie', 'still again']);
  });
});

describe('battle stages', () => {
  const png = (path: string) => {
    const b = readFileSync(resolve(__dirname, '../../../assets', path));
    return { w: b.readUInt32BE(16), h: b.readUInt32BE(20) };
  };

  it('every encounter table has a stage with all five layers, wide enough to pan', () => {
    for (const table of Object.values(ENCOUNTER_TABLES)) {
      expect(STAGES[table.stage]).toBeDefined();
      const paths = stageLayerPaths(table.stage);
      for (const l of LAYERS) {
        const { w, h } = png(paths[l]);
        expect(h).toBe(STAGE_H);
        expect(w).toBe(STAGE_W + layerPad(l) * 2);
      }
    }
  });

  it('a layer never shows its edge anywhere the camera can go', () => {
    for (const l of LAYERS) {
      const w = STAGE_W + layerPad(l) * 2;
      for (const cam of [-CAMERA_RANGE, 0, CAMERA_RANGE]) {
        const x = layerX(l, cam);
        expect(x).toBeLessThanOrEqual(0);
        expect(x + w).toBeGreaterThanOrEqual(STAGE_W);
      }
    }
    expect(PARALLAX.front).toBeGreaterThan(PARALLAX.ground);
  });
});
