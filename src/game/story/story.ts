import type { Direction8 } from '../heroes/heroSprites';
import type { HeroId } from '../heroes/heroTypes';
import type { NpcDef, TalkLine } from '../exploration/actors';
import type { Point } from '../exploration/sceneTypes';
import { CutscenePlayer } from '../cutscene/CutscenePlayer';
import type { Cutscene } from '../cutscene/cutsceneTypes';
import { ASHFORD_LOCATIONS } from './ashford';

/**
 * A place outside the house graph (Ashford: the chapel square, the town and its buildings). It has its own
 * scene, may open with a cutscene, and leads into the graph through exits
 * whose `to` is a node id.
 */
export interface StoryLocation {
  readonly id: string;
  readonly name: string;
  /** Scene path relative to assets/. */
  readonly scene: string;
  /** Played on arrival until `doneFlag` is set. */
  readonly cutscene: string | null;
  readonly doneFlag: string | null;
  /** Taking this exit sets `departedFlag`: the companions leave with the hero. */
  readonly departExit: string | null;
  readonly departedFlag: string | null;
  /** Props whose id starts with this are townsfolk; they say the cast member `speaker`'s line. */
  readonly talkingProps: { readonly prefix: string; readonly speaker: string } | null;
  /** People drawn into the scene as props (prop id → what they say). */
  readonly people?: Readonly<Record<string, TalkLine>>;
  /** Hotspots where the company can rest (hotspot id → button label); resting heals everyone. */
  readonly rest?: Readonly<Record<string, string>>;
}

export const STORY_FLAGS = {
  prologueDone: 'prologue_done',
  /** Aldric's answer in the prologue: "bold" | "doubt" | "duty". Later dialogue will read it. */
  aldricResolve: 'aldric_resolve',
  /** Elira, Garron and Malachai left the square with Aldric (they only appear in cutscenes now). */
  partyLeftAshford: 'party_left_ashford',
} as const;

export const STORY_LOCATIONS: ReadonlyMap<string, StoryLocation> = new Map(
  [
    {
      id: 'chapel_square',
      name: 'Ashford Chapel',
      scene: 'scenes/chapel_square/scene.json',
      cutscene: 'prologue_chapel',
      doneFlag: STORY_FLAGS.prologueDone,
      departExit: 'road_to_manor',
      departedFlag: STORY_FLAGS.partyLeftAshford,
      talkingProps: { prefix: 'figure_', speaker: 'townsfolk' },
    },
    ...ASHFORD_LOCATIONS,
  ].map((l): [string, StoryLocation] => [l.id, l]),
);

/** New Game starts here, with the prologue. */
export const NEW_GAME_LOCATION = 'chapel_square';

/** The talk line for a cast member after the cutscene, or null if they have none. */
export function talkLineFor(c: Cutscene, id: string): TalkLine | null {
  const text = c.afterControl.talk[id];
  const member = c.cast[id];
  if (!text || !member) return null;
  return {
    name: member.name,
    title: member.title,
    portrait: member.hero && member.portrait ? { hero: member.hero, rect: member.portrait } : null,
    text,
  };
}

export interface StagePosition {
  readonly pos: Point;
  readonly facing: Direction8;
  readonly visible: boolean;
}

/**
 * Where every cast member stands when the cutscene ends (the script run to
 * the end in skip mode). Used to put the companions back on their marks
 * when the square is entered again after the prologue.
 */
export function finalStage(c: Cutscene): Map<string, StagePosition> {
  const actors = new Map<string, { pos: Point; facing: Direction8; walking: boolean; visible: boolean }>();
  const player = new CutscenePlayer(
    c,
    {
      actor: (id) => {
        let a = actors.get(id);
        if (!a) actors.set(id, (a = { pos: { x: 0, y: 0 }, facing: 'S', walking: false, visible: false }));
        return a;
      },
      route: (_from, to) => [to],
      spotlightFor: () => null,
    },
    { setFlag: () => undefined, addQuest: () => undefined, sfx: () => undefined, music: () => undefined, control: () => undefined },
  );
  player.skip();
  return new Map([...actors].map(([id, a]) => [id, { pos: a.pos, facing: a.facing, visible: a.visible }]));
}

/** The companions standing in the square after the cutscene (everyone on stage but `player`). */
export function npcsAfter(c: Cutscene, player: string): NpcDef[] {
  const out: NpcDef[] = [];
  for (const [id, p] of finalStage(c)) {
    const hero = c.cast[id]?.hero;
    if (id === player || !p.visible || !hero) continue;
    out.push({ id, hero: hero as HeroId, at: p.pos, facing: p.facing, talk: talkLineFor(c, id) });
  }
  return out;
}
