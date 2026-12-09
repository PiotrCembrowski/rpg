/**
 * Scene-specific behaviour for the finished rooms (light touch: the real
 * puzzles come later). Numbers for lights come from the interior kit's
 * rooms2.py (the light it placed when baking the room).
 */
import type { RoomEffect } from '../exploration/roomHost';
import { pixels, type Layer, type LoadedScene } from '../exploration/sceneRegistry';
import type { GameState } from './GameState';
import { FLAGS } from './lockConfig';

/** A light as the kit bakes it: ellipse r × 0.6r, strength × (1 - d)^1.3. */
export interface BakedLight {
  readonly x: number;
  readonly y: number;
  readonly r: number;
  readonly strength: number;
}

export function bakedLightWeight(l: BakedLight, x: number, y: number): number {
  const d = Math.hypot((x - l.x) / l.r, (y - l.y) / (l.r * 0.6));
  return d >= 1 ? 0 : l.strength * Math.pow(1 - d, 1.3);
}

/** Room config: G5 dancers, G7 green light, G18 chapel light. */
export const ROOM_BEHAVIOURS = {
  ballroom: {
    node: 'G5',
    /** Cut-outs of the ten dancers. */
    dancerPrefix: 'figure_',
    /** Seconds per bob frame. */
    bobInterval: 0.5,
  },
  library: {
    node: 'G7',
    /** The cool light leaking from the secret bookcase (kit: P(1.0, 5.9, 10), r 60, 0.35). */
    greenLight: { x: 242, y: 185, r: 60, strength: 0.35 },
    /** ±10 % at the light's centre. */
    amount: 0.1,
    period: 3,
  },
  chapel: {
    node: 'G18',
    /** The red light over the nave (kit: P(6, 3, 30), r 150, 0.35, 'red'). */
    redLight: { x: 376, y: 188, r: 150, strength: 0.35 },
    /**
     * Kit tint vectors: what the red light added, and the candle-gold one that
     * replaces it. The kit's own 'warm' ([0.32, 0.1, -0.16]) is too close to
     * the red to read on screen, and pushing it harder turns the stone green;
     * this amber keeps the red share and the green, and takes blue away, so
     * even the near-white altar top turns gold rather than olive.
     */
    red: [0.4, -0.1, -0.1],
    warm: [0.45, -0.05, -0.45],
    /** How far to push past the exact swap (1 = exact) so the change reads on screen. */
    strength: 1.5,
  },
} as const;

/** G5: at midnight every dancer bobs 1 px up and back, every 0.5 s. */
export function ballroomDancers(state: GameState, enabled: boolean): RoomEffect {
  const cfg = ROOM_BEHAVIOURS.ballroom;
  let t = 0;
  return {
    update(dt) {
      t += dt;
    },
    propOffset(id) {
      if (!enabled || state.timeOfDay !== 'midnight' || !id.startsWith(cfg.dancerPrefix)) return null;
      return Math.floor(t / cfg.bobInterval) % 2 === 1 ? { x: 0, y: -1 } : null;
    },
  };
}

/** Brightness pulse of `amount` at a baked light, in a few cached steps. */
export function lightPulse(background: Layer, light: BakedLight, amount: number, period: number, active: () => boolean): RoomEffect {
  const STEPS = 4;
  const x0 = Math.max(0, Math.floor(light.x - light.r));
  const y0 = Math.max(0, Math.floor(light.y - light.r * 0.6));
  const x1 = Math.min(background.width, Math.ceil(light.x + light.r));
  const y1 = Math.min(background.height, Math.ceil(light.y + light.r * 0.6));
  const w = x1 - x0;
  const h = y1 - y0;
  const cache = new Map<number, HTMLCanvasElement>();
  let src: Uint8ClampedArray | null = null;
  let t = 0;
  const step = () => Math.round(Math.sin((t / period) * Math.PI * 2) * STEPS);
  const canvasFor = (k: number): HTMLCanvasElement => {
    let c = cache.get(k);
    if (c) return c;
    if (!src) {
      const all = pixels(background);
      src = new Uint8ClampedArray(w * h * 4);
      for (let y = 0; y < h; y++) src.set(all.subarray(((y0 + y) * background.width + x0) * 4, ((y0 + y) * background.width + x1) * 4), y * w * 4);
    }
    c = document.createElement('canvas');
    c.width = w;
    c.height = h;
    const ctx = c.getContext('2d')!;
    const img = ctx.createImageData(w, h);
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const i = (y * w + x) * 4;
        const f = 1 + (k / STEPS) * amount * (bakedLightWeight(light, x0 + x, y0 + y) / light.strength);
        img.data[i] = Math.min(255, Math.round(src[i]! * f));
        img.data[i + 1] = Math.min(255, Math.round(src[i + 1]! * f));
        img.data[i + 2] = Math.min(255, Math.round(src[i + 2]! * f));
        img.data[i + 3] = 255;
      }
    }
    ctx.putImageData(img, 0, 0);
    cache.set(k, c);
    return c;
  };
  return {
    update(dt) {
      t += dt;
    },
    renderBackground(ctx) {
      const k = step();
      if (active() && k !== 0) ctx.drawImage(canvasFor(k), x0, y0);
    },
    lightScale(x, y) {
      if (!active()) return 1;
      return 1 + (step() / STEPS) * amount * (bakedLightWeight(light, x, y) / light.strength);
    },
  };
}

/** G7: the green light pulses while the secret stair is still shut. */
export function libraryGreenLight(scene: LoadedScene, state: GameState, enabled: boolean): RoomEffect {
  const cfg = ROOM_BEHAVIOURS.library;
  return lightPulse(scene.background, cfg.greenLight, cfg.amount, cfg.period, () => enabled && !state.hasFlag(FLAGS.organSolved));
}

/**
 * Per-channel factor that turns the chapel's baked red light into a warm one
 * at a pixel (1 outside the light).
 */
export function chapelWarmFactor(x: number, y: number): [number, number, number] {
  const cfg = ROOM_BEHAVIOURS.chapel;
  const v = bakedLightWeight(cfg.redLight, x, y);
  return [0, 1, 2].map((c) => {
    const exact = (1 + v * cfg.warm[c]!) / (1 + v * cfg.red[c]!);
    return 1 + (exact - 1) * cfg.strength;
  }) as [number, number, number];
}

/** G18 once reconsecrated: a multiply pass over the background and every prop cut-out. */
export function warmChapel(scene: LoadedScene): LoadedScene {
  const pass = (layer: Layer, ox: number, oy: number): HTMLCanvasElement => {
    const c = document.createElement('canvas');
    c.width = layer.width;
    c.height = layer.height;
    const ctx = c.getContext('2d')!;
    const img = new ImageData(new Uint8ClampedArray(pixels(layer)), layer.width, layer.height);
    for (let y = 0; y < c.height; y++) {
      for (let x = 0; x < c.width; x++) {
        const i = (y * c.width + x) * 4;
        if (img.data[i + 3] === 0) continue;
        const f = chapelWarmFactor(ox + x, oy + y);
        for (let ch = 0; ch < 3; ch++) img.data[i + ch] = Math.min(255, Math.round(img.data[i + ch]! * f[ch]!));
      }
    }
    ctx.putImageData(img, 0, 0);
    return c;
  };
  const props = new Map<string, Layer>();
  for (const p of scene.data.props) {
    const img = scene.props.get(p.id);
    if (img) props.set(p.id, pass(img, p.x, p.y));
  }
  return { ...scene, background: pass(scene.background, 0, 0), props };
}
