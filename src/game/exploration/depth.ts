/** Anything drawn in the depth-sorted middle layer. */
export interface Drawable {
  /** Ground line: feet y for actors, `baseY` for props. Larger = nearer = later. */
  readonly baseY: number;
  /** Tie-break: props (0) before actors (1) at the same baseY. */
  readonly layer: 0 | 1;
  draw(ctx: CanvasRenderingContext2D): void;
}

/** Back-to-front order. Stable for equal keys. */
export function depthSort<T extends Pick<Drawable, 'baseY' | 'layer'>>(items: readonly T[]): T[] {
  return items
    .map((item, i) => ({ item, i }))
    .sort((a, b) => a.item.baseY - b.item.baseY || a.item.layer - b.item.layer || a.i - b.i)
    .map((e) => e.item);
}
