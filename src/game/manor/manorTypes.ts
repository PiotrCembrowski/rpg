import type { Point } from '../exploration/sceneTypes';

export const FLOORS = ['estate', 'ground', 'upper', 'basement'] as const;
export type Floor = (typeof FLOORS)[number];

export const NODE_KINDS = ['room', 'corridor', 'outdoor'] as const;
export type NodeKind = (typeof NODE_KINDS)[number];

/** Inclusive pixel rectangle on a 640×360 map image. */
export interface MapRect {
  readonly x0: number;
  readonly y0: number;
  readonly x1: number;
  readonly y1: number;
}

export interface ManorNode {
  readonly id: string;
  readonly name: string;
  readonly floor: Floor;
  readonly kind: NodeKind;
  readonly description: string | null;
  readonly mapRect: MapRect | null;
  readonly mapCenter: Point | null;
  /** Path of the finished scene (relative to assets/), or null for a placeholder. */
  readonly scene: string | null;
}

/** Undirected door or path between two nodes. */
export interface ManorEdge {
  readonly a: string;
  readonly b: string;
  readonly kind: string;
  readonly locked: string | null;
}

/** Stairs, secret passages, outside doors, the one-way drop. */
export interface ManorLink {
  readonly id: string;
  readonly a: string;
  readonly b: string;
  readonly kind: string;
  readonly locked: string | null;
}

export interface ManorKeyItem {
  readonly item: string;
  readonly foundIn: readonly string[];
  readonly opens: string;
}

export interface ManorData {
  readonly id: string;
  readonly name: string;
  readonly rules: readonly string[];
  /** Map image per floor, relative to the manor folder. */
  readonly maps: Readonly<Record<Floor, string>>;
  readonly nodes: readonly ManorNode[];
  readonly edges: readonly ManorEdge[];
  readonly links: readonly ManorLink[];
  readonly keyItems: readonly ManorKeyItem[];
}
