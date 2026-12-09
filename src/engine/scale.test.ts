import { describe, expect, it } from 'vitest';
import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from './constants';
import { computeViewport, fitIntegerScale, resolveScale } from './scale';

describe('fitIntegerScale (640×360 frame)', () => {
  it('uses a 640×360 logical frame', () => {
    expect([LOGICAL_WIDTH, LOGICAL_HEIGHT]).toEqual([640, 360]);
  });

  it.each([
    [1920, 1080, 3],
    [2560, 1440, 4],
    [3840, 2160, 6],
    [1366, 768, 2],
    [1280, 800, 2],
    [1280, 720, 2],
    [1279, 720, 1],
    [800, 600, 1],
    [640, 360, 1],
    [100, 100, 1],
    [1080, 1920, 1], // portrait: width-bound
    [2880, 1800, 4], // 1440×900 at 2× DPR
  ])('%i×%i → %i×', (w, h, expected) => {
    expect(fitIntegerScale(w, h)).toBe(expected);
  });

  it('always returns a whole number ≥ 1 that fits', () => {
    for (let w = 1; w < 4000; w += 37) {
      for (let h = 1; h < 2400; h += 53) {
        const s = fitIntegerScale(w, h);
        expect(Number.isInteger(s)).toBe(true);
        expect(s).toBeGreaterThanOrEqual(1);
        if (s > 1) {
          expect(640 * s).toBeLessThanOrEqual(w);
          expect(360 * s).toBeLessThanOrEqual(h);
        }
      }
    }
  });

  it('ignores float noise from DPR maths', () => {
    expect(fitIntegerScale(1919.9999999, 1080)).toBe(3);
  });

  it('can still fit other frame sizes (the 320×180 title art)', () => {
    expect(fitIntegerScale(1920, 1080, 320, 180)).toBe(6);
  });

  it('handles degenerate sizes', () => {
    expect(fitIntegerScale(0, 0)).toBe(1);
    expect(fitIntegerScale(Number.NaN, 1080)).toBe(1);
  });
});

describe('resolveScale', () => {
  it('auto uses the largest fit', () => {
    expect(resolveScale('auto', 1920, 1080)).toBe(3);
    expect(resolveScale('auto', 2560, 1440)).toBe(4);
  });

  it('uses a fixed choice when it fits', () => {
    expect(resolveScale(2, 1920, 1080)).toBe(2);
  });

  it('clamps a fixed choice that would overflow', () => {
    expect(resolveScale(6, 1920, 1080)).toBe(3);
  });
});

describe('computeViewport', () => {
  it('fills 1080p exactly at 3×', () => {
    expect(computeViewport(1920, 1080, 3)).toEqual({ scale: 3, x: 0, y: 0, width: 1920, height: 1080 });
  });

  it('centres and letterboxes on whole pixels', () => {
    expect(computeViewport(1366, 768, 2)).toEqual({ scale: 2, x: 43, y: 24, width: 1280, height: 720 });
  });

  it('floors odd remainders', () => {
    expect(computeViewport(1281, 721, 2)).toMatchObject({ x: 0, y: 0 });
  });
});
