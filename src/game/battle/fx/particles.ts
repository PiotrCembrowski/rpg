/**
 * Pixel particles for the battle stage: sparks, dust, embers, motes, frost,
 * water and the dust of the dissolving dead. Positions are in stage pixels
 * and drawn snapped to the grid; glowing ones are added with "lighter".
 */

export interface Particle {
  x: number;
  y: number;
  vx: number;
  vy: number;
  /** Acceleration (gravity is +ay). */
  ax: number;
  ay: number;
  /** Fraction of velocity kept per second (1 = none lost). */
  drag: number;
  life: number;
  readonly max: number;
  /** Colour by age: the list is walked from first to last. */
  readonly colors: readonly string[];
  /** Square size in pixels. */
  readonly size: number;
  /** Draw a trail back along the velocity (sparks, rain). */
  readonly streak: number;
  /** Added light (glows over what is below). */
  readonly glow: boolean;
  /** In front of the fighters, or behind them. */
  readonly front: boolean;
  /** Seconds before it appears. */
  delay: number;
  /** Ground height: bounces off it, if set. */
  readonly floor: number | null;
  /** Blink out over its last third instead of vanishing at once. */
  readonly flicker: boolean;
}

export type ParticleInit = Partial<Omit<Particle, 'colors' | 'max'>> & { readonly x: number; readonly y: number; readonly colors: readonly string[]; readonly life: number };

export class Particles {
  readonly list: Particle[] = [];

  constructor(private readonly limit = 900) {}

  add(p: ParticleInit): void {
    if (this.list.length >= this.limit) this.list.shift();
    this.list.push({
      vx: 0,
      vy: 0,
      ax: 0,
      ay: 0,
      drag: 1,
      size: 1,
      streak: 0,
      glow: false,
      front: true,
      delay: 0,
      floor: null,
      flicker: true,
      ...p,
      max: p.life,
    });
  }

  /** `n` particles flung out from (x, y) between angles a0..a1 (radians, 0 = right, -π/2 = up). */
  burst(n: number, x: number, y: number, o: { speed: [number, number]; angle?: [number, number]; life: [number, number]; rng?: () => number } & Omit<ParticleInit, 'x' | 'y' | 'life'>): void {
    const { speed, angle, life, rng = Math.random, ...rest } = o;
    const [a0, a1] = angle ?? [0, Math.PI * 2];
    for (let i = 0; i < n; i++) {
      const a = a0 + (a1 - a0) * rng();
      const s = speed[0] + (speed[1] - speed[0]) * rng();
      this.add({ ...rest, x, y, vx: Math.cos(a) * s, vy: Math.sin(a) * s, life: life[0] + (life[1] - life[0]) * rng() });
    }
  }

  update(dt: number): void {
    for (let i = this.list.length - 1; i >= 0; i--) {
      const p = this.list[i]!;
      if (p.delay > 0) {
        p.delay -= dt;
        continue;
      }
      p.life -= dt;
      if (p.life <= 0) {
        this.list.splice(i, 1);
        continue;
      }
      p.vx += p.ax * dt;
      p.vy += p.ay * dt;
      if (p.drag !== 1) {
        const k = Math.pow(p.drag, dt);
        p.vx *= k;
        p.vy *= k;
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      if (p.floor !== null && p.y > p.floor) {
        p.y = p.floor;
        p.vy *= -0.35;
        p.vx *= 0.6;
      }
    }
  }

  draw(ctx: CanvasRenderingContext2D, front: boolean): void {
    let glow = false;
    for (const p of this.list) {
      if (p.front !== front || p.delay > 0) continue;
      const age = 1 - p.life / p.max;
      if (p.flicker && age > 0.66 && Math.floor(p.life * 30) % 2 === 0) continue;
      if (p.glow !== glow) {
        ctx.globalCompositeOperation = p.glow ? 'lighter' : 'source-over';
        glow = p.glow;
      }
      ctx.fillStyle = p.colors[Math.min(p.colors.length - 1, Math.floor(age * p.colors.length))]!;
      const x = Math.round(p.x - p.size / 2);
      const y = Math.round(p.y - p.size / 2);
      ctx.fillRect(x, y, p.size, p.size);
      if (p.streak > 0) {
        const sp = Math.hypot(p.vx, p.vy) || 1;
        const n = Math.min(6, Math.round(p.streak * sp * 0.02));
        for (let k = 1; k <= n; k++) ctx.fillRect(Math.round(p.x - (p.vx / sp) * k), Math.round(p.y - (p.vy / sp) * k), 1, 1);
      }
    }
    ctx.globalCompositeOperation = 'source-over';
  }

  clear(): void {
    this.list.length = 0;
  }
}
