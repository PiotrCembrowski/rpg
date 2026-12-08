import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from '../../engine/constants';

export const ASH_COLORS = ['#4A4641', '#5E5A55'] as const;
export const EMBER_COLORS = ['#D9694F', '#B5473A'] as const;

export interface Particle {
  x: number;
  y: number;
  /** Logical pixels per second. */
  vx: number;
  vy: number;
  color: string;
}

export interface AmbientOptions {
  ashCount?: number;
  emberCount?: number;
  seed?: number;
  width?: number;
  height?: number;
}

/** Small deterministic PRNG (mulberry32) so the scene is reproducible. */
export function createRng(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/**
 * Ash drifting slowly down-left and a few embers rising, wrapping around the
 * frame. Positions are tracked with sub-pixel precision but always drawn at
 * whole logical pixels.
 */
export class AmbientParticles {
  readonly particles: Particle[] = [];
  private readonly width: number;
  private readonly height: number;
  private readonly rng: () => number;

  constructor(opts: AmbientOptions = {}) {
    this.width = opts.width ?? LOGICAL_WIDTH;
    this.height = opts.height ?? LOGICAL_HEIGHT;
    this.rng = createRng(opts.seed ?? 0xa5e);
    const r = this.rng;
    const pick = <T>(arr: readonly T[]): T => arr[Math.floor(r() * arr.length)] as T;
    for (let i = 0; i < (opts.ashCount ?? 50); i++) {
      this.particles.push({
        x: r() * this.width,
        y: r() * this.height,
        vx: -(1.5 + r() * 3),
        vy: 2 + r() * 4,
        color: pick(ASH_COLORS),
      });
    }
    for (let i = 0; i < (opts.emberCount ?? 5); i++) {
      this.particles.push({
        x: r() * this.width,
        y: r() * this.height,
        vx: (r() - 0.5) * 2,
        vy: -(3 + r() * 5),
        color: pick(EMBER_COLORS),
      });
    }
  }

  update(dt: number): void {
    for (const p of this.particles) {
      p.x = wrap(p.x + p.vx * dt, this.width);
      p.y = wrap(p.y + p.vy * dt, this.height);
    }
  }

  render(ctx: CanvasRenderingContext2D): void {
    for (const p of this.particles) {
      ctx.fillStyle = p.color;
      ctx.fillRect(Math.floor(p.x), Math.floor(p.y), 1, 1);
    }
  }
}

function wrap(v: number, size: number): number {
  return ((v % size) + size) % size;
}
