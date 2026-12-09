import type { Rect } from './geometry';

export interface Size {
  readonly w: number;
  readonly h: number;
}

export const EXAMINE_MARGIN = 4;
export const EXAMINE_GAP = 4;

/**
 * Where to put the examine box for a hotspot (all logical pixels): centred
 * above the hotspot's top edge, then clamped so the whole box stays on
 * screen. Near the top it slides down over the hotspot rather than flipping
 * below it, where it would cover the hero standing at the interact point.
 */
export function placeExamineBox(anchor: Rect, box: Size, screen: Size, margin = EXAMINE_MARGIN): { x: number; y: number } {
  let x = Math.round(anchor.x + anchor.w / 2 - box.w / 2);
  let y = Math.round(anchor.y - EXAMINE_GAP - box.h);
  x = clamp(x, margin, screen.w - margin - box.w);
  y = clamp(y, margin, screen.h - margin - box.h);
  return { x, y };
}

function clamp(v: number, lo: number, hi: number): number {
  // Box larger than the screen: pin to the top/left margin.
  return hi < lo ? lo : Math.max(lo, Math.min(hi, v));
}
