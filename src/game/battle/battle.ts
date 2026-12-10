import { HERO_IDS, type HeroId } from '../heroes/heroTypes';
import { ENEMIES, heroBattleDef, type DamageKind, type EnemyDef, type EnemyId, type SkillDef, type SkillId } from './combatants';

/** Someone in the fight. `key` is unique: a hero id, or e.g. "skeleton_1". */
export interface Fighter {
  readonly key: string;
  readonly side: 'party' | 'enemy';
  readonly name: string;
  readonly maxHp: number;
  hp: number;
  readonly attack: number;
  readonly defense: number;
  readonly speed: number;
  readonly faith: number;
  readonly weapon: DamageKind;
  readonly resist: Readonly<Partial<Record<DamageKind, number>>>;
  /** Defending: half damage until this fighter's next turn. */
  guarding: boolean;
  /** Own turns left before the skill can be used again. */
  cooldown: number;
  readonly hero: HeroId | null;
  readonly enemy: EnemyDef | null;
  readonly skill: SkillDef | null;
}

export type Command =
  | { readonly kind: 'attack'; readonly target: string }
  | { readonly kind: 'skill'; readonly target?: string }
  | { readonly kind: 'defend' }
  | { readonly kind: 'flee' };

export type Outcome = 'victory' | 'defeat' | 'fled';

/** What an `act` event is, so the screen can play the right animation. */
export type Move = 'attack' | 'special' | 'defend' | 'flee' | SkillId;

export type BattleEvent =
  /** `actor` starts a move against `targets` (empty for defend / flee / party-wide skills). */
  | { readonly kind: 'act'; readonly actor: string; readonly move: Move; readonly targets: readonly string[]; readonly text: string }
  | { readonly kind: 'hit'; readonly actor: string; readonly target: string; readonly amount: number; readonly crit: boolean; readonly effect: 'weak' | 'resist' | null }
  | { readonly kind: 'heal'; readonly target: string; readonly amount: number }
  | { readonly kind: 'fall'; readonly target: string; readonly text: string }
  | { readonly kind: 'say'; readonly text: string }
  | { readonly kind: 'end'; readonly outcome: Outcome; readonly text: string };

/** Half damage while defending or behind Garron's line. */
export const GUARD_FACTOR = 0.5;
export const CRIT_CHANCE = 1 / 16;
export const CRIT_FACTOR = 1.5;

/** Damage before variance: power × defence factor × resistance (faith blunts cold). */
export function baseDamage(power: number, kind: DamageKind, target: Pick<Fighter, 'defense' | 'resist' | 'faith' | 'side'>, ignoresDefense = false): number {
  const def = ignoresDefense ? 1 : 24 / (24 + target.defense * 2);
  let mult = target.resist[kind] ?? 1;
  if (kind === 'cold' && target.side === 'party') mult *= 1 - target.faith * 0.04;
  return power * def * mult;
}

/** Chance that the company gets away: quicker parties flee more easily. */
export function fleeChance(party: readonly Fighter[], enemies: readonly Fighter[]): number {
  const avg = (fs: readonly Fighter[]) => fs.reduce((s, f) => s + f.speed, 0) / Math.max(1, fs.length);
  return Math.max(0.3, Math.min(0.95, 0.6 + (avg(party) - avg(enemies)) * 0.04));
}

/**
 * A turn-based fight: the company (four heroes) against a group of the dead.
 * Each round everyone acts once, fastest first. The battle screen asks the
 * player for each hero's command and plays the returned events; enemies act
 * on their own. Pure logic: the random source is passed in.
 */
export class Battle {
  readonly party: Fighter[];
  readonly enemies: Fighter[];
  private queue: Fighter[] = [];
  private turn: Fighter | null = null;
  private lineHolder: string | null = null;
  private result: Outcome | null = null;
  round = 0;

  constructor(
    enemyIds: readonly EnemyId[],
    partyHp: Readonly<Partial<Record<HeroId, number>>> = {},
    private readonly rng: () => number = Math.random,
  ) {
    if (!enemyIds.length) throw new Error('A battle needs at least one enemy');
    this.party = HERO_IDS.map((id) => {
      const d = heroBattleDef(id);
      const hp = partyHp[id];
      return {
        key: id,
        side: 'party' as const,
        name: d.name,
        maxHp: d.maxHp,
        hp: hp === undefined ? d.maxHp : Math.max(0, Math.min(d.maxHp, Math.round(hp))),
        attack: d.attack,
        defense: d.defense,
        speed: d.speed,
        faith: d.faith,
        weapon: d.weapon,
        resist: {},
        guarding: false,
        cooldown: 0,
        hero: id,
        enemy: null,
        skill: d.skill,
      };
    });
    const counts = new Map<EnemyId, number>();
    for (const id of enemyIds) counts.set(id, (counts.get(id) ?? 0) + 1);
    const seen = new Map<EnemyId, number>();
    this.enemies = enemyIds.map((id) => {
      const e = ENEMIES[id];
      const n = (seen.get(id) ?? 0) + 1;
      seen.set(id, n);
      const letter = counts.get(id)! > 1 ? ` ${String.fromCharCode(64 + n)}` : '';
      return {
        key: `${id}_${n}`,
        side: 'enemy' as const,
        name: `${e.name}${letter}`,
        maxHp: e.maxHp,
        hp: e.maxHp,
        attack: e.attack,
        defense: e.defense,
        speed: e.speed,
        faith: 0,
        weapon: e.blow.kind,
        resist: e.resist,
        guarding: false,
        cooldown: 0,
        hero: null,
        enemy: e,
        skill: null,
      };
    });
    if (this.living('party').length === 0) this.result = 'defeat';
  }

  get outcome(): Outcome | null {
    return this.result;
  }

  /** Whose turn it is (after `next()`). */
  get current(): Fighter | null {
    return this.turn;
  }

  get all(): Fighter[] {
    return [...this.party, ...this.enemies];
  }

  fighter(key: string): Fighter {
    const f = this.all.find((x) => x.key === key);
    if (!f) throw new Error(`No fighter "${key}"`);
    return f;
  }

  living(side: Fighter['side']): Fighter[] {
    return (side === 'party' ? this.party : this.enemies).filter((f) => f.hp > 0);
  }

  /** Hit points left per hero, for the save. */
  partyHp(): Record<HeroId, number> {
    return Object.fromEntries(this.party.map((f) => [f.hero!, f.hp])) as Record<HeroId, number>;
  }

  /** Move on to the next fighter able to act; starts a new round when everyone has acted. */
  next(): Fighter | null {
    if (this.result) return (this.turn = null);
    for (;;) {
      if (!this.queue.length) this.newRound();
      const f = this.queue.shift()!;
      if (f.hp <= 0) continue;
      this.turn = f;
      f.guarding = false;
      if (this.lineHolder === f.key) this.lineHolder = null;
      if (f.cooldown > 0) f.cooldown--;
      return f;
    }
  }

  private newRound(): void {
    this.round++;
    const order = this.all.filter((f) => f.hp > 0).map((f) => ({ f, roll: f.speed + this.rng() * 2 + (f.side === 'party' ? 0.01 : 0) }));
    order.sort((a, b) => b.roll - a.roll);
    this.queue = order.map((o) => o.f);
  }

  /** Who holds the line (Garron, until his next turn), if anyone. */
  get line(): string | null {
    return this.lineHolder;
  }

  /**
   * The next `n` fighters to act after the current one: the rest of this
   * round, then the rounds after by speed (the dice are rolled later, so
   * this is a forecast: near-equal speeds may swap).
   */
  upcoming(n: number): Fighter[] {
    const out = this.queue.filter((f) => f.hp > 0).slice(0, n);
    const order = this.all.filter((f) => f.hp > 0).sort((a, b) => b.speed - a.speed || (a.side === 'party' ? -1 : 1) - (b.side === 'party' ? -1 : 1));
    while (out.length < n && order.length) out.push(...order.slice(0, n - out.length));
    return out;
  }

  /** Can the current hero use their skill now? */
  canUseSkill(f: Fighter | null = this.turn): boolean {
    return !!f?.skill && f.cooldown === 0;
  }

  /** The current hero acts. */
  command(cmd: Command): BattleEvent[] {
    const f = this.turn;
    if (!f || f.side !== 'party' || this.result) throw new Error('Not a hero’s turn');
    const events: BattleEvent[] = [];
    switch (cmd.kind) {
      case 'attack': {
        const t = this.targetOrFirst(cmd.target);
        events.push({ kind: 'act', actor: f.key, move: 'attack', targets: [t.key], text: `${f.name} attacks ${t.name}.` });
        this.strike(f, t, f.attack, f.weapon, false, events);
        break;
      }
      case 'skill':
        if (!this.canUseSkill(f)) throw new Error(`${f.name} can't use a skill now`);
        this.useSkill(f, cmd.target, events);
        f.cooldown = f.skill!.cooldown + 1;
        break;
      case 'defend':
        f.guarding = true;
        events.push({ kind: 'act', actor: f.key, move: 'defend', targets: [], text: `${f.name} braces.` });
        break;
      case 'flee': {
        events.push({ kind: 'act', actor: f.key, move: 'flee', targets: [], text: 'The company tries to break away…' });
        if (this.rng() < fleeChance(this.living('party'), this.living('enemy'))) {
          this.result = 'fled';
          events.push({ kind: 'end', outcome: 'fled', text: 'The company got away.' });
          return events;
        }
        events.push({ kind: 'say', text: 'The dead cut them off!' });
        break;
      }
    }
    return this.finish(events);
  }

  /** The current enemy acts on its own. */
  enemyTurn(): BattleEvent[] {
    const f = this.turn;
    if (!f || f.side !== 'enemy' || this.result) throw new Error('Not an enemy’s turn');
    const e = f.enemy!;
    const targets = this.living('party');
    const weakest = [...targets].sort((a, b) => a.hp / a.maxHp - b.hp / b.maxHp)[0]!;
    const t = this.rng() < 0.3 ? weakest : targets[Math.floor(this.rng() * targets.length)]!;
    const events: BattleEvent[] = [];
    if (this.rng() < e.specialChance) {
      events.push({ kind: 'act', actor: f.key, move: 'special', targets: [t.key], text: `${f.name}: ${e.special.name}!` });
      this.strike(f, t, f.attack * e.special.power, e.special.kind, e.special.ignoresDefense, events);
    } else {
      events.push({ kind: 'act', actor: f.key, move: 'attack', targets: [t.key], text: `${f.name} ${e.blow.verb} ${t.name}.` });
      this.strike(f, t, f.attack, e.blow.kind, false, events);
    }
    return this.finish(events);
  }

  private useSkill(f: Fighter, target: string | undefined, events: BattleEvent[]): void {
    const skill = f.skill!;
    switch (skill.id) {
      case 'oath_strike': {
        const t = this.targetOrFirst(target);
        events.push({ kind: 'act', actor: f.key, move: 'oath_strike', targets: [t.key], text: `${f.name}: Oath Strike!` });
        this.strike(f, t, f.attack * 0.6 + f.faith * 2, 'holy', false, events);
        break;
      }
      case 'volley':
        events.push({ kind: 'act', actor: f.key, move: 'volley', targets: this.living('enemy').map((t) => t.key), text: `${f.name}: Volley!` });
        for (const t of this.living('enemy')) this.strike(f, t, f.attack * 0.6, 'pierce', false, events);
        break;
      case 'prayer': {
        events.push({ kind: 'act', actor: f.key, move: 'prayer', targets: this.party.map((t) => t.key), text: `${f.name} prays over the company.` });
        const amount = 8 + f.faith * 3;
        for (const t of this.party) {
          if (t.hp <= 0 && t !== f) {
            // Prayer raises the fallen too, but only just.
            t.hp = Math.min(t.maxHp, Math.round(amount / 2));
            events.push({ kind: 'heal', target: t.key, amount: t.hp });
            continue;
          }
          const healed = Math.min(t.maxHp - t.hp, amount);
          t.hp += healed;
          if (healed > 0) events.push({ kind: 'heal', target: t.key, amount: healed });
        }
        break;
      }
      case 'hold_the_line':
        this.lineHolder = f.key;
        events.push({ kind: 'act', actor: f.key, move: 'hold_the_line', targets: this.party.map((t) => t.key), text: `${f.name} plants his spear: Hold the line!` });
        break;
      default:
        throw new Error(`Unknown skill ${skill.id}`);
    }
  }

  private targetOrFirst(key: string | undefined): Fighter {
    const t = key ? this.enemies.find((e) => e.key === key && e.hp > 0) : undefined;
    return t ?? this.living('enemy')[0]!;
  }

  private strike(f: Fighter, t: Fighter, power: number, kind: DamageKind, ignoresDefense: boolean, events: BattleEvent[]): void {
    let dmg = baseDamage(power, kind, t, ignoresDefense) * (0.9 + this.rng() * 0.2);
    const crit = this.rng() < CRIT_CHANCE;
    if (crit) dmg *= CRIT_FACTOR;
    if (t.guarding) dmg *= GUARD_FACTOR;
    if (t.side === 'party' && this.lineHolder) dmg *= GUARD_FACTOR;
    const amount = Math.max(1, Math.round(dmg));
    t.hp = Math.max(0, t.hp - amount);
    const m = t.resist[kind] ?? 1;
    events.push({ kind: 'hit', actor: f.key, target: t.key, amount, crit, effect: m > 1 ? 'weak' : m < 1 ? 'resist' : null });
    if (t.hp === 0) {
      events.push({ kind: 'fall', target: t.key, text: t.side === 'enemy' ? `${t.name} falls apart.` : `${t.name} falls!` });
      if (this.lineHolder === t.key) this.lineHolder = null;
    }
  }

  private finish(events: BattleEvent[]): BattleEvent[] {
    if (!this.living('enemy').length) {
      this.result = 'victory';
      // The fallen get back up once the fight is won.
      for (const p of this.party) if (p.hp === 0) p.hp = 1;
      events.push({ kind: 'end', outcome: 'victory', text: 'The dead lie still again.' });
    } else if (!this.living('party').length) {
      this.result = 'defeat';
      events.push({ kind: 'end', outcome: 'defeat', text: 'The company has fallen…' });
    }
    return events;
  }
}
