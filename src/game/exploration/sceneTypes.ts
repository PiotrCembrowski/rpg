import type { HeroId, PixelPoint } from '../heroes/heroTypes';
import type { Direction8 } from '../heroes/heroSprites';

export type Point = PixelPoint;
export type Polygon = readonly Point[];

export interface SceneProp {
  readonly id: string;
  readonly sprite: string;
  /** Top-left where the cut-out is drawn. */
  readonly x: number;
  readonly y: number;
  /** Ground line used for depth sorting against actors' feet. */
  readonly baseY: number;
  /** Always drawn above actors (chandeliers). */
  readonly foreground: boolean;
  /**
   * Part of the floor (steps, a dais): always drawn under actors, who stand on
   * it rather than behind it.
   */
  readonly floor: boolean;
}

export interface SceneHotspot {
  readonly id: string;
  readonly polygon: Polygon;
  /** Feet position the hero walks to before examining. */
  readonly interactPoint: Point;
  readonly examine: string;
}

/**
 * A way out. Walking into `polygon` (or clicking it) leaves for `target`: a
 * node id from manor.json (`to` in scene.json) or, outside the manor, a scene
 * id. `spawn` is where the hero stands when arriving through this exit from
 * `target` (scene.json `spawnPoint`, or legacy `spawn`).
 */
export interface SceneExit {
  readonly id: string;
  readonly polygon: Polygon;
  readonly target: string;
  readonly spawn?: Point;
  readonly facing?: Direction8;
  readonly label: string | null;
  /** Lock text; shown instead of leaving until the lock's condition is met. */
  readonly locked: string | null;
}

export interface SceneGlow {
  readonly x: number;
  readonly y: number;
  readonly radius: number;
  readonly color: string;
}

export interface SceneLights {
  /** Flame pixels that flicker. */
  readonly candles: readonly Point[];
  /** Fireplace ember pixels that flicker. */
  readonly embers: readonly Point[];
  /** Warm glows pulsing ±2 px (`candleGlow` in older scene.json files is the first). */
  readonly glows: readonly SceneGlow[];
  readonly moonbeam: { readonly polygon: Polygon; readonly color: string } | null;
}

/** Isometric grid the room was built on (debug overlays only). */
export interface SceneIso {
  readonly tileW: number;
  readonly tileH: number;
  readonly originX: number;
  readonly originY: number;
  readonly tilesX: number;
  readonly tilesY: number;
  readonly wallHeight: number;
}

/**
 * Ground where random fights can start (scene.json `encounters`). The first
 * zone holding the hero's feet counts; `table` null marks safe ground (the
 * lamplit streets), otherwise it names an encounter table (battle/encounters.ts).
 */
export interface SceneEncounterZone {
  readonly id: string;
  readonly table: string | null;
  readonly polygon: Polygon;
}

export interface SceneData {
  readonly id: string;
  readonly name: string;
  readonly subtitle: string;
  readonly logicalSize: { readonly w: number; readonly h: number };
  readonly layers: {
    readonly background: string;
    readonly foreground: string | null;
    readonly walkMask: string;
    readonly lightMap: string | null;
  };
  readonly props: readonly SceneProp[];
  /** `start` is null when the scene is only entered through its exits. */
  readonly player: { readonly hero: HeroId; readonly start: Point | null; readonly facing: Direction8 };
  readonly hotspots: readonly SceneHotspot[];
  readonly lights: SceneLights;
  readonly exits: readonly SceneExit[];
  readonly iso: SceneIso | null;
  readonly encounters: readonly SceneEncounterZone[];
  readonly ui: {
    readonly selectionCircle: { readonly w: number; readonly h: number; readonly outer: string; readonly inner: string };
    readonly moveMarker: { readonly color: string; readonly ring: string };
  };
}
