import { describe, expect, it } from 'vitest';
import { computeViewport, fitIntegerScale, resolveScale } from './scale';

describe('fitIntegerScale', () => {
  it.each([
    [1920, 1080, 6],
    [2560, 1440, 8],
    [3840, 2160, 12],
    [1366, 768, 4],
    [1280, 800, 4],
    [1280, 720, 4],
    [1279, 720, 3],
    [800, 600, 2],
    [640, 360, 2],
    [320, 180, 1],
    [100, 100, 1],
    [1080, 1920, 3], // portrait: width-bound
  ])('%i×%i → %i×', (w, h, expected) => {
    expect(fitIntegerScale(w, h)).toBe(expected);
  });

  it('always returns a whole number ≥ 1', () => {
    for (let w = 1; w < 4000; w += 37) {
      for (let h = 1; h < 2400; h += 53) {
        const s = fitIntegerScale(w, h);
        expect(Number.isInteger(s)).toBe(true);
        expect(s).toBeGreaterThanOrEqual(1);
        if (s > 1) {
          expect(320 * s).toBeLessThanOrEqual(w);
          expect(180 * s).toBeLessThanOrEqual(h);
        }
      }
    }
  });

  it('ignores float noise from DPR maths', () => {
    expect(fitIntegerScale(1919.9999999, 1080)).toBe(6);
  });

  it('handles degenerate sizes', () => {
    expect(fitIntegerScale(0, 0)).toBe(1);
    expect(fitIntegerScale(Number.NaN, 1080)).toBe(1);
  });
});

describe('resolveScale', () => {
  it('auto uses the largest fit', () => {
    expect(resolveScale('auto', 1920, 1080)).toBe(6);
  });

  it('uses a fixed choice when it fits', () => {
    expect(resolveScale(3, 1920, 1080)).toBe(3);
  });

  it('clamps a fixed choice that would overflow', () => {
    expect(resolveScale(6, 1366, 768)).toBe(4);
  });
});

describe('computeViewport', () => {
  it('fills 1080p exactly at 6×', () => {
    expect(computeViewport(1920, 1080, 6)).toEqual({ scale: 6, x: 0, y: 0, width: 1920, height: 1080 });
  });

  it('centres and letterboxes on whole pixels', () => {
    const vp = computeViewport(1366, 768, 4);
    expect(vp).toEqual({ scale: 4, x: 43, y: 24, width: 1280, height: 720 });
  });

  it('floors odd remainders', () => {
    expect(computeViewport(1281, 721, 4)).toMatchObject({ x: 0, y: 0 });
  });
});
