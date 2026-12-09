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
}

export interface SceneHotspot {
  readonly id: string;
  readonly polygon: Polygon;
  /** Feet position the hero walks to before examining. */
  readonly interactPoint: Point;
  readonly examine: string;
}

/**
 * Hook for scene transitions. None exist yet; when the hero's feet enter
 * `polygon` the scene asks the game to load `target` at `spawn`.
 */
export interface SceneExit {
  readonly id: string;
  readonly polygon: Polygon;
  readonly target: string;
  readonly spawn?: Point;
  readonly facing?: Direction8;
}

export interface SceneLights {
  readonly candles: readonly Point[];
  readonly candleGlow: { readonly x: number; readonly y: number; readonly radius: number; readonly color: string } | null;
  readonly moonbeam: { readonly polygon: Polygon; readonly color: string } | null;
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
  readonly player: { readonly hero: HeroId; readonly start: Point; readonly facing: Direction8 };
  readonly hotspots: readonly SceneHotspot[];
  readonly lights: SceneLights;
  readonly exits: readonly SceneExit[];
  readonly ui: {
    readonly selectionCircle: { readonly w: number; readonly h: number; readonly outer: string; readonly inner: string };
    readonly moveMarker: { readonly color: string; readonly ring: string };
  };
}
