import type { Direction8, HeroSprite } from '../heroes/heroSprites';
import type { HeroId } from '../heroes/heroTypes';
import type { Point } from './sceneTypes';
import { WalkMask } from './walkMask';

/** A character drawn in the scene with the hero's depth sorting and light tint. */
export interface SceneActor {
  readonly id: string;
  readonly sprite: HeroSprite;
  pos: Point;
  facing: Direction8;
  walking: boolean;
  visible: boolean;
  /** Animation clock. */
  time: number;
}

/** A line said when the player talks to someone (dialogue box). */
export interface TalkLine {
  readonly name: string;
  readonly title: string | null;
  /** Hero sprite and crop for the portrait, or null (townsfolk). */
  readonly portrait: { readonly hero: HeroId; readonly rect: readonly [number, number, number, number] } | null;
  readonly text: string;
}

/** Someone standing in the scene who isn't the player. */
export interface NpcDef {
  readonly id: string;
  readonly hero: HeroId;
  readonly at: Point;
  readonly facing: Direction8;
  readonly talk: TalkLine | null;
}

/** Blocked ellipse around an NPC's feet (radii in logical pixels). */
export const NPC_FOOTPRINT = { rx: 7, ry: 3 } as const;

/** A copy of the mask with an ellipse blocked around each point. */
export function withFootprints(mask: WalkMask, feet: readonly Point[], rx: number = NPC_FOOTPRINT.rx, ry: number = NPC_FOOTPRINT.ry): WalkMask {
  if (!feet.length) return mask;
  const data = mask.data.slice();
  for (const f of feet) {
    for (let y = Math.floor(f.y - ry); y <= Math.ceil(f.y + ry); y++) {
      for (let x = Math.floor(f.x - rx); x <= Math.ceil(f.x + rx); x++) {
        if (x < 0 || y < 0 || x >= mask.width || y >= mask.height) continue;
        const dx = (x + 0.5 - f.x) / rx;
        const dy = (y + 0.5 - f.y) / ry;
        if (dx * dx + dy * dy <= 1) data[y * mask.width + x] = 0;
      }
    }
  }
  return new WalkMask(mask.width, mask.height, data);
}

/** How far from someone the hero stops to talk (an ellipse, like the floor). */
export const TALK_DISTANCE = { rx: 16, ry: 8 } as const;

/**
 * Where to stand to talk to someone at `feet`: a walkable spot on an ellipse
 * around them, nearest `from` first and spots in front of them last, so the
 * hero doesn't walk onto (and hide) the person. Null if none of the spots is floor; the caller then
 * walks as close as it can.
 */
export function talkSpots(mask: WalkMask, feet: Point, from: Point, rx: number = TALK_DISTANCE.rx, ry: number = TALK_DISTANCE.ry): Point[] {
  const spots: Point[] = [];
  for (let i = 0; i < 16; i++) {
    const a = (i / 16) * Math.PI * 2;
    const p = { x: Math.round(feet.x + Math.cos(a) * rx) + 0.5, y: Math.round(feet.y + Math.sin(a) * ry) + 0.5 };
    if (mask.isWalkable(Math.floor(p.x), Math.floor(p.y))) spots.push(p);
  }
  // Standing in front of someone (nearer the camera, roughly in line) hides
  // them behind the hero, so spots to the side or behind come first.
  const hides = (p: Point): boolean => p.y > feet.y + 1 && Math.abs(p.x - feet.x) < rx * 0.75;
  const d = (p: Point): number => (p.x - from.x) ** 2 + (p.y - from.y) ** 2 + (hides(p) ? 1e6 : 0);
  return spots.sort((a, b) => d(a) - d(b));
}

/** Whether `p` is already close enough to `feet` to talk without walking. */
export function inTalkRange(p: Point, feet: Point, rx: number = TALK_DISTANCE.rx, ry: number = TALK_DISTANCE.ry): boolean {
  const dx = (p.x - feet.x) / (rx + 2);
  const dy = (p.y - feet.y) / (ry + 2);
  return dx * dx + dy * dy <= 1;
}
