import { LAYERS, STAGES, Stage, isStageId, stageLayerPaths, type LayerName, type StageId } from './stage';

/**
 * Where a fight is drawn. The graveyard is the hand-made arena
 * (assets/battle/arena/: a graded 640×360 backdrop); the other places are
 * the layered night stages from tools/battle-kit, drawn at 2× behind the
 * fighters. Every arena gets the same fog (in front of the fighters) and
 * vignette from the arena folder.
 */
export type ArenaId = 'graveyard' | StageId;

export const ARENA_FOG = 'battle/arena/graveyard_fog.png';
export const ARENA_VIGNETTE = 'battle/arena/vignette.png';
const GRAVEYARD_BG = 'battle/arena/graveyard_bg.png';

export function isArenaId(id: string): id is ArenaId {
  return id === 'graveyard' || isStageId(id);
}

/** Every image an arena needs (paths under assets/). */
export function arenaImagePaths(id: ArenaId): string[] {
  const own = id === 'graveyard' ? [GRAVEYARD_BG] : LAYERS.map((l) => stageLayerPaths(id)[l]);
  return [...own, ARENA_FOG, ARENA_VIGNETTE];
}

export interface Arena {
  readonly id: ArenaId;
  /** The hand-made backdrop, or null for a layered stage. */
  readonly backdrop: HTMLImageElement | null;
  readonly stage: Stage | null;
  readonly fog: HTMLImageElement;
  readonly vignette: HTMLImageElement;
}

/** Build an arena from its images, in arenaImagePaths order. */
export function makeArena(id: ArenaId, images: readonly HTMLImageElement[], motion: boolean): Arena {
  const fog = images[images.length - 2]!;
  const vignette = images[images.length - 1]!;
  if (id === 'graveyard') return { id, backdrop: images[0]!, stage: null, fog, vignette };
  const layers = Object.fromEntries(LAYERS.map((l, i) => [l, images[i]!])) as Record<LayerName, HTMLImageElement>;
  return { id, backdrop: null, stage: new Stage(STAGES[id], layers, motion), fog, vignette };
}
