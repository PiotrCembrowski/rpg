export const HERO_IDS = ['aldric', 'elira', 'malachai', 'garron'] as const;
export type HeroId = (typeof HERO_IDS)[number];

export const HERO_CLASSES = ['Warrior', 'Archer', 'Priest', 'Spearman'] as const;
export type HeroClass = (typeof HERO_CLASSES)[number];

/** What a hero's Faith rests on (drives how Faith can be shaken or restored). */
export const FAITH_ANCHORS = ['oath', 'companions', 'god', 'duty'] as const;
export type FaithAnchor = (typeof FAITH_ANCHORS)[number];

/**
 * Base ratings, 1–10. These are *relative* ratings, not final numbers: a
 * balancing layer scales hp/strength/defense/speed into combat values.
 * Faith is used directly by the resistance formulas. There is deliberately
 * no Magic attribute — Faith replaces it.
 */
export interface HeroStats {
  readonly hp: number;
  readonly strength: number;
  readonly defense: number;
  readonly speed: number;
  readonly faith: number;
}

export const STAT_KEYS = ['hp', 'strength', 'defense', 'speed', 'faith'] as const satisfies ReadonlyArray<
  keyof HeroStats
>;
export const STAT_MIN = 1;
export const STAT_MAX = 10;

export interface HeroDefinition {
  readonly id: HeroId;
  readonly name: string;
  readonly class: HeroClass;
  readonly stats: HeroStats;
  readonly faithAnchor: FaithAnchor;
  /**
   * Passive descriptions, stored only. There is no combat system yet.
   * TODO(combat): turn these into structured effects once combat exists.
   */
  readonly passives: readonly string[];
}

export interface PixelRect {
  readonly x: number;
  readonly y: number;
  readonly w: number;
  readonly h: number;
}

export interface PixelPoint {
  readonly x: number;
  readonly y: number;
}

/** One entry of heroes.json: the definition plus where its art lives. */
export interface HeroManifestEntry extends HeroDefinition {
  readonly file: string;
  readonly sheetFrame: PixelRect;
  /** Top-left position on the title screen, logical pixels. */
  readonly titleScreen: PixelPoint;
}

export interface HeroesManifest {
  readonly spriteSize: { readonly w: number; readonly h: number };
  /** Row (0-based, within the frame) that the feet stand on. */
  readonly feetRow: number;
  readonly sheet: string;
  readonly heroes: readonly HeroManifestEntry[];
  readonly titleScreen: {
    readonly logicalSize: { readonly w: number; readonly h: number };
    readonly background: string;
    /** Back-to-front draw order. */
    readonly drawOrder: readonly HeroId[];
    readonly shadow: string;
  };
}
