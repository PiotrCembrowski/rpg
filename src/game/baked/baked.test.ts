import { describe, expect, it } from 'vitest';
import { CAMERA_LERP, FollowCamera } from './bakedCamera';
import { BAKED_SCENES } from './bakedRegistry';
import type { BakedLight } from './bakedTypes';
import { decodeDepthRg, maskShadow, maskSprite, SHADOW_ALPHA, SHADOW_H, SHADOW_W, spriteTopLeft, type DepthMap, type Pixels } from './depthMask';
import { isWarm, LightIndex, lightTint, TINT_MAX, TINT_MIN } from './lighting';
import { parseBakedScene } from './parseBaked';
import { inRect, moveCircle, nearestFree, project, screenToWorldDir, WalkGrid } from './world';

const close = (a: { x: number; y: number }, b: { x: number; y: number }) => {
  expect(a.x).toBeCloseTo(b.x, 6);
  expect(a.y).toBeCloseTo(b.y, 6);
};

describe('projection and input', () => {
  it('projects world points onto the background (sx = x − y + ox, sy = (x + y)/2 − z + oy)', () => {
    const town = BAKED_SCENES.get('ashford')!;
    expect(project(town.projection, 0, 0, 0)).toEqual({ sx: 2174, sy: -1071 });
    expect(project(town.projection, 1879, 2473, 6)).toEqual({ sx: 1580, sy: 1099 });
    // One unit along x: one pixel right, half a pixel down; z lifts straight up.
    expect(project(town.projection, 11, 10, 2).sx - project(town.projection, 10, 10, 2).sx).toBe(1);
    expect(project(town.projection, 10, 10, 5).sy - project(town.projection, 10, 10, 2).sy).toBe(-3);
  });

  it('maps held screen directions to world directions', () => {
    const r = Math.SQRT1_2;
    close(screenToWorldDir(0, -1)!, { x: -r, y: -r });
    close(screenToWorldDir(1, 0)!, { x: r, y: -r });
    close(screenToWorldDir(0, 1)!, { x: r, y: r });
    close(screenToWorldDir(-1, 0)!, { x: -r, y: r });
    // Diagonals combine and stay unit length: up-right is straight along −y.
    close(screenToWorldDir(1, -1)!, { x: 0, y: -1 });
    close(screenToWorldDir(-1, 1)!, { x: 0, y: 1 });
    expect(screenToWorldDir(0, 0)).toBeNull();
    // A half-pushed stick walks slower.
    expect(Math.hypot(...Object.values(screenToWorldDir(0.5, 0)!))).toBeCloseTo(0.5);
  });
});

/** 10×10 grid of 8-unit cells, open except a wall along column 5 (x 40–48). */
function wallGrid(): WalkGrid {
  const walk = new Uint8Array(100).fill(255);
  const floor = new Uint8Array(100).fill(6);
  for (let r = 0; r < 10; r++) walk[r * 10 + 5] = 0;
  floor[2 * 10 + 2] = 14;
  return WalkGrid.fromBytes(10, 10, 8, walk, floor);
}

describe('walk grid', () => {
  it('reads cells, floors, and treats outside the grid as blocked', () => {
    const g = wallGrid();
    expect(g.walkableAt(10, 10)).toBe(true);
    expect(g.walkableAt(44, 10)).toBe(false);
    expect(g.walkableAt(-1, 10)).toBe(false);
    expect(g.walkableAt(10, 80)).toBe(false);
    expect(g.floorAt(20, 20)).toBe(14);
    expect(g.floorAt(10, 10)).toBe(6);
  });

  it('keeps a radius-6 body off walls', () => {
    const g = wallGrid();
    // The wall starts at x = 40: a body at 34 touches it, at 34.5 overlaps.
    expect(g.circleFree(34.5, 40, 6)).toBe(false);
    expect(g.circleFree(34, 40, 6)).toBe(true);
    expect(g.circleFree(6, 40, 6)).toBe(true);
    expect(g.circleFree(5, 40, 6)).toBe(false);
  });

  it('slides along a wall instead of stopping', () => {
    const g = wallGrid();
    const p = moveCircle(g, { x: 33, y: 40 }, 2, 2);
    expect(p.y).toBe(42);
    expect(p.x).toBeLessThanOrEqual(34);
    expect(g.circleFree(p.x, p.y, 6)).toBe(true);
    // Straight into the wall: stops at it.
    let q = { x: 20, y: 40 };
    for (let i = 0; i < 40; i++) q = moveCircle(g, q, 1.4, 0);
    expect(q.x).toBeGreaterThan(33);
    expect(q.x).toBeLessThanOrEqual(34);
  });

  it('NPCs block, but a body already overlapping one can walk away', () => {
    const g = wallGrid();
    const npc = { x: 20, y: 40 };
    expect(moveCircle(g, { x: 8, y: 40 }, 1, 0, 6, [npc])).toEqual({ x: 8, y: 40 });
    expect(moveCircle(g, { x: 15, y: 40 }, -1, 0, 6, [npc])).toEqual({ x: 14, y: 40 });
  });

  it('finds the nearest free spot for a spawn on a wall', () => {
    const g = wallGrid();
    const p = nearestFree(g, { x: 44, y: 40, z: 6 });
    expect(g.circleFree(p.x, p.y, 6)).toBe(true);
    expect(Math.abs(p.x - 44)).toBeLessThanOrEqual(12);
  });

  it('exit rects include their edges', () => {
    expect(inRect([0, 0, 10, 10], { x: 10, y: 0 })).toBe(true);
    expect(inRect([0, 0, 10, 10], { x: 10.1, y: 5 })).toBe(false);
  });
});

describe('camera', () => {
  it('eases 15 % of the way per 60 fps frame, at whole pixels, clamped to the image', () => {
    const cam = new FollowCamera(640, 360, 4290, 2517);
    cam.snap(1000, 1000);
    expect([cam.x, cam.y]).toEqual([680, 820]);
    cam.follow(1100, 1000, 1 / 60);
    expect(cam.x).toBe(Math.round(680 + 100 * CAMERA_LERP));
    for (let i = 0; i < 600; i++) cam.follow(1100, 1000, 1 / 60);
    expect(cam.x).toBe(780);
    cam.snap(0, 0);
    expect([cam.x, cam.y]).toEqual([0, 0]);
    cam.snap(99999, 99999);
    expect([cam.x, cam.y]).toEqual([4290 - 640, 2517 - 360]);
  });

  it('is frame-rate independent', () => {
    const a = new FollowCamera(640, 360, 4000, 4000);
    const b = new FollowCamera(640, 360, 4000, 4000);
    a.snap(1000, 1000);
    b.snap(1000, 1000);
    for (let i = 0; i < 30; i++) a.follow(1300, 1000, 1 / 60);
    for (let i = 0; i < 15; i++) b.follow(1300, 1000, 1 / 30);
    expect(Math.abs(a.x - b.x)).toBeLessThanOrEqual(1);
  });

  it('centres a room narrower than the view', () => {
    const cam = new FollowCamera(640, 360, 512, 424);
    cam.snap(100, 100);
    expect(cam.x).toBe(-64);
    expect(cam.y).toBe(0);
  });
});

describe('light tint', () => {
  const lamp: BakedLight = { x: 100, y: 100, z: 40, color: [2.4, 1.3, 0.55], radius: 200 };

  it('is ambient·1.2·1.8 far from any light, clamped to 0.25–1.35', () => {
    const idx = new LightIndex([lamp]);
    const t = lightTint([0.2, 0.25, 0.35], idx, 2000, 2000, 0);
    expect(t[0]).toBeCloseTo(0.432);
    expect(t[2]).toBeCloseTo(0.756);
    expect(lightTint([0, 0, 0], idx, 2000, 2000, 0)).toEqual([TINT_MIN, TINT_MIN, TINT_MIN]);
  });

  it('follows the handoff formula near a light, measured to the chest (z + 40)', () => {
    const idx = new LightIndex([lamp]);
    const amb = [0.2, 0.25, 0.35] as const;
    const t = lightTint(amb, idx, 160, 100, 0);
    const d = 60;
    const f = 1 - d / 200;
    const q = d / 100;
    const k = ((f * Math.sqrt(f)) / (1 + q * q)) * 0.9;
    expect(t[2]).toBeCloseTo(Math.min(TINT_MAX, (amb[2] * 1.2 + 0.55 * k) * 1.8));
    expect(t[0]).toBe(TINT_MAX);
    expect(lightTint(amb, idx, 160, 100, 0, () => 0)).toEqual(lightTint(amb, new LightIndex([]), 160, 100, 0));
  });

  it('the grid lookup finds exactly the lights in reach', () => {
    const lights: BakedLight[] = Array.from({ length: 70 }, (_, i) => ({ x: (i % 10) * 450, y: Math.floor(i / 10) * 600, z: 50, color: [1, 0.8, 0.5], radius: 160 + (i % 3) * 60 }));
    const idx = new LightIndex(lights);
    for (const [x, y] of [[10, 10], [900, 1200], [3000, 2950], [4100, 4000]] as const) {
      const near = new Set(idx.near(x, y));
      lights.forEach((l, i) => {
        if (Math.hypot(x - l.x, y - l.y) < l.radius) expect(near.has(i), `${x},${y} light ${i}`).toBe(true);
      });
      expect(near.size).toBeLessThan(20);
    }
  });

  it('warm lights (r > g > b) flicker, moonlight does not', () => {
    expect(isWarm(lamp)).toBe(true);
    expect(isWarm({ ...lamp, color: [0.56, 0.63, 0.77] })).toBe(false);
  });
});

/** Depth map w×h filled with `v`. */
function flatDepth(w: number, h: number, v: number): DepthMap {
  return { width: w, height: h, data: new Uint16Array(w * h).fill(v) };
}

function solidSprite(w: number, h: number): Pixels {
  const data = new Uint8ClampedArray(w * h * 4);
  for (let i = 0; i < w * h; i++) data.set([200, 100, 50, 255], i * 4);
  return { width: w, height: h, data };
}

describe('depth-tested sprites', () => {
  it('decodes R*256 + G', () => {
    const out = new Uint16Array(2);
    decodeDepthRg(new Uint8ClampedArray([1, 2, 9, 255, 255, 255, 0, 255]), out);
    expect([...out]).toEqual([258, 65535]);
  });

  it('places the feet 4 px above the bottom row, centred', () => {
    expect(spriteTopLeft(100, 200, 29, 62)).toEqual({ left: 86, top: 142 });
    // Halves round to even, like the reference renderer: 250 − 13.5 → 236.
    expect(spriteTopLeft(250, 235, 27, 60).left).toBe(236);
    expect(spriteTopLeft(251, 235.5, 27, 60)).toEqual({ left: 238, top: 180 });
  });

  it('hides exactly the pixels behind a nearer surface (sceneDepth > spriteDepth + 2)', () => {
    const sprite = solidSprite(4, 10);
    const depth = flatDepth(20, 20, 0);
    // A wall nearer than the sprite covers columns 2–3 of rows 5–9 on screen.
    const base = 1000;
    const fsy = 15;
    for (let y = 5; y < 20; y++) for (let x = 2; x < 4; x++) depth.data[y * 20 + x] = base + (fsy - y) + 3;
    // ...and a far wall (equal depth + 2) behind columns 0–1: still drawn.
    for (let y = 5; y < 20; y++) for (let x = 0; x < 2; x++) depth.data[y * 20 + x] = base + (fsy - y) + 2;
    const out = new Uint8ClampedArray(4 * 10 * 4);
    maskSprite(sprite, depth, 0, 5, fsy, base, [1, 1, 1], out);
    const alpha = (i: number, j: number) => out[(j * 4 + i) * 4 + 3];
    expect(alpha(0, 0)).toBe(255);
    expect(alpha(1, 9)).toBe(255);
    expect(alpha(2, 0)).toBe(0);
    expect(alpha(3, 9)).toBe(0);
  });

  it('tints RGB, keeps alpha, and mirrors when flipped', () => {
    const sprite = solidSprite(2, 1);
    sprite.data.set([10, 20, 30, 255], 4);
    const out = new Uint8ClampedArray(8);
    maskSprite(sprite, flatDepth(4, 4, 0), 0, 0, 0, 0, [0.5, 1, 1.35], out, true);
    // Uint8ClampedArray rounds half to even: 30 × 1.35 = 40.5 → 40.
    expect([...out.slice(0, 4)]).toEqual([5, 20, 40, 255]);
    expect([...out.slice(4, 8)]).toEqual([100, 100, 68, 255]);
  });

  it('keeps sprite pixels that fall off the background', () => {
    const out = new Uint8ClampedArray(4 * 4 * 4);
    maskSprite(solidSprite(4, 4), flatDepth(4, 4, 65535), -2, -2, 0, 0, [1, 1, 1], out);
    expect(out[3]).toBe(255);
    expect(out[(3 * 4 + 3) * 4 + 3]).toBe(0);
  });

  it('draws a 25×7 contact shadow on open ground, not over a wall in front', () => {
    const depth = flatDepth(100, 100, 0);
    const out = new Uint8ClampedArray(SHADOW_W * SHADOW_H * 4);
    maskShadow(depth, 50, 50, 500, out);
    const a = (i: number, j: number) => out[((j + 3) * SHADOW_W + (i + 12)) * 4 + 3];
    expect(a(0, 0)).toBe(SHADOW_ALPHA);
    expect(a(-12, 0)).toBe(SHADOW_ALPHA);
    expect(a(-12, -3)).toBe(0);
    // Ground under the feet (depth rising 2 per row) shows the shadow; a post in front hides it.
    for (let y = 40; y < 60; y++) for (let x = 0; x < 100; x++) depth.data[y * 100 + x] = 500 + 2 * (y - 50);
    for (let y = 40; y < 60; y++) depth.data[y * 100 + 55] = 900;
    maskShadow(depth, 50, 50, 500, out);
    expect(a(0, 2)).toBe(SHADOW_ALPHA);
    expect(a(5, 0)).toBe(0);
    expect(SHADOW_ALPHA / 255).toBeCloseTo(0.4, 2);
  });
});

describe('scene.json', () => {
  it('parses every baked scene', () => {
    for (const d of BAKED_SCENES.values()) {
      expect(d.size.w).toBeGreaterThan(0);
      expect(d.lights.length).toBeGreaterThan(0);
      expect(d.walk.cell === 8 || d.walk.cell === 4).toBe(true);
    }
    expect(BAKED_SCENES.get('ashford')!.lights.length).toBe(70);
    expect(BAKED_SCENES.get('ashford')!.npcs.length).toBe(8);
  });

  it('reports every problem at once', () => {
    expect(() => parseBakedScene({ id: 'x', kind: 'cave', size: [1], exits: [{ id: 'a', rect: [5, 0, 1, 1] }] }, 'x.json')).toThrow(
      /kind[\s\S]*size[\s\S]*exits\[0\]\.rect[\s\S]*spawn/,
    );
  });
});
