import { describe, expect, it } from 'vitest';
import { ASH_COLORS, AmbientParticles, EMBER_COLORS } from './ambient';

function recordingCtx() {
  const rects: Array<[number, number, number, number, string]> = [];
  const ctx = {
    fillStyle: '',
    fillRect(x: number, y: number, w: number, h: number) {
      rects.push([x, y, w, h, String(this.fillStyle)]);
    },
  };
  return { ctx: ctx as unknown as CanvasRenderingContext2D, rects };
}

describe('AmbientParticles', () => {
  it('creates 40–60 ash and a few embers in the palette', () => {
    const a = new AmbientParticles();
    const ash = a.particles.filter((p) => (ASH_COLORS as readonly string[]).includes(p.color));
    const embers = a.particles.filter((p) => (EMBER_COLORS as readonly string[]).includes(p.color));
    expect(ash.length).toBeGreaterThanOrEqual(40);
    expect(ash.length).toBeLessThanOrEqual(60);
    expect(embers.length).toBeGreaterThan(0);
    expect(embers.length).toBeLessThanOrEqual(8);
    expect(ash.every((p) => p.vx < 0 && p.vy > 0)).toBe(true); // down-left
    expect(embers.every((p) => p.vy < 0)).toBe(true); // up
  });

  it('draws single pixels at whole coordinates inside the frame, even after wrapping', () => {
    const a = new AmbientParticles();
    for (let i = 0; i < 500; i++) a.update(0.37);
    const { ctx, rects } = recordingCtx();
    a.render(ctx);
    for (const [x, y, w, h] of rects) {
      expect(Number.isInteger(x) && Number.isInteger(y)).toBe(true);
      expect([w, h]).toEqual([1, 1]);
      expect(x).toBeGreaterThanOrEqual(0);
      expect(x).toBeLessThan(320);
      expect(y).toBeGreaterThanOrEqual(0);
      expect(y).toBeLessThan(180);
    }
  });

  it('is deterministic for a seed', () => {
    const a = new AmbientParticles({ seed: 7 });
    const b = new AmbientParticles({ seed: 7 });
    expect(a.particles).toEqual(b.particles);
  });
});
