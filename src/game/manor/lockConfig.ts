import type { TimeOfDay } from './GameState';

/**
 * Every lock in the house, in one place.
 *
 * `locked` texts in manor.json (edges and links) and in scene.json exits are
 * mapped to a condition id here. The puzzles that set the flags don't exist
 * yet: each flag condition carries a TODO, and the debug panel (F7) can set
 * any flag, item or time of day.
 */
export type Condition =
  /** A story flag. */
  | { readonly kind: 'flag'; readonly flag: string; readonly todo: string }
  /** Every one of these key items in the inventory. */
  | { readonly kind: 'items'; readonly items: readonly string[] }
  /** The time of day is this or later. */
  | { readonly kind: 'time'; readonly atLeast: TimeOfDay }
  /** Opened by passing from `side`; stays open after (sets `flag`). */
  | { readonly kind: 'openFrom'; readonly side: string; readonly flag: string; readonly todo: string }
  /** Passable only from `from` (the other way isn't offered at all). */
  | { readonly kind: 'oneWay'; readonly from: string }
  /** Shut for now: the place behind it isn't in the game yet. */
  | { readonly kind: 'never'; readonly todo: string };

export const FLAGS = {
  chapelReconsecrated: 'chapel_reconsecrated',
  organSolved: 'organ_solved',
  act2: 'act_2',
  trapdoorUnbolted: 'trapdoor_unbolted',
  cryptTunnelOpen: 'crypt_tunnel_open',
} as const;

export const CONDITIONS = {
  after_dusk: { kind: 'time', atLeast: 'dusk' },
  chapel_reconsecrated: {
    kind: 'flag',
    flag: FLAGS.chapelReconsecrated,
    todo: 'TODO(puzzle): Father Malachai reconsecrates the chapel (debug: F7 → Reconsecrate).',
  },
  organ_solved: {
    kind: 'flag',
    flag: FLAGS.organSolved,
    todo: 'TODO(puzzle): play the Maze score on the Music Room (G6) organ.',
  },
  act_2: { kind: 'flag', flag: FLAGS.act2, todo: 'TODO(story): set when act 2 begins.' },
  trapdoor_unbolted: {
    kind: 'openFrom',
    side: 'B2',
    flag: FLAGS.trapdoorUnbolted,
    todo: 'TODO(puzzle): unbolting is automatic from the Blood Cellar side for now.',
  },
  crypt_tunnel_open: {
    kind: 'openFrom',
    side: 'B9',
    flag: FLAGS.cryptTunnelOpen,
    todo: 'TODO(puzzle): opening is automatic from the Family Crypt side for now.',
  },
  minstrels_drop: { kind: 'oneWay', from: 'U1' },
  ashford_ford_flooded: { kind: 'never', todo: 'TODO(story): the west road to Kettle Ford is a later scene.' },
  ashford_north_road: { kind: 'never', todo: "TODO(story): the north road to the shepherds' huts is a later scene." },
  gate_key: { kind: 'items', items: ['gate_key'] },
  brass_key: { kind: 'items', items: ['brass_key'] },
  star_chart: { kind: 'items', items: ['star_chart'] },
  sanctum_key: { kind: 'items', items: ['sanctum_piece_locket', 'sanctum_piece_nursery', 'sanctum_piece_crypt'] },
} as const satisfies Record<string, Condition>;

export type ConditionId = keyof typeof CONDITIONS;


/** Lock texts as written in manor.json and scene.json → condition. */
export const LOCK_TEXTS: Readonly<Record<string, ConditionId>> = {
  'Opens only after dusk': 'after_dusk',
  'Reconsecrate the chapel': 'chapel_reconsecrated',
  'Reconsecrate the chapel (Father Malachai)': 'chapel_reconsecrated',
  'Play the maze score on the Music Room organ': 'organ_solved',
  'Barred until act 2': 'act_2',
  'Bolted from below': 'trapdoor_unbolted',
  'Opened from the crypt side': 'crypt_tunnel_open',
  'One-way drop into the ballroom': 'minstrels_drop',
  // Ashford town: the roads that lead off the map.
  'The west road runs to Kettle Ford, and the ford is in flood. Not tonight.': 'ashford_ford_flooded',
  "The north road climbs to the shepherds' huts. Morlaine House comes first.": 'ashford_north_road',
};

/**
 * Key-item locks from manor.json's keyItems table ("opens"), which has no
 * `locked` text of its own. Entering `node` (from anywhere) or crossing
 * between `a` and `b` needs the condition.
 */
export const ITEM_LOCKS: ReadonlyArray<
  { readonly text: string; readonly condition: ConditionId } & ({ readonly node: string } | { readonly a: string; readonly b: string })
> = [
  { a: 'E1', b: 'E2', condition: 'gate_key', text: 'The estate gate is chained. The gate key is in the lodge.' },
  { node: 'G3', condition: 'brass_key', text: 'Locked. The galleries open with the brass key.' },
  { node: 'G4', condition: 'brass_key', text: 'Locked. The galleries open with the brass key.' },
  { node: 'B5', condition: 'star_chart', text: 'A combination lock. The numbers must come from somewhere.' },
  { node: 'B10', condition: 'sanctum_key', text: 'The Sanctum door has three empty settings: locket, nursery, crypt.' },
];

/** Key items: ids used in the inventory, names from manor.json. */
export interface KeyItemDef {
  readonly id: string;
  readonly name: string;
  /** Node the item lies in. */
  readonly node: string;
  /** In a finished room: the hotspot that offers "Take". Placeholders list it in their examine text. */
  readonly hotspot?: string;
  /** TODO notes for items whose use isn't a lock on the graph. */
  readonly todo?: string;
}

export const KEY_ITEMS: readonly KeyItemDef[] = [
  { id: 'gate_key', name: 'Gate key', node: 'E1' },
  { id: 'brass_key', name: 'Brass key', node: 'G8' },
  { id: 'maze_score', name: 'Maze score', node: 'E6', todo: 'TODO(puzzle): used at the G6 organ; sets organ_solved.' },
  { id: 'signet_ring', name: 'Signet ring', node: 'U2', hotspot: 'bed', todo: 'TODO(puzzle): opens the Armoury (G19) cases.' },
  { id: 'star_chart', name: 'Star chart', node: 'U10' },
  { id: 'valve_wheel', name: 'Valve wheel', node: 'U8', todo: 'TODO(puzzle): drains the Flooded Cistern (B6).' },
  { id: 'sanctum_piece_locket', name: "Sanctum key piece (Lady Morlaine's locket)", node: 'E8' },
  { id: 'sanctum_piece_nursery', name: 'Sanctum key piece (nursery)', node: 'U4' },
  { id: 'sanctum_piece_crypt', name: 'Sanctum key piece (crypt)', node: 'B9' },
];

/** Rest points: always, or once a flag is set. */
export const REST_POINTS: ReadonlyArray<{ readonly node: string; readonly flag?: string }> = [
  { node: 'G16' },
  { node: 'G18', flag: FLAGS.chapelReconsecrated },
];
