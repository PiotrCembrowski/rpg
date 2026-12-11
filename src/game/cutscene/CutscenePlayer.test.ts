import { describe, expect, it } from 'vitest';
import prologueJson from '../../../assets/cutscenes/prologue_chapel.json';
import stageMarksJson from '../../../assets/scenes/chapel_square/stage_marks.json';
import type { Point } from '../exploration/sceneTypes';
import { HEROES_MANIFEST } from '../heroes/heroes';
import { HERO_IDS } from '../heroes/heroTypes';
import type { FlagValue } from '../manor/GameState';
import { getCutscene } from './cutscenes';
import type { Cutscene, QuestDef } from './cutsceneTypes';
import { CAPTION_FADE, CutscenePlayer, QUEST_TOAST_SECONDS, type StageActor } from './CutscenePlayer';
import { parseCutscene } from './parseCutscene';

/** A stage and host that record everything. Routes are straight lines. */
function rig(c: Cutscene) {
  const actors = new Map<string, StageActor>();
  const log = {
    flags: new Map<string, FlagValue>(),
    quests: [] as QuestDef[],
    sfx: [] as Array<{ id: string; loop: boolean; at: number }>,
    music: [] as Array<{ id: string; fade: number }>,
    control: null as string | null,
  };
  let clock = 0;
  const player = new CutscenePlayer(
    c,
    {
      actor: (id) => {
        let a = actors.get(id);
        if (!a) actors.set(id, (a = { pos: { x: 0, y: 0 }, facing: 'S', walking: false, visible: false }));
        return a;
      },
      route: (_from: Point, to: Point) => [to],
      spotlightFor: (id) => (id === 'open_grave' ? { centre: { x: 250, y: 224 }, radius: 30 } : null),
    },
    {
      setFlag: (f, v) => log.flags.set(f, v),
      addQuest: (q) => log.quests.push(q),
      sfx: (id, { loop }) => log.sfx.push({ id, loop, at: Math.round(clock * 100) / 100 }),
      music: (id, fade) => log.music.push({ id, fade }),
      control: (a) => (log.control = a),
    },
  );
  const step = (seconds: number, dt = 0.05) => {
    for (let t = 0; t < seconds - 1e-9; t += dt) {
      clock += dt;
      player.update(dt);
    }
  };
  return { player, actors, log, step };
}

/** A cutscene over the chapel square with this script (control added at the end). */
function scripted(script: unknown[]): Cutscene {
  const raw = { ...structuredClone(prologueJson), script: [...script, { cmd: 'control', actor: 'aldric' }] };
  return parseCutscene(raw, 'test.json', { heroIds: HERO_IDS, spriteSize: HEROES_MANIFEST.spriteSize, stageMarks: stageMarksJson });
}

/** Watch a cutscene to the end: every line advanced, choice `pick` taken. */
function watch(c: Cutscene, pick: number) {
  const r = rig(c);
  for (let i = 0; i < 20000 && !r.player.done; i++) {
    r.step(0.05);
    if (r.player.presentation.choice) r.player.pick(pick);
    else if (r.player.waitingForInput) r.player.advance();
  }
  expect(r.player.done).toBe(true);
  return r;
}

function endState(r: ReturnType<typeof rig>) {
  return {
    flags: Object.fromEntries(r.log.flags),
    quests: r.log.quests,
    control: r.log.control,
    actors: Object.fromEntries([...r.actors].map(([id, a]) => [id, { ...a }])),
    loops: r.log.sfx.filter((s) => s.loop).map((s) => s.id),
    music: r.log.music.map((m) => m.id),
  };
}

describe('CutscenePlayer: sequencing', () => {
  it('runs instant commands in the same frame and stops at the first blocking one', () => {
    const { player, actors, step } = rig(
      scripted([
        { cmd: 'black' },
        { cmd: 'place', actor: 'aldric', at: 'aldric', face: 'N' },
        { cmd: 'set_flag', flag: 'a', value: 'x' },
        { cmd: 'say', who: 'aldric', text: 'Hold.' },
        { cmd: 'set_flag', flag: 'b' },
      ]),
    );
    step(0.05);
    expect(player.started).toEqual(['black', 'place', 'set_flag', 'say']);
    expect(player.presentation.fade).toBe(1);
    expect(actors.get('aldric')).toMatchObject({ pos: { x: 332, y: 263 }, facing: 'N', visible: true });
  });

  it('a line waits for the player; advancing while it types completes it first', () => {
    const { player, step } = rig(scripted([{ cmd: 'say', who: 'elira', text: 'Taken? Not killed?' }, { cmd: 'set_flag', flag: 'next' }]));
    step(0.1);
    expect(player.presentation.line).toMatchObject({ who: 'elira', complete: false });
    player.advance();
    expect(player.presentation.line).toMatchObject({ complete: true, shown: 18 });
    step(5);
    expect(player.started).not.toContain('set_flag');
    player.advance();
    step(0.05);
    expect(player.presentation.line).toBeNull();
    expect(player.started).toContain('set_flag');
  });

  it('move with wait:false runs alongside; wait:true blocks until the actor arrives', () => {
    const c = scripted([
      { cmd: 'place', actor: 'elira', at: 'elira' },
      { cmd: 'place', actor: 'aldric', at: 'aldric' },
      { cmd: 'move', actor: 'elira', to: 'aldric_road', speed: 40, wait: false },
      { cmd: 'set_flag', flag: 'after_free_move' },
      // aldric → malachai_walk is ~28 px: 0.7 s at 40 px/s.
      { cmd: 'move', actor: 'aldric', to: 'malachai_walk', speed: 40 },
      { cmd: 'set_flag', flag: 'after_blocking_move' },
    ]);
    const { player, actors, log, step } = rig(c);
    step(0.05);
    expect(log.flags.has('after_free_move')).toBe(true);
    expect(actors.get('elira')!.walking).toBe(true);
    expect(log.flags.has('after_blocking_move')).toBe(false);
    step(0.5);
    expect(log.flags.has('after_blocking_move')).toBe(false);
    step(0.3);
    expect(log.flags.has('after_blocking_move')).toBe(true);
    expect(actors.get('aldric')!.pos).toEqual({ x: 352, y: 244 });
    expect(actors.get('aldric')!.facing).toBe('NE');
    // Elira (125 px at 40 px/s) was still on her way when control came:
    // the hand-off puts her on her mark.
    expect(player.done).toBe(true);
    expect(actors.get('elira')).toMatchObject({ pos: { x: 425, y: 284 }, walking: false });
  });

  it('a repeated sound with a gap blocks for repeat × gap and plays on the beat; others do not block', () => {
    const { log, step } = rig(
      scripted([
        { cmd: 'sfx', id: 'wind_night', loop: true },
        { cmd: 'sfx', id: 'bell_toll', repeat: 3, gap: 1.4 },
        { cmd: 'set_flag', flag: 'after_bells' },
      ]),
    );
    step(4.1);
    expect(log.flags.has('after_bells')).toBe(false);
    step(0.2);
    expect(log.flags.has('after_bells')).toBe(true);
    expect(log.sfx.map((s) => [s.id, s.loop])).toEqual([
      ['wind_night', true],
      ['bell_toll', false],
      ['bell_toll', false],
      ['bell_toll', false],
    ]);
    // 1.4 s apart, to within a frame.
    const tolls = log.sfx.filter((s) => s.id === 'bell_toll').map((s) => s.at);
    expect(Math.abs(tolls[1]! - tolls[0]! - 1.4)).toBeLessThanOrEqual(0.051);
    expect(Math.abs(tolls[2]! - tolls[1]! - 1.4)).toBeLessThanOrEqual(0.051);
  });

  it('a caption fades in, holds for its seconds and fades out, blocking throughout', () => {
    const { player, log, step } = rig(scripted([{ cmd: 'caption', text: 'Ashford.', seconds: 3 }, { cmd: 'set_flag', flag: 'after' }]));
    step(CAPTION_FADE / 2);
    expect(player.presentation.caption?.alpha).toBeCloseTo(0.5, 1);
    step(2);
    expect(player.presentation.caption).toEqual({ text: 'Ashford.', alpha: 1 });
    step(3 + 2 * CAPTION_FADE - 2.2 - 0.1);
    expect(log.flags.has('after')).toBe(false);
    step(0.2);
    expect(player.presentation.caption).toBeNull();
    expect(log.flags.has('after')).toBe(true);
  });

  it('holding advance makes fades twice as fast and typing four times as fast', () => {
    const fade = rig(scripted([{ cmd: 'black' }, { cmd: 'fade_in', seconds: 2 }, { cmd: 'set_flag', flag: 'lit' }]));
    fade.player.setHeld(true);
    fade.step(1.05);
    expect(fade.log.flags.has('lit')).toBe(true);

    const text = 'Dug out from below and thrown outwards over the wall';
    const typing = rig(scripted([{ cmd: 'say', who: 'garron', text }]));
    typing.step(0.25);
    const normal = typing.player.presentation.line!.shown;
    const held = rig(scripted([{ cmd: 'say', who: 'garron', text }]));
    held.player.setHeld(true);
    held.step(0.25);
    expect(held.player.presentation.line!.shown).toBe(normal * 4);
  });

  it('a quest is added at once and shows its toast for three seconds', () => {
    const { player, log, step } = rig(
      scripted([{ cmd: 'quest', id: 'q', title: 'The Light and Dark', objective: 'Go east.', marker: 'road_to_manor' }, { cmd: 'set_flag', flag: 'after' }]),
    );
    step(0.05);
    expect(log.quests).toEqual([{ id: 'q', title: 'The Light and Dark', objective: 'Go east.', marker: 'road_to_manor' }]);
    expect(player.presentation.toast?.title).toBe('The Light and Dark');
    step(QUEST_TOAST_SECONDS - 0.2);
    expect(log.flags.has('after')).toBe(false);
    step(0.3);
    expect(log.flags.has('after')).toBe(true);
    expect(log.control).toBe('aldric');
  });

  it('a spotlight sits on its hotspot for its seconds', () => {
    const { player, step } = rig(scripted([{ cmd: 'spotlight', hotspot: 'open_grave', seconds: 2.5 }]));
    step(1);
    expect(player.presentation.spotlight).toEqual({ centre: { x: 250, y: 224 }, radius: 30, alpha: 1 });
    step(1.6);
    expect(player.presentation.spotlight).toBeNull();
    expect(player.done).toBe(true);
  });
});

describe('CutscenePlayer: choices', () => {
  const choice = {
    cmd: 'choice',
    who: 'aldric',
    options: [
      { text: 'Ride.', set: { aldric_resolve: 'bold' }, then: [{ cmd: 'say', who: 'malachai', text: 'Bold.' }] },
      { text: 'Wait.', set: { aldric_resolve: 'doubt', cautious: true }, then: [{ cmd: 'say', who: 'malachai', text: 'Doubt.' }] },
    ],
  };

  it('arrow keys move the selection (wrapping); picking sets its flags and plays its reply before the rest', () => {
    const { player, log, step } = rig(scripted([choice, { cmd: 'say', who: 'elira', text: 'After.' }]));
    step(0.05);
    expect(player.presentation.choice).toEqual({ who: 'aldric', options: ['Ride.', 'Wait.'], selected: 0 });
    player.moveSelection(-1);
    expect(player.presentation.choice!.selected).toBe(1);
    player.moveSelection(1);
    player.moveSelection(1);
    player.advance(); // Enter picks the selected one
    step(0.05);
    expect(Object.fromEntries(log.flags)).toEqual({ aldric_resolve: 'doubt', cautious: true });
    expect(player.presentation.line).toMatchObject({ who: 'malachai', text: 'Doubt.' });
  });

  it('the prologue choice sets aldric_resolve to the picked word', () => {
    expect(watch(getCutscene('prologue_chapel'), 0).log.flags.get('aldric_resolve')).toBe('bold');
    expect(watch(getCutscene('prologue_chapel'), 1).log.flags.get('aldric_resolve')).toBe('doubt');
    expect(watch(getCutscene('prologue_chapel'), 2).log.flags.get('aldric_resolve')).toBe('duty');
  });
});

describe('CutscenePlayer: skip', () => {
  const prologue = getCutscene('prologue_chapel');
  const watched = endState(watch(prologue, 0));

  it('watching the prologue ends with the flags, the quest and Aldric at malachai_walk', () => {
    expect(watched.flags).toEqual({ aldric_resolve: 'bold', prologue_done: true });
    expect(watched.quests.map((q) => q.id)).toEqual(['q_ashen_vow']);
    expect(watched.control).toBe('aldric');
    expect(watched.actors.aldric).toMatchObject({ pos: { x: 352, y: 244 }, visible: true, walking: false });
    expect(watched.loops).toEqual(['wind_night']);
  });

  it('skipping at any point gives the same end state as watching (first option for the choice)', () => {
    for (const after of [0, 0.05, 2, 5, 12, 30]) {
      const r = rig(prologue);
      for (let t = 0; t < after; t += 0.05) {
        r.step(0.05);
        if (r.player.presentation.line?.complete) r.player.advance();
      }
      r.player.skip();
      expect(r.player.done).toBe(true);
      expect(endState(r)).toEqual(watched);
      expect(r.player.presentation).toMatchObject({ caption: null, line: null, choice: null, spotlight: null, titleCard: null });
    }
  });

  it('skipping after the choice was answered keeps the answer', () => {
    const r = rig(prologue);
    for (let i = 0; i < 20000; i++) {
      r.step(0.05);
      if (r.player.presentation.choice) break;
      if (r.player.waitingForInput) r.player.advance();
    }
    r.player.pick(2);
    r.step(0.05);
    r.player.skip();
    expect(r.log.flags.get('aldric_resolve')).toBe('duty');
    expect(endState(r)).toEqual({ ...watched, flags: { aldric_resolve: 'duty', prologue_done: true } });
  });

  it('skipped sounds are not played late; music starts without a fade', () => {
    const r = rig(prologue);
    r.player.skip();
    expect(r.log.sfx).toEqual([{ id: 'wind_night', loop: true, at: 0 }]);
    expect(r.log.music).toEqual([{ id: 'prologue_theme', fade: 0 }]);
  });

  it('the quest toast still shows after a skip', () => {
    const r = rig(prologue);
    r.player.skip();
    expect(r.player.presentation.toast?.title).toBe('The Light and Dark');
  });
});
