/** Fraction of the way to the target the camera moves per 60 fps frame. */
export const CAMERA_LERP = 0.15;

/**
 * Camera over a baked background: eases towards a point (CAMERA_LERP per
 * frame at 60 fps, frame-rate independent), clamped to the image; drawn at
 * whole logical pixels. An image smaller than the view is centred.
 */
export class FollowCamera {
  private fx = 0;
  private fy = 0;

  constructor(
    readonly viewW: number,
    readonly viewH: number,
    readonly imageW: number,
    readonly imageH: number,
  ) {}

  /** Top-left of the view, whole pixels. */
  get x(): number {
    return Math.round(this.fx);
  }

  get y(): number {
    return Math.round(this.fy);
  }

  /** Clamped top-left that centres `(cx, cy)`. */
  targetFor(cx: number, cy: number): { x: number; y: number } {
    return { x: clampAxis(cx - this.viewW / 2, this.imageW, this.viewW), y: clampAxis(cy - this.viewH / 2, this.imageH, this.viewH) };
  }

  /** Jump straight to `(cx, cy)` (arriving through a door). */
  snap(cx: number, cy: number): void {
    const t = this.targetFor(cx, cy);
    this.fx = t.x;
    this.fy = t.y;
  }

  follow(cx: number, cy: number, dt: number): void {
    const t = this.targetFor(cx, cy);
    const k = 1 - Math.pow(1 - CAMERA_LERP, dt * 60);
    this.fx += (t.x - this.fx) * k;
    this.fy += (t.y - this.fy) * k;
    // Settle instead of creeping sub-pixel forever.
    if (Math.abs(t.x - this.fx) < 0.05) this.fx = t.x;
    if (Math.abs(t.y - this.fy) < 0.05) this.fy = t.y;
  }
}

function clampAxis(v: number, image: number, view: number): number {
  if (image <= view) return Math.floor((image - view) / 2);
  return Math.max(0, Math.min(v, image - view));
}
