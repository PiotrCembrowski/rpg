import { DIRECTIONS_8, type Direction8 } from '../heroes/heroSprites';
import type { HeroId } from '../heroes/heroTypes';
import type { Point, SceneData } from '../exploration/sceneTypes';
import type { FlagValue } from '../manor/GameState';
import {
  COMMAND_NAMES,
  type CastMember,
  type ChoiceOption,
  type Command,
  type CommandName,
  type Cutscene,
  type PortraitRect,
} from './cutsceneTypes';

export interface CutsceneParseOptions {
  /** Hero ids that have sprites; a cast sprite "…/<heroId>.png" uses that hero. */
  readonly heroIds: readonly string[];
  /** Hero sprite size, to check portrait crops. */
  readonly spriteSize: { readonly w: number; readonly h: number };
  /** The scene folder's stage_marks.json, if it has one. */
  readonly stageMarks?: unknown;
}

/** Fields each command may have (anything else is a typo and fails). */
const FIELDS: Readonly<Record<CommandName, readonly string[]>> = {
  black: [],
  place: ['actor', 'at', 'face'],
  move: ['actor', 'to', 'speed', 'wait'],
  fade_in: ['seconds'],
  fade_out: ['seconds'],
  caption: ['text', 'seconds'],
  say: ['who', 'text'],
  choice: ['who', 'options'],
  spotlight: ['hotspot', 'seconds'],
  sfx: ['id', 'repeat', 'gap', 'loop'],
  music: ['id', 'fade'],
  title_card: ['text', 'seconds'],
  set_flag: ['flag', 'value'],
  quest: ['id', 'title', 'objective', 'marker'],
  control: ['actor'],
};

/**
 * Validate a cutscene JSON. Throws on the first problem with its path, e.g.
 * `prologue_chapel.json: script[12].who: unknown cast member "malachi"`.
 */
export function parseCutscene(raw: unknown, file: string, opts: CutsceneParseOptions): Cutscene {
  const r = obj(raw, file);
  const at = (p: string) => `${file}: ${p}`;
  const id = str(r.id, at('id'));
  const scene = str(r.scene, at('scene'));

  const marks: Record<string, Point> = {};
  if (opts.stageMarks !== undefined) Object.assign(marks, parseMarks(opts.stageMarks, `${file} (stage_marks.json)`));
  for (const [name, p] of Object.entries(parseMarks(r.marks ?? {}, at('marks')))) {
    const prev = marks[name];
    if (prev && (prev.x !== p.x || prev.y !== p.y)) {
      fail(at(`marks.${name}`), `[${p.x}, ${p.y}] disagrees with stage_marks.json [${prev.x}, ${prev.y}]`);
    }
    marks[name] = p;
  }

  const castRaw = obj(r.cast, at('cast'));
  const cast: Record<string, CastMember> = {};
  for (const [key, v] of Object.entries(castRaw)) cast[key] = parseCast(key, v, at(`cast.${key}`), opts);

  const ctx: Ctx = { marks, cast };
  const script = arr(r.script, at('script')).map((c, i) => parseCommand(c, at(`script[${i}]`), ctx, true));
  if (!script.length) fail(at('script'), 'is empty');
  const controls = script.filter((c) => c.cmd === 'control').length;
  if (controls !== 1 || script[script.length - 1]!.cmd !== 'control') {
    fail(at('script'), 'must end with exactly one "control" command');
  }

  const after = obj(r.afterControl ?? {}, at('afterControl'));
  const talk: Record<string, string> = {};
  for (const [who, line] of Object.entries(obj(after.talk ?? {}, at('afterControl.talk')))) {
    if (!cast[who]) fail(at(`afterControl.talk.${who}`), `unknown cast member "${who}"`);
    talk[who] = str(line, at(`afterControl.talk.${who}`));
  }
  const partyRule = after.partyRule === undefined ? null : str(after.partyRule, at('afterControl.partyRule'));

  return { id, scene, marks, cast, script, afterControl: { talk, partyRule } };
}

/** Cross-checks against the scene a cutscene runs in: hotspots, exits, marks on the floor. */
export function checkCutsceneScene(c: Cutscene, scene: SceneData, isWalkable?: (x: number, y: number) => boolean): string[] {
  const errors: string[] = [];
  const hotspots = new Set(scene.hotspots.map((h) => h.id));
  const exits = new Set(scene.exits.map((e) => e.id));
  const visit = (cmds: readonly Command[], path: string) =>
    cmds.forEach((cmd, i) => {
      const p = `${path}[${i}]`;
      if (cmd.cmd === 'spotlight' && !hotspots.has(cmd.hotspot)) errors.push(`${p}.hotspot: no hotspot "${cmd.hotspot}" in ${scene.id}`);
      if (cmd.cmd === 'quest' && cmd.marker !== null && !exits.has(cmd.marker)) errors.push(`${p}.marker: no exit "${cmd.marker}" in ${scene.id}`);
      if (cmd.cmd === 'choice') cmd.options.forEach((o, j) => visit(o.then, `${p}.options[${j}].then`));
    });
  visit(c.script, `${c.id}: script`);
  if (isWalkable) {
    for (const [name, m] of Object.entries(c.marks)) {
      if (!isWalkable(m.x, m.y)) errors.push(`${c.id}: mark "${name}" [${m.x}, ${m.y}] is not on walkable floor`);
    }
  }
  return errors;
}

interface Ctx {
  readonly marks: Readonly<Record<string, Point>>;
  readonly cast: Readonly<Record<string, CastMember>>;
}

function parseMarks(raw: unknown, path: string): Record<string, Point> {
  const out: Record<string, Point> = {};
  for (const [name, v] of Object.entries(obj(raw, path))) {
    const a = arr(v, `${path}.${name}`);
    if (a.length !== 2) fail(`${path}.${name}`, 'must be [x, y]');
    out[name] = { x: num(a[0], `${path}.${name}[0]`), y: num(a[1], `${path}.${name}[1]`) };
  }
  return out;
}

function parseCast(id: string, raw: unknown, path: string, opts: CutsceneParseOptions): CastMember {
  const o = obj(raw, path);
  const name = str(o.name, `${path}.name`);
  const title = o.title === undefined || o.title === null ? null : str(o.title, `${path}.title`);
  let hero: HeroId | null = null;
  if (o.sprite !== null && o.sprite !== undefined) {
    const sprite = str(o.sprite, `${path}.sprite`);
    const base = /([^/]+)\.png$/.exec(sprite)?.[1];
    if (!base || !opts.heroIds.includes(base)) {
      fail(`${path}.sprite`, `"${sprite}" is not a hero sprite (${opts.heroIds.map((h) => `${h}.png`).join(', ')})`);
    }
    hero = base as HeroId;
  }
  let portrait: PortraitRect | null = null;
  if (o.portrait !== null && o.portrait !== undefined) {
    const a = arr(o.portrait, `${path}.portrait`).map((v, i) => int(v, `${path}.portrait[${i}]`));
    if (a.length !== 4) fail(`${path}.portrait`, 'must be [x, y, w, h]');
    const [x, y, w, h] = a as [number, number, number, number];
    if (!hero) fail(`${path}.portrait`, 'needs a sprite to crop from');
    if (x < 0 || y < 0 || w <= 0 || h <= 0 || x + w > opts.spriteSize.w || y + h > opts.spriteSize.h) {
      fail(`${path}.portrait`, `crop [${a.join(', ')}] is outside the ${opts.spriteSize.w}×${opts.spriteSize.h} sprite`);
    }
    portrait = [x, y, w, h];
  }
  return { id, name, title, hero, portrait };
}

function parseCommand(raw: unknown, path: string, ctx: Ctx, topLevel: boolean): Command {
  const o = obj(raw, path);
  const cmd = str(o.cmd, `${path}.cmd`);
  if (!(COMMAND_NAMES as readonly string[]).includes(cmd)) fail(`${path}.cmd`, `unknown command "${cmd}"`);
  const name = cmd as CommandName;
  for (const k of Object.keys(o)) {
    if (k !== 'cmd' && !FIELDS[name].includes(k)) fail(`${path}.${k}`, `"${name}" has no field "${k}"`);
  }
  const f = (k: string) => `${path}.${k}`;
  const mark = (k: string) => {
    const m = str(o[k], f(k));
    if (!ctx.marks[m]) fail(f(k), `unknown mark "${m}"`);
    return m;
  };
  const castId = (k: string, needsSprite: boolean) => {
    const id = str(o[k], f(k));
    const c = ctx.cast[id];
    if (!c) fail(f(k), `unknown cast member "${id}"`);
    if (needsSprite && !c.hero) fail(f(k), `"${id}" has no sprite to put on stage`);
    return id;
  };
  const seconds = (k: string) => {
    const s = num(o[k], f(k));
    if (s < 0) fail(f(k), 'must be ≥ 0');
    return s;
  };

  switch (name) {
    case 'black':
      return { cmd: name };
    case 'place':
      return { cmd: name, actor: castId('actor', true), at: mark('at'), face: face(o.face ?? 'S', f('face')) };
    case 'move': {
      const speed = num(o.speed, f('speed'));
      if (speed <= 0) fail(f('speed'), 'must be > 0');
      return { cmd: name, actor: castId('actor', true), to: mark('to'), speed, wait: bool(o.wait ?? true, f('wait')) };
    }
    case 'fade_in':
    case 'fade_out':
    case 'caption':
    case 'title_card':
    case 'spotlight': {
      const s = seconds('seconds');
      if (name === 'fade_in' || name === 'fade_out') return { cmd: name, seconds: s };
      if (name === 'spotlight') return { cmd: name, hotspot: str(o.hotspot, f('hotspot')), seconds: s };
      return { cmd: name, text: str(o.text, f('text')), seconds: s };
    }
    case 'say':
      return { cmd: name, who: castId('who', false), text: str(o.text, f('text')) };
    case 'choice': {
      const options = arr(o.options, f('options')).map((opt, i) => parseOption(opt, `${f('options')}[${i}]`, ctx));
      if (!options.length) fail(f('options'), 'needs at least one option');
      return { cmd: name, who: castId('who', false), options };
    }
    case 'sfx': {
      const repeat = o.repeat === undefined ? 1 : int(o.repeat, f('repeat'));
      if (repeat < 1) fail(f('repeat'), 'must be ≥ 1');
      return {
        cmd: name,
        id: str(o.id, f('id')),
        repeat,
        gap: o.gap === undefined ? 0 : seconds('gap'),
        loop: bool(o.loop ?? false, f('loop')),
      };
    }
    case 'music':
      return { cmd: name, id: str(o.id, f('id')), fade: o.fade === undefined ? 0 : seconds('fade') };
    case 'set_flag':
      return { cmd: name, flag: str(o.flag, f('flag')), value: flagValue(o.value ?? true, f('value')) };
    case 'quest':
      return {
        cmd: name,
        id: str(o.id, f('id')),
        title: str(o.title, f('title')),
        objective: str(o.objective, f('objective')),
        marker: o.marker === undefined || o.marker === null ? null : str(o.marker, f('marker')),
      };
    case 'control':
      if (!topLevel) fail(path, '"control" can only be used in the main script');
      return { cmd: name, actor: castId('actor', true) };
  }
}

function parseOption(raw: unknown, path: string, ctx: Ctx): ChoiceOption {
  const o = obj(raw, path);
  const set: Record<string, FlagValue> = {};
  for (const [k, v] of Object.entries(obj(o.set ?? {}, `${path}.set`))) set[k] = flagValue(v, `${path}.set.${k}`);
  const then = arr(o.then ?? [], `${path}.then`).map((c, i) => parseCommand(c, `${path}.then[${i}]`, ctx, false));
  return { text: str(o.text, `${path}.text`), set, then };
}

function face(v: unknown, path: string): Direction8 {
  const s = str(v, path);
  if (!(DIRECTIONS_8 as readonly string[]).includes(s)) fail(path, `must be one of ${DIRECTIONS_8.join(', ')}`);
  return s as Direction8;
}

function flagValue(v: unknown, path: string): FlagValue {
  if (typeof v === 'boolean' || (typeof v === 'string' && v.length > 0)) return v;
  return fail(path, 'must be true, false or a word');
}

function obj(v: unknown, path: string): Record<string, unknown> {
  if (typeof v !== 'object' || v === null || Array.isArray(v)) fail(path, 'must be an object');
  return v as Record<string, unknown>;
}
function arr(v: unknown, path: string): unknown[] {
  if (!Array.isArray(v)) fail(path, 'must be an array');
  return v as unknown[];
}
function str(v: unknown, path: string): string {
  if (typeof v !== 'string' || !v.trim()) fail(path, 'must be a non-empty string');
  return v as string;
}
function num(v: unknown, path: string): number {
  if (typeof v !== 'number' || !Number.isFinite(v)) fail(path, 'must be a number');
  return v as number;
}
function int(v: unknown, path: string): number {
  const n = num(v, path);
  if (!Number.isInteger(n)) fail(path, 'must be a whole number');
  return n;
}
function bool(v: unknown, path: string): boolean {
  if (typeof v !== 'boolean') fail(path, 'must be true or false');
  return v as boolean;
}
function fail(path: string, message: string): never {
  throw new Error(`Invalid cutscene: ${path}: ${message}`);
}
