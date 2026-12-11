import { getHero } from '../heroes/heroes';
import type { HeroId } from '../heroes/heroTypes';

/** How a blow lands; enemies resist or fear some kinds. */
export type DamageKind = 'slash' | 'pierce' | 'blunt' | 'holy' | 'cold';

export type EnemyId = 'drowned' | 'skeleton' | 'wraith' | 'ghoul';

export type SkillId = 'oath_strike' | 'volley' | 'prayer' | 'hold_the_line';

/** A hero's one battle skill. */
export interface SkillDef {
  readonly id: SkillId;
  readonly name: string;
  /** Shown under the command menu. */
  readonly help: string;
  readonly target: 'enemy' | 'allEnemies' | 'allAllies';
  /** Turns before it can be used again (counted on the hero's own turns). */
  readonly cooldown: number;
}

export interface EnemyDef {
  readonly id: EnemyId;
  readonly name: string;
  /** "two Skeletons", "three Drowned". */
  readonly plural: string;
  readonly maxHp: number;
  readonly attack: number;
  readonly defense: number;
  readonly speed: number;
  /** Damage multipliers (missing kinds: ×1). */
  readonly resist: Readonly<Partial<Record<DamageKind, number>>>;
  /** The plain blow and the special one (used `specialChance` of the time). */
  readonly blow: { readonly verb: string; readonly kind: DamageKind };
  readonly special: { readonly name: string; readonly kind: DamageKind; readonly power: number; readonly ignoresDefense: boolean };
  readonly specialChance: number;
  /** Line when it appears. */
  readonly appears: string;
}

export const ENEMIES: Readonly<Record<EnemyId, EnemyDef>> = {
  drowned: {
    id: 'drowned',
    name: 'Drowned',
    plural: 'Drowned',
    maxHp: 46,
    attack: 17,
    defense: 3,
    speed: 2,
    resist: { pierce: 0.75, blunt: 1.25, holy: 1.25 },
    blow: { verb: 'claws at', kind: 'slash' },
    special: { name: 'Drag Under', kind: 'blunt', power: 1.4, ignoresDefense: false },
    specialChance: 0.25,
    appears: 'rises from the water',
  },
  skeleton: {
    id: 'skeleton',
    name: 'Skeleton',
    plural: 'Skeletons',
    maxHp: 34,
    attack: 15,
    defense: 6,
    speed: 5,
    resist: { pierce: 0.5, slash: 0.8, blunt: 1.5, holy: 1.5 },
    blow: { verb: 'hacks at', kind: 'slash' },
    special: { name: 'Pommel Blow', kind: 'blunt', power: 1.25, ignoresDefense: false },
    specialChance: 0.2,
    appears: 'claws up out of the earth',
  },
  wraith: {
    id: 'wraith',
    name: 'Wraith',
    plural: 'Wraiths',
    maxHp: 28,
    attack: 13,
    defense: 2,
    speed: 8,
    resist: { slash: 0.5, pierce: 0.5, blunt: 0.5, holy: 2 },
    blow: { verb: 'rakes', kind: 'cold' },
    special: { name: 'Grave Chill', kind: 'cold', power: 0.9, ignoresDefense: true },
    specialChance: 0.3,
    appears: 'drifts out of the dark',
  },
  ghoul: {
    id: 'ghoul',
    name: 'Ghoul',
    plural: 'Ghouls',
    maxHp: 38,
    attack: 16,
    defense: 4,
    speed: 6,
    resist: { slash: 1.25, holy: 1.5, cold: 0.5 },
    blow: { verb: 'claws at', kind: 'slash' },
    special: { name: 'Frenzy', kind: 'slash', power: 1.4, ignoresDefense: false },
    specialChance: 0.25,
    appears: 'lopes out from between the graves',
  },
};

export interface HeroBattleDef {
  readonly id: HeroId;
  readonly name: string;
  readonly maxHp: number;
  readonly attack: number;
  readonly defense: number;
  readonly speed: number;
  readonly faith: number;
  readonly weapon: DamageKind;
  readonly skill: SkillDef;
}

const SKILLS: Readonly<Record<HeroId, SkillDef>> = {
  aldric: { id: 'oath_strike', name: 'Oath Strike', help: 'Holy blow to one foe (strength and faith).', target: 'enemy', cooldown: 2 },
  elira: { id: 'volley', name: 'Volley', help: 'Arrows at every foe.', target: 'allEnemies', cooldown: 2 },
  malachai: { id: 'prayer', name: 'Prayer', help: 'Heals the whole company.', target: 'allAllies', cooldown: 2 },
  garron: { id: 'hold_the_line', name: 'Hold the Line', help: 'The company takes half damage until his next turn.', target: 'allAllies', cooldown: 3 },
};

/** Malachai's staff is blessed: his plain blows are holy (weak, but ghosts fear them). */
const WEAPONS: Readonly<Record<HeroId, DamageKind>> = { aldric: 'slash', elira: 'pierce', malachai: 'holy', garron: 'pierce' };

/** Battle numbers from a hero's 1–10 ratings (the balancing layer heroes.json leaves to combat). */
export function heroBattleDef(id: HeroId): HeroBattleDef {
  const h = getHero(id);
  return {
    id,
    name: h.name.replace(/^Father /, ''),
    maxHp: 20 + h.stats.hp * 6,
    attack: 4 + h.stats.strength * 2,
    defense: h.stats.defense,
    speed: h.stats.speed,
    faith: h.stats.faith,
    weapon: WEAPONS[id],
    skill: SKILLS[id],
  };
}
