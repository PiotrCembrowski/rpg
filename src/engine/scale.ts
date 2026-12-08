import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from './constants';

/** Explicit pixel scales the player may pick in Options; 'auto' = largest that fits. */
export const PIXEL_SCALE_CHOICES = [2, 3, 4, 5, 6] as const;
export type FixedPixelScale = (typeof PIXEL_SCALE_CHOICES)[number];
export type PixelScaleSetting = 'auto' | FixedPixelScale;

/**
 * Largest whole-number scale at which the logical frame fits inside the
 * available area (in device pixels). Never below 1, never fractional.
 */
export function fitIntegerScale(
  availableWidth: number,
  availableHeight: number,
  logicalWidth = LOGICAL_WIDTH,
  logicalHeight = LOGICAL_HEIGHT,
): number {
  if (!(availableWidth > 0) || !(availableHeight > 0)) return 1;
  // Round tiny float noise (e.g. 1919.9999 from DPR maths) before flooring.
  const sx = Math.floor(Math.round((availableWidth / logicalWidth) * 1e6) / 1e6);
  const sy = Math.floor(Math.round((availableHeight / logicalHeight) * 1e6) / 1e6);
  return Math.max(1, Math.min(sx, sy));
}

/**
 * Scale actually used: 'auto' picks the largest fit; a fixed choice is used
 * as-is unless it would overflow the window, in which case it is clamped down
 * to the largest fit (the image is never cropped or stretched).
 */
export function resolveScale(
  setting: PixelScaleSetting,
  availableWidth: number,
  availableHeight: number,
): number {
  const fit = fitIntegerScale(availableWidth, availableHeight);
  return setting === 'auto' ? fit : Math.max(1, Math.min(setting, fit));
}

export interface Viewport {
  scale: number;
  /** Top-left of the scaled frame inside the available area, whole device pixels. */
  x: number;
  y: number;
  width: number;
  height: number;
}

/** Centre the scaled frame; the remainder is letterbox. */
export function computeViewport(
  availableWidth: number,
  availableHeight: number,
  scale: number,
): Viewport {
  const width = LOGICAL_WIDTH * scale;
  const height = LOGICAL_HEIGHT * scale;
  return {
    scale,
    width,
    height,
    x: Math.max(0, Math.floor((availableWidth - width) / 2)),
    y: Math.max(0, Math.floor((availableHeight - height) / 2)),
  };
}
