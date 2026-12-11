import formationJson from '../../../assets/battle/arena/formation.json';
import spritesJson from '../../../assets/battle/sprites/sprites.json';
import { HERO_IDS, type HeroId } from '../heroes/heroTypes';
import type { EnemyId } from './combatants';

/**
 * The battle art's data (assets/battle/): 128×128 sprites with their anchor,
 * facing, bounds, target box, lights and portrait crop (sprites.json), and
 * the stage formation (arena/formation.json). Sizes are read from here, never
 * assumed. Validated when the game loads, like the other data files.
 */

export type ArtId = HeroId | EnemyId | 'aldric_strike';

export interface SpriteLight {
  /** Sprite-local position. */
  readonly x: number;
  readonly y: number;
  readonly r: number;
  readonly color: string;
  readonly k: number;
}

export interface GroundLight {
  /** Offset from the feet point. */
  readonly dx: number;
  readonly dy: number;
  readonly w: number;
  readonly color: string;
  readonly k: number;
}

/** [x0, y0, x1, y1], sprite-local, end exclusive. */
export type Box = readonly [number, number, number, number];

export interface BattleSprite {
  readonly id: string;
  readonly file: string;
  readonly faces: 'left' | 'right';
  readonly bounds: Box;
  readonly targetBox: Box;
  readonly lights: readonly SpriteLight[];
  readonly groundLight: GroundLight | null;
  readonly portrait: { readonly file: string; readonly crop: readonly [number, number, number, number] } | null;
  readonly shadowWidth: number;
  readonly floats: boolean;
}

export interface BattleSprites {
  readonly canvas: readonly [number, number];
  readonly anchor: readonly [number, number];
  readonly sprites: ReadonlyMap<string, BattleSprite>;
}

export interface Slot {
  readonly slot: string;
  readonly x: number;
  readonly y: number;
}

export interface Formation {
  readonly enemies: readonly Slot[];
  readonly heroes: ReadonlyArray<Slot & { readonly hero: HeroId }>;
  /** The demo fight: slot name → enemy. */
  readonly demo: Readonly<Record<string, EnemyId>>;
  readonly oathStrike: {
    readonly strikeAt: readonly [number, number];
    readonly targetNudge: readonly [number, number];
    readonly arc: { readonly cx: number; readonly cy: number; readonly radii: readonly number[]; readonly deg: readonly [number, number] };
  };
}

function fail(path: string, msg: string): never {
  throw new Error(`Invalid battle art: ${path}: ${msg}`);
}
const obj = (v: unknown, p: string): Record<string, unknown> => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : fail(p, 'must be an object'));
const num = (v: unknown, p: string): number => (typeof v === 'number' && Number.isFinite(v) ? v : fail(p, 'must be a number'));
const str = (v: unknown, p: string): string => (typeof v === 'string' && v ? v : fail(p, 'must be a non-empty string'));
const color = (v: unknown, p: string): string => (typeof v === 'string' && /^#[0-9a-fA-F]{6}$/.test(v) ? v : fail(p, 'must be a #RRGGBB colour'));
function nums(v: unknown, n: number, p: string): number[] {
  if (!Array.isArray(v) || v.length !== n) fail(p, `must be ${n} numbers`);
  return v.map((x, i) => num(x, `${p}[${i}]`));
}

export function parseBattleSprites(json: unknown): BattleSprites {
  const o = obj(json, 'sprites.json');
  const [cw, ch] = nums(o.canvas, 2, 'canvas');
  const anchor = nums(o.anchor, 2, 'anchor') as [number, number];
  const box = (v: unknown, p: string): Box => {
    const b = nums(v, 4, p);
    if (b[0]! < 0 || b[1]! < 0 || b[2]! > cw! + 2 || b[3]! > ch! + 2 || b[0]! >= b[2]! || b[1]! >= b[3]!) fail(p, 'is outside the sprite canvas');
    return b as unknown as Box;
  };
  const sprites = new Map<string, BattleSprite>();
  for (const [id, raw] of Object.entries(obj(o.sprites, 'sprites'))) {
    const p = `sprites.${id}`;
    const s = obj(raw, p);
    const faces = s.faces === 'left' || s.faces === 'right' ? s.faces : fail(`${p}.faces`, 'must be "left" or "right"');
    if (!Array.isArray(s.lights)) fail(`${p}.lights`, 'must be a list');
    const lights = s.lights.map((l, i) => {
      const lo = obj(l, `${p}.lights[${i}]`);
      return { x: num(lo.x, `${p}.lights[${i}].x`), y: num(lo.y, `${p}.lights[${i}].y`), r: num(lo.r, `${p}.lights[${i}].r`), color: color(lo.color, `${p}.lights[${i}].color`), k: num(lo.k, `${p}.lights[${i}].k`) };
    });
    let groundLight: GroundLight | null = null;
    if (s.groundLight !== undefined) {
      const g = obj(s.groundLight, `${p}.groundLight`);
      groundLight = { dx: num(g.dx, `${p}.groundLight.dx`), dy: num(g.dy, `${p}.groundLight.dy`), w: num(g.w, `${p}.groundLight.w`), color: color(g.color, `${p}.groundLight.color`), k: num(g.k, `${p}.groundLight.k`) };
    }
    let portrait: BattleSprite['portrait'] = null;
    if (s.portrait !== undefined) {
      const po = obj(s.portrait, `${p}.portrait`);
      portrait = { file: str(po.file, `${p}.portrait.file`), crop: nums(po.crop, 4, `${p}.portrait.crop`) as [number, number, number, number] };
    }
    sprites.set(id, {
      id,
      file: str(s.file, `${p}.file`),
      faces,
      bounds: box(s.bounds, `${p}.bounds`),
      targetBox: box(s.targetBox, `${p}.targetBox`),
      lights,
      groundLight,
      portrait,
      shadowWidth: num(s.shadowWidth, `${p}.shadowWidth`),
      floats: s.floats === true,
    });
  }
  return { canvas: [cw!, ch!], anchor, sprites };
}

export function parseFormation(json: unknown): Formation {
  const o = obj(json, 'formation.json');
  const slots = (v: unknown, p: string) => {
    if (!Array.isArray(v) || !v.length) fail(p, 'must be a non-empty list');
    return v.map((s, i) => {
      const so = obj(s, `${p}[${i}]`);
      return { slot: str(so.slot, `${p}[${i}].slot`), x: num(so.x, `${p}[${i}].x`), y: num(so.y, `${p}[${i}].y`), default: so.default };
    });
  };
  const enemies = slots(o.enemies, 'enemies').map(({ slot, x, y }) => ({ slot, x, y }));
  const heroes = slots(o.heroes, 'heroes').map(({ slot, x, y, default: d }, i) => {
    if (!HERO_IDS.includes(d as HeroId)) fail(`heroes[${i}].default`, 'must be a hero id');
    return { slot, x, y, hero: d as HeroId };
  });
  for (const id of HERO_IDS) if (!heroes.some((h) => h.hero === id)) fail('heroes', `has no slot for ${id}`);
  const demo = obj(o.demo_encounter, 'demo_encounter') as Record<string, EnemyId>;
  for (const k of Object.keys(demo)) if (!enemies.some((e) => e.slot === k)) fail(`demo_encounter.${k}`, 'is not an enemy slot');
  const os = obj(o.oath_strike_demo, 'oath_strike_demo');
  const arc = obj(os.slash_arc, 'oath_strike_demo.slash_arc');
  return {
    enemies,
    heroes,
    demo,
    oathStrike: {
      strikeAt: nums(os.strike_at, 2, 'oath_strike_demo.strike_at') as [number, number],
      targetNudge: nums(os.target_nudge, 2, 'oath_strike_demo.target_nudge') as [number, number],
      arc: {
        cx: num(arc.cx, 'slash_arc.cx'),
        cy: num(arc.cy, 'slash_arc.cy'),
        radii: nums(arc.radii, 3, 'slash_arc.radii'),
        deg: nums(arc.deg, 2, 'slash_arc.deg') as [number, number],
      },
    },
  };
}

export const BATTLE_SPRITES = parseBattleSprites(spritesJson);
export const FORMATION = parseFormation(formationJson);

export function battleSprite(id: ArtId): BattleSprite {
  const s = BATTLE_SPRITES.sprites.get(id);
  if (!s) throw new Error(`No battle sprite "${id}" in sprites.json`);
  return s;
}

/** Front row first (lower on screen), then the back row; left to right within a row. */
export function enemySlots(n: number): Slot[] {
  const rows = [...FORMATION.enemies].sort((a, b) => b.y - a.y);
  const front = rows.slice(0, Math.ceil(rows.length / 2)).sort((a, b) => a.x - b.x);
  const back = rows.slice(front.length).sort((a, b) => a.x - b.x);
  const order = [...front, ...back];
  if (n > order.length) throw new Error(`formation.json has ${order.length} enemy slots; this fight needs ${n}`);
  return order.slice(0, n);
}

export function heroSlot(id: HeroId): Slot {
  return FORMATION.heroes.find((h) => h.hero === id)!;
}

/** The demo encounter as a group in slot order (so enemySlots places each where formation.json says). */
export function demoGroup(): EnemyId[] {
  return enemySlots(Object.keys(FORMATION.demo).length).map((s) => FORMATION.demo[s.slot]!);
}

/**
 * Where an attacker plants its feet to strike a target on the other side:
 * the Oath Strike demo's offset (strike_at − the target's slot), mirrored for
 * the dead attacking the company.
 */
export function strikeOffset(): number {
  const target = FORMATION.enemies.find((e) => e.slot === 'E_front_2') ?? FORMATION.enemies[0]!;
  return FORMATION.oathStrike.strikeAt[0] - target.x;
}
