import type { Point } from './sceneTypes';

/**
 * Viewport into a scene. For a scene the size of the screen it never moves;
 * larger scenes follow the hero and clamp at the edges. Offsets are whole
 * pixels so nothing is drawn at a half pixel.
 */
export class Camera {
  x = 0;
  y = 0;

  constructor(
    readonly viewWidth: number,
    readonly viewHeight: number,
    readonly worldWidth: number,
    readonly worldHeight: number,
  ) {}

  /** Centre on `target`, clamped to the world. */
  follow(target: Point): void {
    this.x = clampAxis(Math.round(target.x - this.viewWidth / 2), this.worldWidth, this.viewWidth);
    this.y = clampAxis(Math.round(target.y - this.viewHeight / 2), this.worldHeight, this.viewHeight);
  }

  screenToWorld(p: Point): Point {
    return { x: p.x + this.x, y: p.y + this.y };
  }

  worldToScreen(p: Point): Point {
    return { x: p.x - this.x, y: p.y - this.y };
  }
}

/** World smaller than the view: centre it (negative offset). Otherwise clamp. */
function clampAxis(v: number, world: number, view: number): number {
  if (world <= view) return Math.floor((world - view) / 2);
  return Math.max(0, Math.min(v, world - view));
}
