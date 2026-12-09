import type { Point } from './sceneTypes';
import type { WalkMask } from './walkMask';

/** Walking speed, logical px per second. */
export const WALK_SPEED = 60;


/**
 * Snap an input vector to one of 8 unit directions (null when idle).
 * Keyboard gives -1/0/1 per axis; a stick is analogue and gets snapped too.
 */
export function snapTo8(v: Point, deadzone = 0.3): Point | null {
  if (Math.hypot(v.x, v.y) < deadzone) return null;
  const step = Math.round(Math.atan2(v.y, v.x) / (Math.PI / 4));
  const a = step * (Math.PI / 4);
  const x = Math.round(Math.cos(a) * 1e6) / 1e6;
  const y = Math.round(Math.sin(a) * 1e6) / 1e6;
  return { x: x === 0 ? 0 : x, y: y === 0 ? 0 : y };
}

/**
 * Move by (dx, dy) without leaving walkable pixels of the mask. When the
 * move is blocked, slide: estimate the wall's normal from the mask around
 * the blocked spot and drop the part of the move that goes into the wall.
 * Pushing straight into a wall stops; pushing at an angle glides along it,
 * also along the pixel staircases of slanted edges.
 */
export function moveWithCollision(mask: WalkMask, pos: Point, dx: number, dy: number): Point {
  const ok = (x: number, y: number) => mask.isWalkable(x, y);
  if (ok(pos.x + dx, pos.y + dy)) return { x: pos.x + dx, y: pos.y + dy };
  const n = wallNormal(mask, pos.x + dx, pos.y + dy);
  if (!n) return pos;
  const into = dx * n.x + dy * n.y;
  if (into >= 0) return pos; // not actually moving into this wall
  const sx = dx - into * n.x;
  const sy = dy - into * n.y;
  // Head-on (almost nothing left along the wall): stop rather than drift.
  if (Math.hypot(sx, sy) < 0.25 * Math.hypot(dx, dy)) return pos;
  // Whole slide, or one axis of it to step around a staircase corner.
  for (const [mx, my] of [[sx, sy], [sx, 0], [0, sy]] as const) {
    if ((mx !== 0 || my !== 0) && ok(pos.x + mx, pos.y + my)) return { x: pos.x + mx, y: pos.y + my };
  }
  return pos;
}

/** Unit vector pointing from blocked pixels toward open ones around (x, y). */
export function wallNormal(mask: WalkMask, x: number, y: number, radius = 2): Point | null {
  const cx = Math.floor(x);
  const cy = Math.floor(y);
  let nx = 0;
  let ny = 0;
  for (let oy = -radius; oy <= radius; oy++) {
    for (let ox = -radius; ox <= radius; ox++) {
      if (mask.isWalkable(cx + ox, cy + oy)) {
        nx += ox;
        ny += oy;
      }
    }
  }
  const len = Math.hypot(nx, ny);
  return len < 1e-9 ? null : { x: nx / len, y: ny / len };
}

/**
 * Advance along waypoints by `distance`. Returns the new position, the
 * remaining waypoints and the direction of travel (for facing).
 */
export function followPath(
  pos: Point,
  path: readonly Point[],
  distance: number,
): { pos: Point; path: Point[]; heading: Point | null } {
  let p = pos;
  const rest = [...path];
  let heading: Point | null = null;
  let left = distance;
  while (rest.length && left > 0) {
    const t = rest[0]!;
    const dx = t.x - p.x;
    const dy = t.y - p.y;
    const d = Math.hypot(dx, dy);
    if (d > 1e-9) heading = { x: dx / d, y: dy / d };
    if (d <= left) {
      p = { x: t.x, y: t.y };
      left -= d;
      rest.shift();
    } else {
      p = { x: p.x + (dx / d) * left, y: p.y + (dy / d) * left };
      left = 0;
    }
  }
  return { pos: p, path: rest, heading };
}
