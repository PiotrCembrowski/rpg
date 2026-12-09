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

/** Props at least this wide get the per-column refinement below. */
export const WIDE_PROP = 96;

/**
 * Front edge of a prop's floor footprint in one screen column: the lowest
 * blocked walk-mask pixel at or above the prop's baseY (scanning up to the
 * prop's top), or null when the column has none.
 *
 * Why: a single baseY is the prop's front-most point. That's right for compact
 * furniture, but a wide, U-shaped prop (the Foyer's double staircase) would
 * then cover the hero even where he stands in front of its middle.
 */
export function footprintFront(
  isWalkable: (x: number, y: number) => boolean,
  prop: { readonly y: number; readonly baseY: number },
  column: number,
  pad = 3,
): number | null {
  for (let y = Math.floor(prop.baseY + pad); y >= prop.y; y--) if (!isWalkable(column + 0.5, y + 0.5)) return y;
  return null;
}

/**
 * Depth line to sort a prop against an actor whose feet are at column `x`:
 * baseY, raised to the footprint's front edge in that column for wide props
 * (never lowered, so the plain rule "prop covers the hero when baseY > feet y"
 * still holds wherever the footprint reaches as far forward as baseY).
 */
export function propDepthAt(
  isWalkable: (x: number, y: number) => boolean,
  prop: { readonly y: number; readonly baseY: number; readonly width: number },
  x: number,
): number {
  if (prop.width < WIDE_PROP) return prop.baseY;
  const front = footprintFront(isWalkable, prop, Math.round(x));
  return front === null ? prop.baseY : Math.min(prop.baseY, front);
}
