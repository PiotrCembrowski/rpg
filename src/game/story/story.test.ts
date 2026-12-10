import { describe, expect, it } from 'vitest';
import { spotlightCoverage, titleCardSize, TITLE_CARD } from '../cutscene/CutsceneDirector';
import { getCutscene } from '../cutscene/cutscenes';
import { inTalkRange, talkSpots, withFootprints } from '../exploration/actors';
import { SCENES, sceneKeyForPath } from '../exploration/sceneRegistry';
import { WalkMask } from '../exploration/walkMask';
import { GameState, parseGameState } from '../manor/GameState';
import { conditionForText, conditionMet } from '../manor/locks';
import { MANOR_GRAPH } from '../manor/manor';
import { finalStage, NEW_GAME_LOCATION, npcsAfter, STORY_FLAGS, STORY_LOCATIONS, talkLineFor } from './story';

const prologue = getCutscene('prologue_chapel');
const square = STORY_LOCATIONS.get('chapel_square')!;

describe('story locations', () => {
  it('New Game starts in the chapel square, which plays the prologue until it is done', () => {
    expect(NEW_GAME_LOCATION).toBe('chapel_square');
    expect(square).toMatchObject({ cutscene: 'prologue_chapel', doneFlag: STORY_FLAGS.prologueDone, departExit: 'road_to_manor' });
    expect(sceneKeyForPath(square.scene)).toBe('chapel_square');
  });

  it('the square leads into the house graph by the east road; the other exits are locked with their texts', () => {
    const exits = SCENES.get('chapel_square')!.data.exits;
    const road = exits.find((e) => e.id === 'road_to_manor')!;
    expect(road.locked).toBeNull();
    expect(MANOR_GRAPH.has(road.target)).toBe(true);
    expect(road.target).toBe('E1');
    const state = new GameState({ node: 'chapel_square' });
    for (const id of ['to_chapel', 'to_town']) {
      const text = exits.find((e) => e.id === id)!.locked!;
      const cond = conditionForText(text);
      expect(cond, text).not.toBeNull();
      expect(conditionMet(cond!, state, 'chapel_square')).toBe(false);
    }
  });
});

describe('after the prologue', () => {
  it('everyone ends where the script leaves them: Aldric at malachai_walk, the others on their marks', () => {
    const stage = finalStage(prologue);
    expect(stage.get('aldric')).toMatchObject({ pos: { x: 352, y: 244 }, visible: true });
    expect(stage.get('elira')!.pos).toEqual({ x: 300, y: 237 });
    expect(stage.get('garron')!.pos).toEqual({ x: 406, y: 284 });
    expect(stage.get('malachai')!.pos).toEqual({ x: 379, y: 230 });
  });

  it('the companions stay as NPCs with their talk lines (not the player)', () => {
    const npcs = npcsAfter(prologue, 'aldric');
    expect(npcs.map((n) => n.id).sort()).toEqual(['elira', 'garron', 'malachai']);
    const malachai = npcs.find((n) => n.id === 'malachai')!;
    expect(malachai.hero).toBe('malachai');
    expect(malachai.talk).toMatchObject({ name: 'Father Malachai', text: expect.stringContaining('holy water') });
    expect(malachai.talk!.portrait).toEqual({ hero: 'malachai', rect: [8, 0, 24, 28] });
  });

  it('townsfolk talk without a portrait; nobody without a line talks', () => {
    expect(talkLineFor(prologue, 'townsfolk')).toEqual({ name: 'Townsfolk', title: null, portrait: null, text: 'Bring them back, my lord. Please.' });
    expect(talkLineFor(prologue, 'aldric')).toBeNull();
    expect(square.talkingProps).toEqual({ prefix: 'figure_', speaker: 'townsfolk' });
    expect(SCENES.get('chapel_square')!.data.props.some((p) => p.id.startsWith('figure_'))).toBe(true);
  });
});

describe('GameState: word flags and quests', () => {
  it('a flag can hold a word; it counts as set and replaces an on/off value', () => {
    const s = new GameState({ node: 'chapel_square' });
    s.setFlag('aldric_resolve', 'duty');
    expect(s.hasFlag('aldric_resolve')).toBe(true);
    expect(s.flagValue('aldric_resolve')).toBe('duty');
    s.setFlag('aldric_resolve', true);
    expect(s.flagValue('aldric_resolve')).toBe(true);
    s.setFlag('aldric_resolve', false);
    expect(s.hasFlag('aldric_resolve')).toBe(false);
  });

  it('quests are added once and listed while active', () => {
    const s = new GameState({ node: 'chapel_square' });
    const q = { id: 'q_ashen_vow', title: 'The Light and Dark', objective: 'Go east.', marker: 'road_to_manor' };
    expect(s.addQuest(q)).toBe(true);
    expect(s.addQuest(q)).toBe(false);
    expect(s.activeQuests).toEqual([{ ...q, status: 'active' }]);
    s.addQuest({ ...q, status: 'done' });
    expect(s.activeQuests).toEqual([]);
  });

  it('values and quests survive a save round trip; old saves without them still load', () => {
    const s = new GameState({ node: 'chapel_square', flags: [STORY_FLAGS.prologueDone] });
    s.setFlag(STORY_FLAGS.aldricResolve, 'bold');
    s.addQuest({ id: 'q', title: 'T', objective: 'O', marker: null });
    const back = new GameState(parseGameState(JSON.parse(JSON.stringify(s.toJSON())))!);
    expect(back.toJSON()).toEqual(s.toJSON());
    expect(back.flagValue(STORY_FLAGS.aldricResolve)).toBe('bold');

    const old = parseGameState({ node: 'E1', timeOfDay: 'day', flags: [], inventory: [], visited: ['E1'] });
    expect(old).toMatchObject({ values: {}, quests: [] });
    expect(parseGameState({ ...s.toJSON(), values: { a: 3 } })).toBeNull();
    expect(parseGameState({ ...s.toJSON(), quests: [{ id: 'q' }] })).toBeNull();
  });
});

describe('NPCs on the floor', () => {
  const open = WalkMask.fromRows(Array.from({ length: 40 }, () => '.'.repeat(60))); // '.' is floor

  it('an NPC blocks a small ellipse around their feet', () => {
    const m = withFootprints(open, [{ x: 30, y: 20 }]);
    expect(m.isWalkable(30, 20)).toBe(false);
    expect(m.isWalkable(35, 20)).toBe(false);
    expect(m.isWalkable(30, 22)).toBe(false);
    expect(m.isWalkable(38, 20)).toBe(true);
    expect(m.isWalkable(30, 24)).toBe(true);
    expect(open.isWalkable(30, 20)).toBe(true); // the scene's own mask is untouched
  });

  it('the hero stops beside someone to talk, preferring not to stand in front of them', () => {
    const feet = { x: 30, y: 20 };
    const spots = talkSpots(open, feet, { x: 30, y: 39 }); // coming from straight below
    expect(spots.length).toBe(16);
    const first = spots[0]!;
    expect(Math.abs(first.x - feet.x)).toBeGreaterThanOrEqual(12); // beside, not in front
    expect(inTalkRange(first, feet)).toBe(true);
    expect(inTalkRange({ x: 30, y: 39 }, feet)).toBe(false);
    // Only floor counts.
    const narrow = WalkMask.fromRows(Array.from({ length: 40 }, (_, y) => (y === 20 ? '.'.repeat(60) : '#'.repeat(60))));
    expect(talkSpots(narrow, feet, { x: 0, y: 20 }).map((p) => p.y)).toEqual([20.5, 20.5]);
  });
});

describe('cutscene drawing helpers', () => {
  it('the title card is the largest multiple of 24 px that fits', () => {
    expect(titleCardSize(150)).toBe(TITLE_CARD.gridPx * 3); // 450 ≤ 560 < 600
    expect(titleCardSize(140)).toBe(96); // 560 fits exactly
    expect(titleCardSize(900)).toBe(24); // never below the font's own size
  });

  it('the spotlight is clear inside, dark outside, with two dithered steps between', () => {
    const c = { x: 50, y: 50 };
    expect(spotlightCoverage(50, 50, c, 20)).toBe(false);
    expect(spotlightCoverage(50, 90, c, 20)).toBe(true);
    const ring = (r0: number, r1: number) => {
      let dark = 0;
      let all = 0;
      for (let y = 0; y < 100; y++) {
        for (let x = 0; x < 100; x++) {
          const d = Math.hypot(x + 0.5 - c.x, y + 0.5 - c.y);
          if (d > r0 && d <= r1) {
            all++;
            if (spotlightCoverage(x, y, c, 20)) dark++;
          }
        }
      }
      return dark / all;
    };
    expect(ring(20, 23)).toBeCloseTo(0.25, 1);
    expect(ring(23, 26)).toBeCloseTo(0.75, 1);
  });
});
