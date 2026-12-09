import { describe, expect, it } from 'vitest';
import prologueJson from '../../../assets/cutscenes/prologue_chapel.json';
import stageMarksJson from '../../../assets/scenes/chapel_square/stage_marks.json';
import { readGrayPng } from '../../test/pngGray';
import { SCENES } from '../exploration/sceneRegistry';
import { WalkMask } from '../exploration/walkMask';
import { HEROES_MANIFEST } from '../heroes/heroes';
import { HERO_IDS } from '../heroes/heroTypes';
import { CUTSCENES, getCutscene, loadCutsceneData } from './cutscenes';
import type { Command } from './cutsceneTypes';
import { checkCutsceneScene, parseCutscene } from './parseCutscene';

const FILE = 'cutscenes/prologue_chapel.json';
const opts = { heroIds: HERO_IDS, spriteSize: HEROES_MANIFEST.spriteSize, stageMarks: stageMarksJson };
const clone = (): Record<string, unknown> & { script: Record<string, unknown>[] } => structuredClone(prologueJson) as never;
const parse = (raw: unknown) => parseCutscene(raw, FILE, opts);

/** Every command, choices' `then` included. */
function allCommands(cmds: readonly Command[]): Command[] {
  return cmds.flatMap((c) => (c.cmd === 'choice' ? [c, ...c.options.flatMap((o) => allCommands(o.then))] : [c]));
}

describe('prologue_chapel.json', () => {
  const c = getCutscene('prologue_chapel');

  it('loads and is registered under its file name', () => {
    expect(CUTSCENES.has('prologue_chapel')).toBe(true);
    expect(c.scene).toBe('scenes/chapel_square/scene.json');
    expect(c.script).toHaveLength(39);
  });

  it('has 21 spoken lines, a three-way choice and ends by handing Aldric to the player', () => {
    expect(c.script.filter((s) => s.cmd === 'say')).toHaveLength(21);
    const choice = c.script.find((s) => s.cmd === 'choice');
    expect(choice?.cmd === 'choice' && choice.options.map((o) => o.set.aldric_resolve)).toEqual(['bold', 'doubt', 'duty']);
    expect(c.script.at(-1)).toEqual({ cmd: 'control', actor: 'aldric' });
  });

  it('fills in defaults', () => {
    const sfx = c.script.filter((s) => s.cmd === 'sfx');
    expect(sfx[0]).toEqual({ cmd: 'sfx', id: 'wind_night', repeat: 1, gap: 0, loop: true });
    expect(sfx[1]).toEqual({ cmd: 'sfx', id: 'bell_toll', repeat: 3, gap: 1.4, loop: false });
    expect(c.script.find((s) => s.cmd === 'move')).toMatchObject({ wait: true, speed: 40 });
  });

  it('maps cast sprites to heroes and keeps the townsfolk without one', () => {
    expect(c.cast.aldric).toMatchObject({ name: 'Aldric', title: 'Lord of Ashford', hero: 'aldric', portrait: [8, 0, 24, 28] });
    expect(c.cast.townsfolk).toMatchObject({ hero: null, portrait: null });
  });

  it('merges stage_marks.json with the script marks', () => {
    for (const [name, [x, y]] of Object.entries(stageMarksJson as Record<string, number[]>)) {
      expect(c.marks[name]).toEqual({ x, y });
    }
  });

  it('every mark stands on walkable floor, every spotlight and quest marker exists in the scene', () => {
    const dir = new URL('../../../assets/scenes/chapel_square/', import.meta.url).pathname;
    const png = readGrayPng(`${dir}walkmask.png`);
    const mask = new WalkMask(png.width, png.height, Uint8Array.from(png.data, (v) => (v >= 128 ? 1 : 0)));
    const scene = SCENES.get('chapel_square')!.data;
    expect(checkCutsceneScene(c, scene, (x, y) => mask.isWalkable(x, y))).toEqual([]);
  });

  it('cross-checks catch a missing hotspot, exit or off-floor mark', () => {
    const scene = SCENES.get('chapel_square')!.data;
    const bad = { ...c, script: [{ cmd: 'spotlight', hotspot: 'well', seconds: 1 } as Command, ...c.script] };
    expect(checkCutsceneScene(bad, scene)).toEqual([expect.stringContaining('no hotspot "well"')]);
    const noExit = { ...scene, exits: scene.exits.filter((e) => e.id !== 'road_to_manor') };
    expect(checkCutsceneScene(c, noExit)).toEqual([expect.stringContaining('no exit "road_to_manor"')]);
    expect(checkCutsceneScene(c, scene, () => false).length).toBe(Object.keys(c.marks).length);
  });

  it('choices carry their own commands (the replies)', () => {
    expect(allCommands(c.script).length).toBeGreaterThan(c.script.length);
  });
});

describe('parseCutscene rejects broken scripts loudly', () => {
  const cases: Array<[string, (r: ReturnType<typeof clone>) => void, RegExp]> = [
    ['an unknown command', (r) => (r.script[0] = { cmd: 'shake' }), /script\[0\]\.cmd: unknown command "shake"/],
    ['an unknown field (typo)', (r) => (r.script[10] = { cmd: 'say', who: 'malachai', txt: 'Hm.' }), /script\[10\]\.txt: "say" has no field "txt"/],
    ['an unknown speaker', (r) => (r.script[10] = { cmd: 'say', who: 'malachi', text: 'Hm.' }), /script\[10\]\.who: unknown cast member "malachi"/],
    ['an unknown mark', (r) => (r.script[1] = { cmd: 'place', actor: 'aldric', at: 'altar' }), /script\[1\]\.at: unknown mark "altar"/],
    ['a bad facing', (r) => (r.script[1] = { cmd: 'place', actor: 'aldric', at: 'aldric', face: 'UP' }), /script\[1\]\.face: must be one of/],
    ['putting a spriteless cast member on stage', (r) => (r.script[1] = { cmd: 'place', actor: 'townsfolk', at: 'aldric' }), /no sprite to put on stage/],
    ['a negative duration', (r) => (r.script[8] = { cmd: 'fade_in', seconds: -1 }), /script\[8\]\.seconds: must be ≥ 0/],
    ['a zero speed', (r) => ((r.script[31] as { speed: number }).speed = 0), /script\[31\]\.speed: must be > 0/],
    ['no control at the end', (r) => r.script.pop(), /must end with exactly one "control" command/],
    ['two controls', (r) => r.script.splice(5, 0, { cmd: 'control', actor: 'aldric' }), /must end with exactly one "control" command/],
    [
      'control inside a choice',
      (r) => ((r.script[27] as { options: Array<{ then: unknown[] }> }).options[0]!.then.push({ cmd: 'control', actor: 'aldric' })),
      /"control" can only be used in the main script/,
    ],
    ['an empty choice', (r) => ((r.script[27] as { options: unknown[] }).options = []), /needs at least one option/],
    ['a bad flag value', (r) => (r.script[36] = { cmd: 'set_flag', flag: 'x', value: 3 }), /must be true, false or a word/],
    ['a repeat below 1', (r) => (r.script[6] = { cmd: 'sfx', id: 'bell_toll', repeat: 0 }), /repeat: must be ≥ 1/],
    ['a portrait outside the sprite', (r) => ((r.cast as Record<string, { portrait: number[] }>).elira!.portrait = [30, 50, 24, 28]), /is outside the 40×64 sprite/],
    ['a sprite that is not a hero', (r) => ((r.cast as Record<string, { sprite: string }>).elira!.sprite = 'sprites/wolf.png'), /is not a hero sprite/],
    ['talk for someone not in the cast', (r) => ((r.afterControl as { talk: Record<string, string> }).talk.wenna = 'Boo.'), /afterControl\.talk\.wenna: unknown cast member/],
    ['a mark that disagrees with stage_marks.json', (r) => ((r.marks as Record<string, number[]>).elira = [1, 2]), /marks\.elira: \[1, 2\] disagrees with stage_marks\.json/],
    ['a malformed mark', (r) => ((r.marks as Record<string, unknown>).extra = [1]), /marks\.extra: must be \[x, y\]/],
    ['an empty script', (r) => (r.script = []), /script: is empty/],
  ];

  it.each(cases)('%s', (_name, mutate, message) => {
    const raw = clone();
    mutate(raw);
    expect(() => parse(raw)).toThrow(message);
  });

  it('errors name the file', () => {
    const raw = clone();
    raw.script[0] = { cmd: 'shake' };
    expect(() => parse(raw)).toThrow(/^Invalid cutscene: cutscenes\/prologue_chapel\.json: /);
  });

  it('a scene that is not bundled fails at load', () => {
    const raw = clone();
    raw.scene = 'scenes/nowhere/scene.json';
    expect(() => loadCutsceneData(raw, FILE)).toThrow(/is not a bundled scene/);
  });
});
