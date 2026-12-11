import type { SceneEncounterZone } from '../exploration/sceneTypes';

/**
 * A "baked 3D" scene (assets/scenes3d/<id>/): one pre-rendered background
 * with a per-pixel depth map, a top-down walk grid in world units and
 * lights. Characters live in world coordinates (x, y on the ground, z up,
 * 32 units per metre) and are projected onto the picture:
 *
 *   sx = x − y + ox,   sy = (x + y) / 2 − z + oy
 */
export interface Vec3 {
  readonly x: number;
  readonly y: number;
  readonly z: number;
}

export interface BakedLight extends Vec3 {
  /** Linear RGB, may exceed 1. */
  readonly color: readonly [number, number, number];
  readonly radius: number;
}

/**
 * A way out. Feet inside `rect` (world x0 y0 x1 y1) offer `prompt`; the
 * action key (or just walking in, for `edge` exits) leaves for `to`: another
 * baked scene, a manor node or a story location. `spawn` names a key of the
 * target baked scene's `spawn` table.
 */
export interface BakedExit {
  readonly id: string;
  readonly rect: readonly [number, number, number, number];
  readonly to: string;
  readonly spawn: string | null;
  readonly prompt: string;
  readonly edge: boolean;
  /** Lock text (see manor/lockConfig.ts); shown instead of leaving until the lock opens. */
  readonly locked: string | null;
}

export interface BakedNpc extends Vec3 {
  /** Path relative to assets/scenes3d/ ("sprites/npc_priest.png"). */
  readonly sprite: string;
  readonly preset: string;
}

export interface BakedSceneData {
  readonly id: string;
  readonly title: string;
  readonly kind: 'exterior' | 'interior';
  readonly image: string;
  readonly size: { readonly w: number; readonly h: number };
  readonly projection: { readonly ox: number; readonly oy: number };
  readonly unitsPerMetre: number;
  readonly world: { readonly w: number; readonly h: number };
  readonly groundZ: number;
  /** depth = R*256 + G (world x + y + z of the visible surface; 0 = nothing). */
  readonly depthImage: string;
  readonly walk: { readonly image: string; readonly cell: number };
  /** Floor height in world units per walk cell. */
  readonly floorImage: string;
  readonly lights: readonly BakedLight[];
  readonly ambient: readonly [number, number, number];
  readonly npcs: readonly BakedNpc[];
  readonly spawn: ReadonlyMap<string, Vec3>;
  readonly exits: readonly BakedExit[];
  /** Random-fight ground, polygons in world x/y (see battle/encounters.ts). */
  readonly encounters: readonly SceneEncounterZone[];
}
