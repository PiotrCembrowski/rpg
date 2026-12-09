import type { Direction8 } from '../heroes/heroSprites';
import type { HeroId } from '../heroes/heroTypes';
import type { Point } from '../exploration/sceneTypes';
import type { FlagValue } from '../manor/GameState';

/** Every command a cutscene script can use (see README, "Writing a cutscene"). */
export const COMMAND_NAMES = [
  'black',
  'place',
  'move',
  'fade_in',
  'fade_out',
  'caption',
  'say',
  'choice',
  'spotlight',
  'sfx',
  'music',
  'title_card',
  'set_flag',
  'quest',
  'control',
] as const;
export type CommandName = (typeof COMMAND_NAMES)[number];

export interface ChoiceOption {
  readonly text: string;
  /** Flags to set when picked. */
  readonly set: Readonly<Record<string, FlagValue>>;
  /** Commands run after picking (usually the reply). */
  readonly then: readonly Command[];
}

export interface QuestDef {
  readonly id: string;
  readonly title: string;
  readonly objective: string;
  /** Exit id the objective marker goes on. */
  readonly marker: string | null;
}

export type Command =
  | { readonly cmd: 'black' }
  | { readonly cmd: 'place'; readonly actor: string; readonly at: string; readonly face: Direction8 }
  | { readonly cmd: 'move'; readonly actor: string; readonly to: string; readonly speed: number; readonly wait: boolean }
  | { readonly cmd: 'fade_in' | 'fade_out'; readonly seconds: number }
  | { readonly cmd: 'caption'; readonly text: string; readonly seconds: number }
  | { readonly cmd: 'say'; readonly who: string; readonly text: string }
  | { readonly cmd: 'choice'; readonly who: string; readonly options: readonly ChoiceOption[] }
  | { readonly cmd: 'spotlight'; readonly hotspot: string; readonly seconds: number }
  | { readonly cmd: 'sfx'; readonly id: string; readonly repeat: number; readonly gap: number; readonly loop: boolean }
  | { readonly cmd: 'music'; readonly id: string; readonly fade: number }
  | { readonly cmd: 'title_card'; readonly text: string; readonly seconds: number }
  | { readonly cmd: 'set_flag'; readonly flag: string; readonly value: FlagValue }
  | ({ readonly cmd: 'quest' } & QuestDef)
  | { readonly cmd: 'control'; readonly actor: string };

export type CommandOf<K extends CommandName> = Extract<Command, { cmd: K }>;

/** Portrait crop in sprite pixels: x, y, w, h. */
export type PortraitRect = readonly [number, number, number, number];

export interface CastMember {
  readonly id: string;
  readonly name: string;
  /** Shown after the name in the dialogue box (e.g. "Lord of Ashford"). */
  readonly title: string | null;
  /** Hero id whose sprite this cast member uses, or null (voices only, e.g. townsfolk). */
  readonly hero: HeroId | null;
  readonly portrait: PortraitRect | null;
}

export interface Cutscene {
  readonly id: string;
  /** Scene path relative to assets/ ("scenes/chapel_square/scene.json"). */
  readonly scene: string;
  /** Named feet points: the scene's stage_marks.json plus the script's own. */
  readonly marks: Readonly<Record<string, Point>>;
  readonly cast: Readonly<Record<string, CastMember>>;
  readonly script: readonly Command[];
  readonly afterControl: {
    /** One line per cast id, said when the player talks to them after the cutscene. */
    readonly talk: Readonly<Record<string, string>>;
    readonly partyRule: string | null;
  };
}
