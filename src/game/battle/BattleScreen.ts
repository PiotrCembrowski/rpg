import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from '../../engine/constants';
import type { InputAction } from '../../engine/input';
import type { GameContext } from '../GameContext';
import type { HeroId } from '../heroes/heroTypes';
import type { Overlay } from '../exploration/roomHost';
import { el } from '../ui/dom';
import { baseDamage, type Battle, type Command, type Fighter, type Outcome } from './battle';
import { bannerFor, easeBack, easeIn, easeInOut, easeOut, groupEvents, styleOf, Timeline, type Effect, type Step } from './choreo';
import type { DamageKind, EnemyId } from './combatants';
import { drawText, type TextStyle } from './fx/pixelFont';
import { Particles, type ParticleInit } from './fx/particles';
import { drawPosed, prepareFighter, type FighterArt, type Pose } from './fx/sprites';
import { CARD_Y, DIM, GOLD, GOLD_TOP, INK, TEXT, cardX, drawBanner, drawBar, drawBrackets, drawCard, drawIcon, drawMenu, drawTurnOrder, CARD_W, type BannerKind, type CardView, type MenuItem, type Portrait, type Rect } from './hud';
import { STAGE_H, STAGE_W, Stage, lightingAt, type LayerName, type StageDef } from './stage';

/** Opening: the map flashes, breaks into blocks and is wiped away (seconds). */
export const INTRO = 1.0;
/** The stage pans in, the dead take shape, the company runs in. */
export const REVEAL = 1.5;
export const OUTRO = 0.45;
/** How long a line of narration holds (confirm skips it). */
export const SAY_TIME = 1.2;

/** Feet points on the 320×180 stage: the dead on the left by group size, the company on the right. */
export const ENEMY_SPOTS: ReadonlyArray<ReadonlyArray<readonly [number, number]>> = [
  [],
  [[78, 134]],
  [[56, 128], [104, 140]],
  [[40, 126], [88, 140], [132, 128]],
];
export const HERO_SPOTS: Readonly<Record<HeroId, readonly [number, number]>> = {
  aldric: [190, 128],
  elira: [220, 140],
  malachai: [252, 126],
  garron: [282, 138],
};

const ACCENT: Readonly<Record<HeroId, string>> = { aldric: '#e0b85a', elira: '#7cc070', malachai: '#b090e0', garron: '#e0864e' };
/** Card portraits (the cutscene crops) and 16×16 head crops for the turn order. */
const PORTRAIT: Readonly<Record<HeroId, readonly [number, number]>> = { aldric: [8, 0], elira: [8, 4], malachai: [8, 0], garron: [8, 0] };
const HEAD: Readonly<Record<HeroId | EnemyId, readonly [number, number]>> = {
  aldric: [12, 2],
  elira: [12, 4],
  malachai: [12, 4],
  garron: [12, 3],
  drowned: [12, 4],
  skeleton: [12, 2],
  wraith: [12, 3],
};
const KIND_SFX: Readonly<Record<DamageKind, string>> = { slash: 'slash', pierce: 'pierce', blunt: 'blunt', holy: 'holy', cold: 'cold' };

type Phase = 'intro' | 'reveal' | 'playing' | 'command' | 'target' | 'result' | 'outro';

export interface BattleArt {
  readonly stage: StageDef;
  readonly layers: Readonly<Record<LayerName, HTMLImageElement>>;
  readonly enemies: ReadonlyMap<EnemyId, HTMLImageElement>;
}

/** A fighter on the stage: where it stands and how it is bent right now. */
interface Puppet {
  readonly f: Fighter;
  readonly art: FighterArt;
  readonly homeX: number;
  readonly homeY: number;
  readonly phase: number;
  ox: number;
  oy: number;
  /** Knockback, separate so it adds to a dash. */
  kx: number;
  lean: number;
  sink: number;
  flash: number;
  alpha: number;
  /** 1 = a black silhouette (before the reveal). */
  dark: number;
  /** Rows dissolved from the top (the dead crumbling to dust). */
  cut: number;
  dissolving: boolean;
  /** Heroes: 0 standing, 1 kneeling (down). */
  kneel: number;
  bury: number;
  /** Seconds left of leaving afterimages. */
  trail: number;
  ghostTimer: number;
  ghosts: Array<{ x: number; y: number; life: number; lean: number }>;
  /** HP as the bars show it; the white trail catches up after a beat. */
  shown: number;
  trailHp: number;
  trailWait: number;
  /** Seconds since last hurt (enemy bars show for a moment). */
  hurt: number;
  cardFlash: number;
  cardFlashColor: string;
  lift: number;
  running: number;
}

interface Floater {
  readonly text: string;
  readonly x: number;
  readonly y: number;
  t: number;
  readonly style: TextStyle;
  /** Small tags (WEAK, CRITICAL) sit above and do not bounce. */
  readonly tag: boolean;
  readonly delay: number;
}

interface Shot {
  readonly kind: 'arrow' | 'orb' | 'rain';
  readonly x0: number;
  readonly y0: number;
  readonly x1: number;
  readonly y1: number;
  readonly dur: number;
  /** Height of the arc at the middle. */
  readonly arc: number;
  t: number;
}

interface Vfx {
  readonly kind: 'arc' | 'cross' | 'pillar' | 'ring' | 'claws' | 'dome' | 'shield' | 'mote';
  readonly x: number;
  readonly y: number;
  readonly dur: number;
  readonly dir: number;
  readonly color: string;
  readonly size: number;
  t: number;
}

/**
 * The fight screen, laid over the exploration scene (which waits beneath,
 * hero and all, exactly where the fight began).
 *
 * The map flashes and breaks into blocks; the stage pans in, the dead take
 * shape on the left and the company runs in on the right. Each action is
 * staged: windups and dashes with afterimages, arrows and bolts of light,
 * hit-stop and screen shake, sparks by damage kind, bouncing numbers, the
 * dead crumbling to dust. The HUD (cards, command menu, turn order) is
 * drawn on the 640 grid; a hidden live region reads the narration out.
 */
export class BattleScreen implements Overlay {
  private phase: Phase = 'intro';
  private time = 0;
  private clock = 0;
  private steps: Step[] = [];
  private timeline: Timeline | null = null;
  /** Timelines that run beside the step (knockback, flashes) and do not hold it up. */
  private sideTimelines: Timeline[] = [];
  private stepText = '';
  private readonly puppets = new Map<string, Puppet>();
  private readonly stage: Stage;
  private readonly world: HTMLCanvasElement;
  private readonly wctx: CanvasRenderingContext2D;
  private readonly fx = new Particles(1200);
  private floaters: Floater[] = [];
  private shots: Shot[] = [];
  private vfx: Vfx[] = [];
  private cam = 0;
  private camTarget = 0;
  private shake = 0;
  private freeze = 0;
  private screenFlash = 0;
  private screenFlashColor = '#ffffff';
  private banner: { text: string; kind: BannerKind; t: number; life: number } | null = null;
  private dome = 0;
  private grey = 0;
  private menuIndex = 0;
  private menuAppear = 0;
  private menuRects: Rect[] = [];
  private targetIndex = 0;
  private pending: Command['kind'] | null = null;
  private outcome: Outcome | null = null;
  private logText = '';
  private resultTime = 0;
  private readonly motion: boolean;
  private readonly mosaic: HTMLCanvasElement;

  private readonly root: HTMLElement;
  private readonly live: HTMLElement;

  constructor(
    private readonly game: GameContext,
    private readonly battle: Battle,
    art: BattleArt,
    private readonly snapshot: HTMLCanvasElement | null,
    private readonly opening: string,
    private readonly onEnd: (outcome: Outcome, hp: Record<HeroId, number>) => void,
  ) {
    this.motion = game.ambientMotion;
    this.stage = new Stage(art.stage, art.layers, this.motion);
    this.world = document.createElement('canvas');
    this.world.width = STAGE_W;
    this.world.height = STAGE_H;
    this.wctx = this.world.getContext('2d')!;
    this.wctx.imageSmoothingEnabled = false;
    this.mosaic = document.createElement('canvas');

    battle.all.forEach((f, i) => {
      const [x, y] = this.spotOf(f);
      const src = this.source(f, art.enemies);
      this.puppets.set(f.key, {
        f,
        art: prepareFighter(src, lightingAt(art.stage, x)),
        homeX: x,
        homeY: y,
        phase: i * 1.7,
        ox: 0,
        oy: 0,
        kx: 0,
        lean: 0,
        sink: 0,
        flash: 0,
        alpha: 1,
        dark: f.side === 'enemy' ? 1 : 0,
        cut: 0,
        dissolving: false,
        kneel: f.hp > 0 ? 0 : 1,
        bury: 0,
        trail: 0,
        ghostTimer: 0,
        ghosts: [],
        shown: f.hp,
        trailHp: f.hp,
        trailWait: 0,
        hurt: 99,
        cardFlash: 0,
        cardFlashColor: '#ffffff',
        lift: 0,
        running: 0,
      });
    });

    this.root = el('div', { className: 'scene battle-screen', attrs: { role: 'dialog', 'aria-label': 'Battle' } });
    this.live = el('p', { className: 'sr-only', attrs: { 'aria-live': 'polite' } });
    this.root.append(this.live);
    this.root.addEventListener('pointerdown', (e) => this.onPointer(e));
    this.root.addEventListener('pointermove', (e) => this.onHover(e));
    this.root.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      this.onAction('back');
    });
    game.display.ui.append(this.root);

    if (!this.motion || !snapshot) this.startReveal();
    game.audio.sfx('battle_start');
    game.audio.playMusic('battle', 0.3);
  }

  /** For tests and the debug handle. */
  get state(): { phase: Phase; outcome: Outcome | null; log: string } {
    return { phase: this.phase, outcome: this.outcome, log: this.logText };
  }

  // ---- Layout ---------------------------------------------------------------

  private spotOf(f: Fighter): readonly [number, number] {
    if (f.hero) return HERO_SPOTS[f.hero];
    const i = this.battle.enemies.indexOf(f);
    const spots = ENEMY_SPOTS[Math.min(3, this.battle.enemies.length)]!;
    return spots[i % spots.length]!;
  }

  private source(f: Fighter, enemies: ReadonlyMap<EnemyId, HTMLImageElement>): { image: CanvasImageSource; sx: number; sy: number } {
    if (f.hero) {
      const frame = this.game.heroSprites.get(f.hero)!.animations.idle.frames[0]!;
      return { image: this.game.assets.heroSheet, sx: frame.x, sy: frame.y };
    }
    return { image: enemies.get(f.enemy!.id)!, sx: 0, sy: 0 };
  }

  private p(key: string): Puppet {
    return this.puppets.get(key)!;
  }

  /** Where a puppet's feet are now (stage pixels). */
  private at(p: Puppet): { x: number; y: number } {
    return { x: p.homeX + p.ox + p.kx, y: p.homeY + p.oy + this.idleFloat(p) };
  }

  private idleFloat(p: Puppet): number {
    if (p.f.enemy?.id !== 'wraith') return 0;
    return -4 + (this.motion ? Math.round(Math.sin(this.clock * 2 + p.phase) * 2) : 0);
  }

  /** Where an attacker stands to strike `target` (just in front of it). */
  private frontOf(target: Puppet, attacker: Puppet): { x: number; y: number } {
    const dir = attacker.f.side === 'party' ? 1 : -1;
    return { x: target.homeX + dir * 24, y: target.homeY + 1 };
  }

  /** Stage point → 640 grid. */
  private screenOf(x: number, y: number): { x: number; y: number } {
    return { x: (x - this.cam) * 2, y: y * 2 };
  }

  private portrait(key: HeroId): Portrait {
    const frame = this.game.heroSprites.get(key)!.animations.idle.frames[0]!;
    const [px, py] = PORTRAIT[key];
    return { image: this.game.assets.heroSheet, sx: frame.x + px, sy: frame.y + py, w: 24, h: 28 };
  }

  private head(f: Fighter): Portrait {
    const id = f.hero ?? f.enemy!.id;
    const [hx, hy] = HEAD[id];
    return { image: this.p(f.key).art.lit, sx: hx, sy: hy, w: 16, h: 16 };
  }

  // ---- Flow -----------------------------------------------------------------

  private startReveal(): void {
    this.phase = 'reveal';
    this.time = 0;
    this.cam = this.motion ? -16 : 0;
    this.camTarget = 0;
    const tl = new Timeline();
    for (const p of this.puppets.values()) {
      if (p.f.side === 'enemy') tl.tween(p, 'dark', 0, this.motion ? 0.45 : 0, this.motion ? 0.6 : 0.01, easeInOut);
      else if (this.motion && p.f.hp > 0) {
        const i = heroOrder(p.f.hero!);
        p.ox = 120 + i * 14;
        p.running = 1;
        tl.tween(p, 'ox', 0, 0.35 + i * 0.1, 0.55, easeOut);
        tl.at(0.9 + i * 0.1, () => (p.running = 0));
      }
    }
    tl.at(0.55, () => this.showBanner(this.opening, 'line', 2.4));
    this.timeline = tl;
  }

  update(dt: number): void {
    this.clock += dt;
    this.time += dt;
    this.stage.update(dt);
    this.menuAppear = this.phase === 'command' ? Math.min(1, this.menuAppear + dt * 6) : 0;

    if (this.phase === 'intro') {
      if (this.time >= INTRO) this.startReveal();
      return;
    }
    if (this.banner) {
      this.banner.t += dt;
      if (this.banner.t > this.banner.life) this.banner = null;
    }
    this.screenFlash = Math.max(0, this.screenFlash - dt * 3);
    this.shake = Math.max(0, this.shake - dt * 14);

    if (this.freeze > 0) {
      // Hit-stop: everything holds for a few frames.
      this.freeze -= dt;
      return;
    }
    // Holding confirm hurries the action along.
    const fast = this.phase === 'playing' && this.game.input.isActionHeld('confirm') ? 2 : 1;
    const sdt = dt * fast * (this.motion ? 1 : 1.6);
    this.timeline?.update(sdt);
    for (const tl of this.sideTimelines) tl.update(sdt);
    this.sideTimelines = this.sideTimelines.filter((tl) => !tl.done);
    this.fx.update(sdt);
    this.updatePuppets(sdt);
    for (const f of this.floaters) f.t += sdt;
    this.floaters = this.floaters.filter((f) => f.t < f.delay + 1.1);
    for (const s of this.shots) s.t += sdt;
    this.shots = this.shots.filter((s) => s.t < s.dur);
    for (const v of this.vfx) v.t += sdt;
    this.vfx = this.vfx.filter((v) => v.t < v.dur);
    this.cam += (this.camTarget - this.cam) * Math.min(1, dt * 3);
    this.dome += ((this.battle.line ? 1 : 0) - this.dome) * Math.min(1, dt * 5);
    if (this.outcome === 'defeat') this.grey = Math.min(1, this.grey + dt * 0.8);

    if (this.phase === 'reveal') {
      if (this.timeline?.done && this.time >= REVEAL) {
        this.timeline = null;
        this.runSteps([{ kind: 'say', text: this.opening }]);
      }
    } else if (this.phase === 'playing') {
      if (!this.timeline || this.timeline.done) this.nextStep();
    } else if (this.phase === 'result') {
      this.resultTime += dt;
    } else if (this.phase === 'outro' && this.time >= OUTRO) {
      this.phase = 'result'; // stops a second call while the session swaps scenes
      this.onEnd(this.outcome ?? 'fled', this.battle.partyHp());
    }
  }

  private updatePuppets(dt: number): void {
    for (const p of this.puppets.values()) {
      if (p.trail > 0) {
        p.trail -= dt;
        p.ghostTimer -= dt;
        if (p.ghostTimer <= 0) {
          p.ghostTimer = 0.035;
          const a = this.at(p);
          p.ghosts.push({ x: a.x, y: a.y, life: 0.22, lean: p.lean });
        }
      }
      for (const g of p.ghosts) g.life -= dt;
      p.ghosts = p.ghosts.filter((g) => g.life > 0);
      p.hurt += dt;
      p.cardFlash = Math.max(0, p.cardFlash - dt * 3);
      const target = this.battle.current === p.f && (this.phase === 'command' || this.phase === 'target') ? 1 : 0;
      p.lift += (target - p.lift) * Math.min(1, dt * 12);
      // HP bars: the number drops at once, the white trail follows.
      p.shown += (p.f.hp - p.shown) * Math.min(1, dt * 14);
      if (Math.abs(p.f.hp - p.shown) < 0.05) p.shown = p.f.hp;
      if (p.trailWait > 0) p.trailWait -= dt;
      else if (p.trailHp > p.shown) p.trailHp = Math.max(p.shown, p.trailHp - p.f.maxHp * dt * 0.9);
      if (p.trailHp < p.shown) p.trailHp = p.shown;
      if (p.dissolving && p.cut < 64) this.dissolveStep(p, dt);
    }
  }

  private runSteps(steps: Step[]): void {
    this.steps = steps;
    this.phase = 'playing';
    this.nextStep();
  }

  private nextStep(): void {
    this.timeline = null;
    const step = this.steps.shift();
    if (!step) return this.advance();
    const tl = new Timeline();
    this.timeline = tl;
    this.stepText = '';
    switch (step.kind) {
      case 'say':
        this.say(step.text);
        this.showBanner(step.text, 'line', SAY_TIME + 0.2);
        tl.hold(SAY_TIME);
        this.stepText = step.text;
        break;
      case 'end':
        this.say(step.text);
        this.finishFight(step.outcome, tl);
        break;
      case 'action':
        this.say(step.act.text);
        this.stage_(step, tl);
        break;
    }
  }

  /** Next fighter: heroes wait for a command, enemies act at once. */
  private advance(): void {
    const f = this.battle.next();
    if (!f) return;
    if (f.side === 'enemy') return this.runSteps(groupEvents(this.battle.enemyTurn()));
    this.phase = 'command';
    this.menuIndex = 0;
    this.camTarget = Math.max(-8, Math.min(8, (this.p(f.key).homeX - 160) * 0.1));
    this.say(`${f.name}'s turn.`);
    this.game.audio.sfx('menu_move');
  }

  private finishFight(outcome: Outcome, tl: Timeline): void {
    this.outcome = outcome;
    this.camTarget = 0;
    this.game.audio.sfx(outcome === 'defeat' ? 'defeat' : 'victory');
    if (outcome === 'victory') {
      this.showBanner('VICTORY', 'title', 99);
      const heroes = [...this.puppets.values()].filter((p) => p.f.side === 'party');
      heroes.forEach((p, i) => {
        if (p.kneel > 0) tl.tween(p, 'kneel', 0, 0.1, 0.3);
        for (let k = 0; k < 2; k++) {
          const t0 = 0.2 + i * 0.08 + k * 0.42;
          tl.tween(p, 'oy', -9, t0, 0.16, easeOut);
          tl.tween(p, 'oy', 0, t0 + 0.16, 0.16, easeIn);
          tl.at(t0 + 0.32, () => this.dust(this.at(p).x, p.homeY, 4));
        }
      });
      for (let i = 0; i < 24; i++) {
        tl.at(0.2 + i * 0.05, () => {
          const h = heroes[i % heroes.length]!;
          this.fx.add({ x: h.homeX + (Math.random() - 0.5) * 30, y: h.homeY - 20 - Math.random() * 40, vy: -12, life: 0.9, colors: ['#fff6c8', GOLD, '#8a6a30'], glow: true, size: Math.random() < 0.3 ? 2 : 1 });
        });
      }
    } else if (outcome === 'defeat') {
      this.showBanner('THE COMPANY HAS FALLEN', 'enemy', 99);
    } else {
      this.showBanner('ESCAPED', 'title', 99);
    }
    tl.hold(0.8);
    tl.at(0.8, () => {
      this.phase = 'result';
      this.resultTime = 0;
    });
  }

  private showBanner(text: string, kind: BannerKind, life: number): void {
    this.banner = { text, kind, t: 0, life };
  }

  // ---- Staging ----------------------------------------------------------------

  /** Stage one action: the actor's move, with each effect landing on its beat. */
  private stage_(step: Extract<Step, { kind: 'action' }>, tl: Timeline): void {
    const act = step.act;
    const a = this.p(act.actor);
    const style = styleOf(a.f, act.move);
    const kind = this.kindOf(a.f, act.move);
    const banner = bannerFor(act, a.f);
    if (banner) this.showBanner(banner, a.f.side === 'enemy' ? 'enemy' : 'skill', 1.3);
    const targets = act.targets.map((k) => this.p(k));
    const t = targets[0];
    const dir = a.f.side === 'party' ? -1 : 1;
    if (t && a.f.side !== t.f.side) this.camTarget = Math.max(-12, Math.min(12, ((a.homeX + t.homeX) / 2 - 160) * 0.25));
    const effects = step.effects;

    switch (style) {
      case 'melee':
      case 'bash':
      case 'drag':
      case 'rake': {
        if (!t) break;
        const heavy = style === 'bash';
        const wind = heavy ? 0.26 : 0.14;
        const front = this.frontOf(t, a);
        tl.tween(a, 'lean', -dir * 2, 0, wind, easeOut);
        tl.tween(a, 'sink', 1, 0, wind, easeOut);
        tl.at(wind, () => {
          a.trail = 0.2;
          if (style === 'rake') a.alpha = 0.7;
          this.game.audio.sfx('dash');
        });
        tl.tween(a, 'ox', front.x - a.homeX, wind, 0.16, easeIn);
        tl.tween(a, 'oy', front.y - a.homeY, wind, 0.16, easeIn);
        tl.tween(a, 'lean', dir * 3, wind, 0.12);
        tl.tween(a, 'sink', 0, wind, 0.1);
        const hitAt = wind + 0.2;
        tl.tween(a, 'lean', dir * 5, hitAt - 0.04, 0.05);
        tl.at(hitAt - 0.02, () => {
          const tp = this.at(t);
          if (style === 'rake') this.addVfx('claws', tp.x, tp.y - 34, 0.3, dir, '#9ff0ff', 1);
          else this.addVfx('arc', tp.x - dir * 2, tp.y - 30, 0.16, dir, heavy ? '#fff0d0' : '#f4f8ff', heavy ? 18 : 14);
        });
        this.land(tl, effects, () => hitAt, kind, a);
        if (style === 'drag') {
          tl.tween(t, 'bury', 12, hitAt + 0.05, 0.18, easeIn);
          tl.at(hitAt + 0.05, () => this.splash(this.at(t).x, t.homeY));
          tl.tween(t, 'bury', 0, hitAt + 0.5, 0.25, easeOut);
        }
        tl.tween(a, 'lean', 0, hitAt + 0.22, 0.2);
        tl.at(hitAt + 0.22, () => (a.trail = 0.15));
        tl.tween(a, 'ox', 0, hitAt + 0.22, 0.26, easeInOut);
        tl.tween(a, 'oy', 0, hitAt + 0.22, 0.26, easeInOut);
        tl.at(hitAt + 0.5, () => (a.alpha = 1));
        tl.hold(hitAt + 0.62 + (style === 'drag' ? 0.2 : 0));
        break;
      }
      case 'arrow':
      case 'orb': {
        if (!t) break;
        const orb = style === 'orb';
        tl.tween(a, 'lean', -dir * 2, 0, 0.2);
        if (orb) {
          for (let i = 0; i < 10; i++) tl.at(i * 0.025, () => this.fx.add({ x: a.homeX + 11 + (Math.random() - 0.5) * 10, y: a.homeY - 50 + (Math.random() - 0.5) * 10, vx: 0, vy: 0, ax: 0, life: 0.3, colors: ['#fff6c8', GOLD], glow: true }));
        }
        const fly = orb ? 0.3 : 0.17;
        tl.at(0.24, () => {
          const from = orb ? { x: a.homeX + 11, y: a.homeY - 50 } : { x: a.homeX - 12, y: a.homeY - 34 };
          const tp = this.at(t);
          this.shots.push({ kind: orb ? 'orb' : 'arrow', x0: from.x, y0: from.y, x1: tp.x + 4, y1: tp.y - 32, dur: fly, arc: orb ? 6 : 3, t: 0 });
          this.game.audio.sfx(orb ? 'holy_cast' : 'bow');
        });
        tl.tween(a, 'lean', dir * 1, 0.24, 0.08);
        tl.tween(a, 'lean', 0, 0.4, 0.2);
        this.land(tl, effects, () => 0.24 + fly, kind, a);
        tl.hold(0.24 + fly + 0.5);
        break;
      }
      case 'volley': {
        tl.tween(a, 'oy', -6, 0, 0.14, easeOut);
        tl.tween(a, 'lean', -dir * 2, 0, 0.14);
        for (let i = 0; i < 3; i++) {
          tl.at(0.12 + i * 0.08, () => {
            this.shots.push({ kind: 'arrow', x0: a.homeX - 6, y0: a.homeY - 40, x1: a.homeX - 30 - i * 12, y1: -20, dur: 0.22, arc: 0, t: 0 });
            this.game.audio.sfx('bow');
          });
        }
        tl.tween(a, 'oy', 0, 0.36, 0.14, easeIn);
        tl.tween(a, 'lean', 0, 0.36, 0.14);
        targets.forEach((tp, i) => {
          for (let k = 0; k < 3; k++) {
            tl.at(0.52 + i * 0.13 + k * 0.05, () => {
              const x = tp.homeX + (k - 1) * 7;
              this.shots.push({ kind: 'rain', x0: x + 14, y0: -10, x1: x, y1: tp.homeY - 26 + k * 4, dur: 0.16, arc: 0, t: 0 });
            });
          }
        });
        const order = targets.map((p) => p.f.key);
        this.land(tl, effects, (e) => 0.68 + Math.max(0, order.indexOf(e.target)) * 0.13, kind, a);
        tl.hold(0.68 + targets.length * 0.13 + 0.5);
        break;
      }
      case 'oath': {
        if (!t) break;
        const front = this.frontOf(t, a);
        tl.tween(a, 'sink', 3, 0, 0.25, easeOut);
        for (let i = 0; i < 16; i++) {
          tl.at(i * 0.016, () => {
            const ang = Math.random() * Math.PI * 2;
            const r = 18 + Math.random() * 10;
            this.fx.add({ x: a.homeX + Math.cos(ang) * r, y: a.homeY - 28 + Math.sin(ang) * r, vx: -Math.cos(ang) * r * 3, vy: -Math.sin(ang) * r * 3, life: 0.3, colors: ['#fff6c8', GOLD], glow: true });
          });
        }
        tl.at(0.28, () => {
          a.trail = 0.35;
          this.game.audio.sfx('leap');
        });
        tl.tween(a, 'sink', 0, 0.28, 0.06);
        tl.tween(a, 'ox', front.x - a.homeX, 0.28, 0.32, easeInOut);
        tl.tween(a, 'oy', -42, 0.28, 0.17, easeOut);
        tl.tween(a, 'oy', front.y - a.homeY, 0.45, 0.15, easeIn);
        tl.tween(a, 'lean', dir * 5, 0.45, 0.12);
        const hitAt = 0.61;
        tl.at(hitAt - 0.02, () => {
          const tp = this.at(t);
          this.addVfx('pillar', tp.x, tp.y, 0.55, dir, GOLD, 16);
          this.addVfx('cross', tp.x, tp.y - 34, 0.4, dir, '#fff6c8', 10);
          this.flashScreen('#fff2c0', 0.4);
          this.dust(tp.x, t.homeY, 14);
        });
        this.land(tl, effects, () => hitAt, kind, a, 1.6);
        tl.tween(a, 'lean', 0, hitAt + 0.3, 0.2);
        tl.at(hitAt + 0.3, () => (a.trail = 0.2));
        tl.tween(a, 'ox', 0, hitAt + 0.3, 0.3, easeInOut);
        tl.tween(a, 'oy', 0, hitAt + 0.3, 0.3, easeInOut);
        tl.hold(hitAt + 0.75);
        break;
      }
      case 'prayer': {
        tl.tween(a, 'oy', -3, 0, 0.3, easeOut);
        tl.at(0.05, () => {
          this.addVfx('ring', a.homeX, a.homeY, 0.6, 0, GOLD, 30);
          this.game.audio.sfx('prayer');
        });
        for (let i = 0; i < 30; i++) {
          tl.at(0.05 + i * 0.02, () => {
            const h = targets[i % targets.length]!;
            this.fx.add({ x: h.homeX + (Math.random() - 0.5) * 22, y: h.homeY - Math.random() * 6, vy: -22 - Math.random() * 14, vx: (Math.random() - 0.5) * 4, life: 0.9, colors: ['#fffbe0', '#f0d880', '#9ad070', '#4a7a40'], glow: true });
          });
        }
        const order = targets.map((p) => p.f.key);
        this.land(tl, effects, (e) => 0.45 + Math.max(0, order.indexOf(e.target)) * 0.09, kind, a);
        tl.tween(a, 'oy', 0, 0.9, 0.2, easeInOut);
        tl.hold(1.15);
        break;
      }
      case 'line': {
        tl.tween(a, 'ox', dir * 8, 0, 0.18, easeOut);
        tl.tween(a, 'sink', 2, 0.18, 0.06, easeIn);
        tl.at(0.24, () => {
          this.shakeBy(3);
          this.dust(a.homeX + dir * 8, a.homeY, 16);
          this.addVfx('ring', a.homeX + dir * 8, a.homeY, 0.45, 0, '#ffd890', 40);
          this.addVfx('dome', 236, 136, 0.6, 0, '#ffe8a8', 1);
          this.game.audio.sfx('shield');
        });
        tl.tween(a, 'sink', 0, 0.6, 0.15);
        tl.tween(a, 'ox', 0, 0.6, 0.25, easeInOut);
        tl.hold(1.0);
        break;
      }
      case 'defend': {
        tl.tween(a, 'sink', 1, 0, 0.1);
        tl.at(0.05, () => {
          this.addVfx('shield', a.homeX, a.homeY - 70, 0.7, 0, '#9ab8e8', 1);
          this.addVfx('ring', a.homeX, a.homeY, 0.4, 0, '#9ab8e8', 18);
          this.game.audio.sfx('shield');
        });
        tl.tween(a, 'sink', 0, 0.5, 0.1);
        tl.hold(0.75);
        break;
      }
      case 'flee': {
        const away = this.battle.outcome === 'fled';
        const heroes = [...this.puppets.values()].filter((p) => p.f.side === 'party' && p.f.hp > 0);
        heroes.forEach((p, i) => {
          tl.at(0.05 + i * 0.05, () => (p.running = 1));
          tl.tween(p, 'ox', away ? 170 : 26, 0.05 + i * 0.05, away ? 0.6 : 0.3, easeIn);
        });
        if (!away) {
          const foes = [...this.puppets.values()].filter((p) => p.f.side === 'enemy' && p.f.hp > 0);
          foes.forEach((p, i) => {
            tl.at(0.35 + i * 0.04, () => (p.trail = 0.25));
            tl.tween(p, 'ox', 40, 0.35 + i * 0.04, 0.2, easeIn);
            tl.tween(p, 'ox', 0, 0.9, 0.3, easeInOut);
          });
          heroes.forEach((p) => {
            tl.tween(p, 'ox', 0, 0.55, 0.3, easeOut);
            tl.at(0.85, () => (p.running = 0));
          });
          tl.at(0.55, () => this.shakeBy(2));
        }
        tl.hold(away ? 0.8 : 1.2);
        break;
      }
      case 'chill': {
        if (!t) break;
        tl.tween(a, 'oy', -8, 0, 0.25, easeOut);
        tl.tween(a, 'lean', -dir * 2, 0, 0.25);
        const span = t.homeX - a.homeX;
        for (let i = 0; i <= 10; i++) {
          tl.at(0.3 + i * 0.035, () => {
            const x = a.homeX + (span * i) / 10;
            const y = a.homeY + ((t.homeY - a.homeY) * i) / 10;
            this.fx.burst(4, x, y, { speed: [20, 50], angle: [-Math.PI * 0.85, -Math.PI * 0.15], life: [0.3, 0.6], colors: ['#ffffff', '#a8f0ff', '#4aa0c8'], ay: 90, glow: true, floor: y });
            this.fx.add({ x, y: y - 1, life: 0.8, colors: ['#c8f4ff', '#6ab0d0', '#2a5870'], vy: -4, size: 2, front: false });
          });
        }
        this.land(tl, effects, () => 0.68, kind, a);
        tl.tween(a, 'oy', 0, 0.8, 0.25, easeInOut);
        tl.tween(a, 'lean', 0, 0.8, 0.25);
        tl.hold(1.1);
        break;
      }
    }
    tl.hold(0.3);
  }

  /** What kind of blow a move deals (for sparks and sounds). */
  private kindOf(f: Fighter, move: string): DamageKind {
    if (move === 'oath_strike') return 'holy';
    if (move === 'volley') return 'pierce';
    if (move === 'special') return f.enemy!.special.kind;
    return f.enemy ? f.enemy.blow.kind : f.weapon;
  }

  /**
   * Land each effect: a hit at `when(hit)`, the fall that follows it a
   * beat later, heals on their own beats.
   */
  private land(tl: Timeline, effects: readonly Effect[], when: (e: Effect) => number, kind: DamageKind, actor: Puppet, power = 1): void {
    let last = 0;
    for (const e of effects) {
      const t = e.kind === 'fall' ? last + 0.14 : when(e);
      last = t;
      tl.at(t, () => this.apply(e, kind, actor, power));
    }
  }

  private apply(e: Effect, kind: DamageKind, actor: Puppet, power: number): void {
    const p = this.p(e.target);
    const pos = this.at(p);
    if (e.kind === 'hit') {
      const dir = p.f.side === 'enemy' ? -1 : 1;
      p.flash = 1;
      p.hurt = 0;
      p.trailWait = 0.35;
      p.trailHp = Math.max(p.trailHp, p.shown);
      p.shown = p.f.hp + e.amount; // bar drops from the old value
      p.cardFlash = 1;
      p.cardFlashColor = '#ff5a40';
      const tl = new Timeline();
      p.kx = dir * (e.crit ? 7 : 4) * power;
      tl.tween(p, 'kx', 0, 0, 0.28, easeOut).tween(p, 'flash', 0, 0.05, 0.16, easeIn);
      this.sideTimelines.push(tl);
      this.freeze = Math.min(0.2, (e.crit ? 0.13 : 0.06) * power);
      this.shakeBy((e.crit ? 4 : 2) * power);
      if (e.crit) this.flashScreen('#ffffff', 0.25);
      this.sparks(kind, pos.x, pos.y - 30, -dir * (actor.f.side === 'party' ? 1 : -1));
      this.dust(pos.x, p.homeY, 4);
      const big = e.crit ? 3 : 2;
      this.floaters.push({ text: String(e.amount), x: pos.x, y: p.homeY - 64, t: 0, delay: 0, tag: false, style: { color: e.crit ? '#ffd24a' : p.f.side === 'party' ? '#ffb4a0' : '#fff6e6', top: e.crit ? '#fff6c0' : undefined, outline: '#1a0606', scale: big } });
      const tag = e.crit ? 'CRITICAL!' : e.effect === 'weak' ? 'WEAK!' : e.effect === 'resist' ? 'RESIST' : '';
      if (tag) this.floaters.push({ text: tag, x: pos.x, y: p.homeY - 74, t: 0, delay: 0.05, tag: true, style: { color: e.crit ? '#ffd24a' : e.effect === 'weak' ? '#ff9a4a' : '#a8b0c0', outline: INK } });
      this.game.audio.sfx(KIND_SFX[kind]);
      this.announceHit(e);
    } else if (e.kind === 'heal') {
      p.cardFlash = 1;
      p.cardFlashColor = '#8af08a';
      p.flash = 0.6;
      this.sideTimelines.push(new Timeline().tween(p, 'flash', 0, 0, 0.3));
      if (p.kneel > 0) this.sideTimelines.push(new Timeline().tween(p, 'kneel', 0, 0, 0.35, easeBack));
      this.floaters.push({ text: `+${e.amount}`, x: pos.x, y: p.homeY - 64, t: 0, delay: 0, tag: false, style: { color: '#9cf08c', top: '#e0ffd0', outline: '#06180a', scale: 2 } });
      for (let i = 0; i < 8; i++) this.fx.add({ x: pos.x + (Math.random() - 0.5) * 16, y: pos.y - Math.random() * 40, vy: -18, life: 0.6, colors: ['#e0ffd0', '#8ad070'], glow: true });
      this.game.audio.sfx('heal');
    } else {
      this.say(e.text);
      if (p.f.side === 'enemy') {
        p.dissolving = true;
        p.cut = p.art.top;
        p.flash = 1;
        this.sideTimelines.push(new Timeline().tween(p, 'flash', 0.4, 0, 0.2));
      } else {
        this.sideTimelines.push(new Timeline().tween(p, 'kneel', 1, 0, 0.4, easeOut));
      }
      this.game.audio.sfx('fall');
    }
  }

  private announceHit(e: Extract<Effect, { kind: 'hit' }>): void {
    const t = this.battle.fighter(e.target);
    const tag = e.crit ? ' Critical!' : e.effect === 'weak' ? ' It burns!' : e.effect === 'resist' ? ' Barely scratched.' : '';
    this.live.textContent = `${t.name} takes ${e.amount}.${tag}`;
  }

  /** Rows of a dying enemy crumble into dust from the head down. */
  private dissolveStep(p: Puppet, dt: number): void {
    const before = Math.floor(p.cut);
    p.cut = Math.min(64, p.cut + dt * 60);
    const pos = this.at(p);
    for (let r = before; r < Math.floor(p.cut); r++) {
      for (const px of p.art.rows[r] ?? []) {
        if (Math.random() < 0.45) continue;
        this.fx.add({
          x: pos.x - 20 + px.x,
          y: pos.y - 60 + r,
          vx: (Math.random() - 0.5) * 14 + 6,
          vy: -10 - Math.random() * 26,
          ax: 8,
          drag: 0.4,
          life: 0.5 + Math.random() * 0.7,
          colors: [px.color, '#a8b0c8', '#5a5870', '#2a2838'],
          front: true,
        });
      }
    }
  }

  // ---- Effects --------------------------------------------------------------

  private addVfx(kind: Vfx['kind'], x: number, y: number, dur: number, dir: number, color: string, size: number): void {
    this.vfx.push({ kind, x, y, dur, dir, color, size, t: 0 });
  }

  private shakeBy(n: number): void {
    if (this.motion) this.shake = Math.max(this.shake, n);
  }

  private flashScreen(color: string, a: number): void {
    if (!this.motion) return;
    this.screenFlash = a;
    this.screenFlashColor = color;
  }

  private dust(x: number, y: number, n: number): void {
    const cols = this.stage.def.dust;
    this.fx.burst(this.motion ? n : Math.ceil(n / 2), x, y - 1, { speed: [10, 40], angle: [-Math.PI, 0], life: [0.3, 0.6], colors: cols, ay: 60, drag: 0.1, front: false, floor: y });
  }

  private splash(x: number, y: number): void {
    this.fx.burst(this.motion ? 26 : 10, x, y - 2, { speed: [30, 90], angle: [-Math.PI * 0.9, -Math.PI * 0.1], life: [0.4, 0.8], colors: ['#d8f0ff', '#6a9ab8', '#2a4a62', '#16283a'], ay: 260, floor: y + 2 });
    this.addVfx('ring', x, y, 0.4, 0, '#6a9ab8', 22);
    this.game.audio.sfx('splash');
  }

  private sparks(kind: DamageKind, x: number, y: number, away: number): void {
    const m = this.motion ? 1 : 0.5;
    const n = (k: number) => Math.ceil(k * m);
    const fan: [number, number] = away > 0 ? [-Math.PI * 0.45, Math.PI * 0.25] : [Math.PI * 0.75, Math.PI * 1.45];
    const base: Partial<ParticleInit> = { glow: true, drag: 0.05 };
    switch (kind) {
      case 'slash':
        this.fx.burst(n(14), x, y, { ...base, speed: [70, 160], angle: fan, life: [0.15, 0.35], colors: ['#ffffff', '#d8e4ff', '#7a8ab8'], streak: 3, ay: 120 });
        break;
      case 'pierce':
        this.fx.burst(n(10), x, y, { ...base, speed: [80, 180], angle: [fan[0] + 0.3, fan[1] - 0.3], life: [0.12, 0.3], colors: ['#fff8d0', '#ffd060', '#b06a20'], streak: 4, ay: 200 });
        break;
      case 'blunt':
        this.fx.burst(n(16), x, y, { ...base, speed: [40, 120], life: [0.2, 0.4], colors: ['#fff0d0', '#e0a050', '#7a4a20'], streak: 2, ay: 240 });
        this.addVfx('ring', x, y + 30, 0.35, 0, '#e8d0a0', 26);
        break;
      case 'holy':
        this.fx.burst(n(18), x, y, { ...base, speed: [20, 70], life: [0.4, 0.8], colors: ['#ffffff', '#fff2b0', GOLD, '#8a6a30'], ay: -30 });
        this.addVfx('cross', x, y - 4, 0.3, 0, '#fff6c8', 7);
        break;
      case 'cold':
        this.fx.burst(n(16), x, y, { ...base, speed: [30, 110], life: [0.3, 0.6], colors: ['#ffffff', '#b8f4ff', '#58b0d8', '#2a5a80'], ay: 140, size: 1 });
        this.fx.burst(n(6), x, y, { speed: [6, 18], life: [0.6, 1], colors: ['#c8f0ff', '#6aa8c8', '#2a4a60'], size: 2, front: false, glow: false });
        break;
    }
  }

  // ---- Commands -------------------------------------------------------------

  private menuItems(f: Fighter): MenuItem[] {
    const skill = f.skill!;
    return [
      { label: 'Attack', icon: 'sword', disabled: false, note: '' },
      { label: skill.name, icon: 'star', disabled: !this.battle.canUseSkill(f), note: f.cooldown > 0 ? `${f.cooldown}` : '' },
      { label: 'Defend', icon: 'shield', disabled: false, note: '' },
      { label: 'Flee', icon: 'boot', disabled: false, note: '' },
    ];
  }

  private menuHelp(f: Fighter, i: number): string {
    const skill = f.skill!;
    switch (i) {
      case 0:
        return 'Strike one foe.';
      case 1:
        return f.cooldown > 0 ? `${skill.help} Ready in ${f.cooldown} turn${f.cooldown > 1 ? 's' : ''}.` : skill.help;
      case 2:
        return 'Half damage until this hero’s next turn.';
      default:
        return 'Try to break away from the fight.';
    }
  }

  private highlight(i: number): void {
    const n = 4;
    const next = (i + n) % n;
    if (next !== this.menuIndex) this.game.audio.sfx('menu_move');
    this.menuIndex = next;
    const f = this.battle.current;
    if (f) this.live.textContent = `${this.menuItems(f)[this.menuIndex]!.label}: ${this.menuHelp(f, this.menuIndex)}`;
  }

  private choose(i: number): void {
    if (this.phase !== 'command') return;
    const f = this.battle.current!;
    const kind = (['attack', 'skill', 'defend', 'flee'] as const)[i]!;
    if (kind === 'skill' && !this.battle.canUseSkill(f)) {
      this.game.audio.sfx('menu_no');
      return;
    }
    this.game.audio.sfx('menu_ok');
    if (kind === 'attack' || (kind === 'skill' && f.skill!.target === 'enemy')) {
      this.pending = kind;
      this.phase = 'target';
      this.targetIndex = Math.min(this.targetIndex, this.targets.length - 1);
      this.announceTarget();
      return;
    }
    this.run(kind === 'skill' ? { kind: 'skill' } : kind === 'defend' ? { kind: 'defend' } : { kind: 'flee' });
  }

  private run(cmd: Command): void {
    this.pending = null;
    this.runSteps(groupEvents(this.battle.command(cmd)));
  }

  /** Living foes, left to right. */
  private get targets(): Fighter[] {
    return this.battle.living('enemy').sort((a, b) => this.p(a.key).homeX - this.p(b.key).homeX);
  }

  private pickTarget(i: number): void {
    const t = this.targets;
    if (!t.length) return;
    this.targetIndex = (i + t.length) % t.length;
    this.game.audio.sfx('menu_move');
    this.announceTarget();
  }

  private announceTarget(): void {
    const t = this.targets[this.targetIndex];
    if (!t) return;
    const move = this.pending === 'attack' ? 'Attack' : this.battle.current!.skill!.name;
    const eff = this.effectiveness(t);
    this.live.textContent = `${move}: ${t.name}, ${t.hp} of ${t.maxHp}.${eff === 'weak' ? ' Weak to it.' : eff === 'resist' ? ' Resists it.' : ''}`;
  }

  /** Is the current hero's pending move good against `t`? */
  private effectiveness(t: Fighter): 'weak' | 'resist' | null {
    const f = this.battle.current;
    if (!f) return null;
    const kind: DamageKind = this.pending === 'skill' && f.skill?.id === 'oath_strike' ? 'holy' : f.weapon;
    const m = baseDamage(1, kind, { ...t, defense: 0 });
    return m > 1 ? 'weak' : m < 1 ? 'resist' : null;
  }

  private confirmTarget(): void {
    const t = this.targets[this.targetIndex];
    if (!t || !this.pending) return;
    this.game.audio.sfx('menu_ok');
    this.run(this.pending === 'attack' ? { kind: 'attack', target: t.key } : { kind: 'skill', target: t.key });
  }

  onAction(action: InputAction): void {
    if (this.phase === 'command') {
      if (action === 'up' || action === 'left') this.highlight(this.menuIndex - 1);
      else if (action === 'down' || action === 'right') this.highlight(this.menuIndex + 1);
      else if (action === 'confirm') this.choose(this.menuIndex);
    } else if (this.phase === 'target') {
      if (action === 'left' || action === 'up') this.pickTarget(this.targetIndex - 1);
      else if (action === 'right' || action === 'down') this.pickTarget(this.targetIndex + 1);
      else if (action === 'confirm') this.confirmTarget();
      else if (action === 'back') {
        this.phase = 'command';
        this.pending = null;
        this.game.audio.sfx('menu_back');
        this.say(`${this.battle.current!.name}'s turn.`);
      }
    } else if (this.phase === 'result' && action === 'confirm') {
      this.leave();
    } else if (this.phase === 'playing' && action === 'confirm') {
      // Skip the rest of a line of narration.
      if (this.timeline && this.stepText) this.timeline.finish();
    }
  }

  onKey(e: KeyboardEvent): boolean {
    // M (map) and the debug keys do nothing mid-fight.
    return e.code === 'KeyM' || e.code === 'F7' || e.code === 'Tab';
  }

  private leave(): void {
    if (this.phase !== 'result' || this.resultTime < 0.3) return;
    this.phase = 'outro';
    this.time = 0;
  }

  private pointerAt(e: PointerEvent): { x: number; y: number } {
    return this.game.display.clientToLogical(e.clientX, e.clientY);
  }

  /** The foe under a 640-grid point, by its sprite box. */
  private foeAt(x: number, y: number): number {
    return this.targets.findIndex((f) => {
      const r = this.boxOf(this.p(f.key));
      return x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h;
    });
  }

  private onHover(e: PointerEvent): void {
    const p = this.pointerAt(e);
    if (this.phase === 'command') {
      const i = this.menuRects.findIndex((r) => p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h);
      if (i >= 0 && i !== this.menuIndex) this.highlight(i);
    } else if (this.phase === 'target') {
      const i = this.foeAt(p.x, p.y);
      if (i >= 0 && i !== this.targetIndex) this.pickTarget(i);
    }
  }

  private onPointer(e: PointerEvent): void {
    if (e.button === 2) return;
    if (this.phase === 'result') return this.leave();
    if (this.phase === 'playing') return this.onAction('confirm');
    const p = this.pointerAt(e);
    if (this.phase === 'command') {
      const i = this.menuRects.findIndex((r) => p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h);
      if (i >= 0) {
        this.menuIndex = i;
        this.choose(i);
        return;
      }
    }
    const hit = this.foeAt(p.x, p.y);
    if (hit < 0) return;
    if (this.phase === 'command') {
      // Clicking a foe straight away means "attack it".
      this.pending = 'attack';
      this.phase = 'target';
    }
    if (this.phase === 'target') {
      this.targetIndex = hit;
      this.confirmTarget();
    }
  }

  // ---- Text -----------------------------------------------------------------

  private say(text: string): void {
    this.logText = text;
    this.live.textContent = text;
  }

  // ---- Drawing --------------------------------------------------------------

  /** A puppet's sprite box on the 640 grid. */
  private boxOf(p: Puppet): Rect {
    const a = this.at(p);
    const s = this.screenOf(a.x - 20 + p.art.left, a.y - 60 + p.art.top);
    return { x: s.x, y: s.y, w: (p.art.right - p.art.left + 1) * 2, h: (60 - p.art.top) * 2 };
  }

  render(ctx: CanvasRenderingContext2D): void {
    ctx.save();
    ctx.imageSmoothingEnabled = false;
    if (this.phase === 'intro') {
      this.renderIntro(ctx);
      ctx.restore();
      return;
    }
    this.renderWorld();
    ctx.drawImage(this.world, 0, 0, STAGE_W, STAGE_H, 0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    if (this.grey > 0) {
      ctx.globalAlpha = this.grey;
      ctx.globalCompositeOperation = 'saturation';
      ctx.fillStyle = '#808080';
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
      ctx.globalCompositeOperation = 'source-over';
      ctx.fillStyle = 'rgba(90, 0, 0, 0.35)';
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
      ctx.globalAlpha = 1;
    }
    if (this.screenFlash > 0) {
      ctx.globalAlpha = Math.min(1, this.screenFlash);
      ctx.fillStyle = this.screenFlashColor;
      ctx.globalCompositeOperation = 'lighter';
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
      ctx.globalCompositeOperation = 'source-over';
      ctx.globalAlpha = 1;
    }
    this.renderHud(ctx);
    if (this.phase === 'reveal') {
      const a = 1 - Math.min(1, this.time / 0.35);
      if (a > 0) {
        ctx.globalAlpha = a;
        ctx.fillStyle = '#000';
        ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
      }
    } else if (this.phase === 'outro') {
      ctx.globalAlpha = Math.min(1, this.time / OUTRO);
      ctx.fillStyle = '#000';
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    }
    ctx.restore();
  }

  private renderWorld(): void {
    const g = this.wctx;
    const sx = this.shake > 0 ? Math.round((Math.random() - 0.5) * this.shake) : 0;
    const sy = this.shake > 0 ? Math.round((Math.random() - 0.5) * this.shake * 0.6) : 0;
    const cam = Math.round(this.cam) + sx;
    g.save();
    g.fillStyle = '#05060c';
    g.fillRect(0, 0, STAGE_W, STAGE_H);
    g.translate(0, sy);
    this.stage.drawBack(g, cam);
    g.translate(-cam, 0);
    const order = [...this.puppets.values()].sort((a, b) => a.homeY + a.oy - (b.homeY + b.oy));
    for (const p of order) this.drawShadow(g, p);
    this.drawDome(g, false);
    this.fx.draw(g, false);
    for (const p of order) this.drawPuppet(g, p);
    this.drawShots(g);
    this.drawVfx(g);
    this.drawDome(g, true);
    this.fx.draw(g, true);
    g.translate(cam, 0);
    this.stage.drawFront(g, cam);
    g.restore();
  }

  private drawShadow(g: CanvasRenderingContext2D, p: Puppet): void {
    if (p.f.side === 'enemy' && (p.cut >= 60 || (p.dissolving && p.cut > 40))) return;
    const a = this.at(p);
    const air = p.homeY + p.oy < p.homeY ? Math.min(1, -p.oy / 30) : 0;
    const float = p.f.enemy?.id === 'wraith';
    const w = Math.round((p.art.right - p.art.left) * (float ? 0.5 : 0.75) * (1 - air * 0.4));
    const x = Math.round(a.x - w / 2);
    const y = Math.round(p.homeY + Math.max(0, p.oy) + 1);
    g.globalAlpha = (float ? 0.3 : 0.55) * (1 - air * 0.5) * (1 - p.dark * 0.5);
    g.fillStyle = '#030208';
    g.fillRect(x + 2, y - 1, w - 4, 1);
    g.fillRect(x, y, w, 2);
    g.fillRect(x + 2, y + 2, w - 4, 1);
    g.globalAlpha = 1;
    // The hero whose turn it is stands in a ring of light.
    if (this.battle.current === p.f && (this.phase === 'command' || this.phase === 'target')) {
      const acc = ACCENT[p.f.hero!];
      const pulse = Math.sin(this.clock * 5) > 0;
      g.fillStyle = acc;
      g.globalAlpha = pulse ? 0.9 : 0.6;
      const rw = 15;
      for (let i = -rw; i <= rw; i++) {
        const k = Math.sqrt(1 - (i / (rw + 1)) ** 2) * 4;
        if ((i + Math.floor(this.clock * 10)) % 3 === 0) continue;
        g.fillRect(Math.round(a.x + i), Math.round(p.homeY + 1 - k), 1, 1);
        g.fillRect(Math.round(a.x + i), Math.round(p.homeY + 1 + k), 1, 1);
      }
      g.globalAlpha = 1;
    }
  }

  private pose(p: Puppet): Pose {
    const t = this.clock + p.phase;
    const m = this.motion;
    const breath = m && Math.sin(t * 2.2) > 0.55 ? 1 : 0;
    const run = p.running > 0 && m ? (Math.floor(t * 12) % 2) : 0;
    const id = p.f.hero ?? p.f.enemy!.id;
    let lean = p.lean;
    let wave: ((r: number) => number) | undefined;
    if (id === 'drowned' && m) lean += Math.round(Math.sin(t * 1.3) * 1.4);
    if (id === 'wraith' && m) wave = (r) => (r > 36 ? Math.round(Math.sin(t * 4 - r * 0.25) * ((r - 36) / 10)) : 0);
    if (id === 'skeleton' && m && Math.sin(t * 0.7) > 0.96) lean += 1;
    if (p.running > 0) lean -= 2;
    return { lean, sink: p.sink + breath + run + p.kneel * 8, waist: p.kneel > 0 ? 46 : 38, wave, cut: p.cut, bury: p.bury };
  }

  private drawPuppet(g: CanvasRenderingContext2D, p: Puppet): void {
    if (p.f.side === 'enemy' && p.cut >= 64) return;
    const a = this.at(p);
    const pose = this.pose(p);
    const run = p.running > 0 && this.motion ? -Math.abs(Math.round(Math.sin(this.clock * 12 + p.phase) * 2)) : 0;
    // Afterimages: faint light left behind along a dash.
    g.globalCompositeOperation = 'lighter';
    p.ghosts.forEach((gh, i) => {
      if (i % 2) return;
      g.globalAlpha = (gh.life / 0.22) * 0.16;
      drawPosed(g, p.art.white, gh.x, gh.y, { ...pose, lean: gh.lean });
    });
    g.globalCompositeOperation = 'source-over';
    g.globalAlpha = p.alpha;
    const down = p.f.side === 'party' && p.kneel > 0.5 && p.f.hp === 0;
    drawPosed(g, down ? p.art.grey : p.art.lit, a.x, a.y + run, pose);
    if (p.dark > 0) {
      g.globalAlpha = p.dark * p.alpha;
      drawPosed(g, p.art.dark, a.x, a.y + run, pose);
      // Eyes in the dark.
      if (p.dark > 0.3 && p.f.enemy) {
        g.globalAlpha = p.dark;
        g.fillStyle = p.f.enemy.id === 'wraith' ? '#e8f060' : p.f.enemy.id === 'skeleton' ? '#ff4030' : '#c8e0d0';
        const [ex, ey] = EYES[p.f.enemy.id];
        g.fillRect(Math.round(a.x - 20 + ex), Math.round(a.y - 60 + ey), 1, 1);
        g.fillRect(Math.round(a.x - 20 + ex + 4), Math.round(a.y - 60 + ey), 1, 1);
      }
    }
    if (p.flash > 0) {
      g.globalAlpha = Math.min(1, p.flash);
      drawPosed(g, p.art.white, a.x, a.y + run, pose);
    }
    g.globalAlpha = 1;
  }

  private drawShots(g: CanvasRenderingContext2D): void {
    for (const s of this.shots) {
      const k = s.t / s.dur;
      const x = s.x0 + (s.x1 - s.x0) * k;
      const y = s.y0 + (s.y1 - s.y0) * k - Math.sin(k * Math.PI) * s.arc;
      const dx = s.x1 - s.x0;
      const dy = s.y1 - s.y0 - Math.cos(k * Math.PI) * s.arc * Math.PI;
      const len = Math.hypot(dx, dy) || 1;
      const ux = dx / len;
      const uy = dy / len;
      if (s.kind === 'orb') {
        g.globalCompositeOperation = 'lighter';
        g.fillStyle = '#6a5020';
        g.fillRect(Math.round(x) - 3, Math.round(y) - 2, 7, 5);
        g.fillRect(Math.round(x) - 2, Math.round(y) - 3, 5, 7);
        g.fillStyle = GOLD;
        g.fillRect(Math.round(x) - 2, Math.round(y) - 1, 5, 3);
        g.fillRect(Math.round(x) - 1, Math.round(y) - 2, 3, 5);
        g.fillStyle = '#ffffff';
        g.fillRect(Math.round(x) - 1, Math.round(y) - 1, 2, 2);
        g.globalCompositeOperation = 'source-over';
        if (this.freeze <= 0) this.fx.add({ x, y, life: 0.25, colors: ['#fff2b0', GOLD, '#6a5020'], glow: true, vx: -ux * 10, vy: -uy * 10 + (Math.random() - 0.5) * 10 });
        continue;
      }
      // Arrow: a shaft with a pale head and fletching.
      const n = s.kind === 'rain' ? 7 : 8;
      for (let i = 0; i < n; i++) {
        g.fillStyle = i < 2 ? '#e8ecf4' : i > n - 3 ? '#c8c0a8' : '#8a6a40';
        g.fillRect(Math.round(x - ux * i), Math.round(y - uy * i), 1, 1);
      }
      g.globalAlpha = 0.35;
      g.fillStyle = '#e8ecf4';
      for (let i = n; i < n + 6; i += 2) g.fillRect(Math.round(x - ux * i), Math.round(y - uy * i), 1, 1);
      g.globalAlpha = 1;
    }
  }

  private drawVfx(g: CanvasRenderingContext2D): void {
    for (const v of this.vfx) {
      const k = v.t / v.dur;
      const x = Math.round(v.x);
      const y = Math.round(v.y);
      switch (v.kind) {
        case 'arc': {
          // A crescent swept across the target.
          const r = v.size;
          const a0 = -Math.PI * 0.75;
          const sweep = Math.PI * 1.1 * Math.min(1, k * 2.2);
          g.globalCompositeOperation = 'lighter';
          for (let i = 0; i <= 28; i++) {
            const a = a0 + (sweep * i) / 28;
            const w = Math.sin((i / 28) * Math.PI) * 3 * (1 - k);
            for (let j = 0; j < w; j++) {
              const rr = r - j;
              g.fillStyle = j === 0 ? '#ffffff' : v.color;
              g.globalAlpha = (1 - k) * (j === 0 ? 1 : 0.6);
              g.fillRect(Math.round(x + Math.cos(a) * rr * -v.dir), Math.round(y + Math.sin(a) * rr * 0.9), 1, 1);
            }
          }
          g.globalAlpha = 1;
          g.globalCompositeOperation = 'source-over';
          break;
        }
        case 'claws': {
          g.globalCompositeOperation = 'lighter';
          g.globalAlpha = 1 - k;
          const len = Math.round(22 * Math.min(1, k * 4));
          for (let c = -1; c <= 1; c++) {
            for (let i = 0; i < len; i++) {
              g.fillStyle = i % 3 === 0 ? '#ffffff' : v.color;
              g.fillRect(x + c * 5 + Math.round(v.dir * (i * 0.6 - 6)), y - 10 + i, 1, 1);
            }
          }
          g.globalAlpha = 1;
          g.globalCompositeOperation = 'source-over';
          break;
        }
        case 'cross': {
          const s = Math.round(v.size * (0.6 + k * 0.8));
          g.globalCompositeOperation = 'lighter';
          g.globalAlpha = 1 - k;
          g.fillStyle = v.color;
          g.fillRect(x - 1, y - s, 2, s * 2 + 2);
          g.fillRect(x - Math.round(s * 0.7), y - Math.round(s * 0.35), Math.round(s * 1.4) + 2, 2);
          g.globalAlpha = 1;
          g.globalCompositeOperation = 'source-over';
          break;
        }
        case 'pillar': {
          // A column of light from the sky onto the target, narrowing as it fades.
          const w = Math.max(1, Math.round(v.size * (1 - k)));
          const drop = Math.min(1, k * 6);
          const top = -10;
          const bottom = Math.round(top + (y - top) * drop);
          g.globalCompositeOperation = 'lighter';
          g.globalAlpha = 0.5 * (1 - k);
          g.fillStyle = '#8a6a20';
          g.fillRect(x - w - 3, top, w * 2 + 6, bottom - top);
          g.globalAlpha = 0.9 * (1 - k);
          g.fillStyle = v.color;
          g.fillRect(x - w, top, w * 2, bottom - top);
          g.fillStyle = '#ffffff';
          g.fillRect(x - Math.ceil(w / 3), top, Math.ceil(w / 3) * 2, bottom - top);
          g.globalAlpha = 1;
          g.globalCompositeOperation = 'source-over';
          break;
        }
        case 'ring': {
          const r = v.size * easeOut(k);
          g.globalAlpha = 1 - k;
          g.fillStyle = v.color;
          const steps = Math.max(12, Math.round(r * 3));
          for (let i = 0; i < steps; i++) {
            const a = (i / steps) * Math.PI * 2;
            g.fillRect(Math.round(x + Math.cos(a) * r), Math.round(y + Math.sin(a) * r * 0.28), 1, 1);
          }
          g.globalAlpha = 1;
          break;
        }
        case 'shield': {
          const s = k < 0.2 ? easeBack(k / 0.2) : 1;
          const yy = Math.round(y - k * 6);
          g.globalAlpha = k > 0.7 ? (1 - k) / 0.3 : 1;
          drawIcon(g, 'shield', x - Math.round(3 * s), yy, '#9ab8e8', '#ffffff', '#4a5a80', s > 0.9 ? 1 : 1);
          g.globalAlpha = 1;
          break;
        }
        case 'dome':
        case 'mote':
          break;
      }
    }
  }

  /** Garron's line: a shimmering dome over the company while it holds. */
  private drawDome(g: CanvasRenderingContext2D, front: boolean): void {
    const flare = this.vfx.find((v) => v.kind === 'dome');
    const a = Math.max(this.dome, flare ? 1 - flare.t / flare.dur : 0);
    if (a < 0.02) return;
    const cx = 236;
    const cy = 138;
    const rx = 68;
    const ry = 58;
    g.globalCompositeOperation = 'lighter';
    const steps = 140;
    for (let i = 0; i < steps; i++) {
      const ang = Math.PI + (i / steps) * Math.PI; // upper half
      const x = cx + Math.cos(ang) * rx;
      const y = cy + Math.sin(ang) * ry;
      const facing = Math.cos(ang) * -1; // left half faces the dead
      if (front !== facing > -0.2) continue;
      const shimmer = Math.sin(i * 0.5 - this.clock * 6);
      g.globalAlpha = a * (shimmer > 0.6 ? 0.9 : 0.35);
      g.fillStyle = shimmer > 0.6 ? '#fff0c0' : '#8a7040';
      g.fillRect(Math.round(x), Math.round(y), 1, 1);
    }
    // Ground ring.
    g.globalAlpha = a * 0.4;
    g.fillStyle = '#8a7040';
    for (let i = 0; i < 90; i++) {
      const ang = (i / 90) * Math.PI * 2;
      const y = cy + Math.sin(ang) * 10;
      if (front !== y > cy) continue;
      g.fillRect(Math.round(cx + Math.cos(ang) * rx), Math.round(y), 1, 1);
    }
    g.globalAlpha = 1;
    g.globalCompositeOperation = 'source-over';
  }

  private renderIntro(ctx: CanvasRenderingContext2D): void {
    const t = this.time;
    if (this.snapshot) {
      // The map breaks into ever bigger blocks.
      const block = t < 0.3 ? 1 : Math.min(32, Math.round(Math.pow(2, ((t - 0.3) / 0.45) * 5)));
      if (block <= 1) ctx.drawImage(this.snapshot, 0, 0);
      else {
        const w = Math.max(1, Math.round(LOGICAL_WIDTH / block));
        const h = Math.max(1, Math.round(LOGICAL_HEIGHT / block));
        this.mosaic.width = w;
        this.mosaic.height = h;
        const m = this.mosaic.getContext('2d')!;
        m.imageSmoothingEnabled = true;
        m.drawImage(this.snapshot, 0, 0, w, h);
        ctx.drawImage(this.mosaic, 0, 0, w, h, 0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
      }
    }
    if (t < 0.3) {
      // Three flashes.
      const k = Math.floor((t / 0.3) * 6);
      if (k % 2 === 0) {
        ctx.globalCompositeOperation = 'lighter';
        ctx.fillStyle = 'rgba(200, 200, 230, 0.7)';
        ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
        ctx.globalCompositeOperation = 'source-over';
      }
      return;
    }
    // Diagonal black stripes sweep across.
    const p = Math.max(0, Math.min(1, (t - 0.5) / 0.45));
    if (p <= 0) return;
    ctx.fillStyle = '#000';
    const bands = 10;
    const bw = (LOGICAL_WIDTH + LOGICAL_HEIGHT) / bands;
    for (let i = 0; i < bands; i++) {
      const q = Math.max(0, Math.min(1, p * 1.6 - (i % 2) * 0.25 - i * 0.03));
      if (q <= 0) continue;
      const x0 = i * bw - LOGICAL_HEIGHT;
      const len = (LOGICAL_HEIGHT + 40) * easeIn(q);
      ctx.beginPath();
      if (i % 2 === 0) {
        ctx.moveTo(x0, -20);
        ctx.lineTo(x0 + bw + 1, -20);
        ctx.lineTo(x0 + bw + 1 + len, -20 + len);
        ctx.lineTo(x0 + len, -20 + len);
      } else {
        const yb = LOGICAL_HEIGHT + 20;
        ctx.moveTo(x0 + LOGICAL_HEIGHT + 40, yb);
        ctx.lineTo(x0 + LOGICAL_HEIGHT + 40 + bw + 1, yb);
        ctx.lineTo(x0 + LOGICAL_HEIGHT + 40 + bw + 1 - len, yb - len);
        ctx.lineTo(x0 + LOGICAL_HEIGHT + 40 - len, yb - len);
      }
      ctx.closePath();
      ctx.fill();
    }
  }

  // ---- HUD ------------------------------------------------------------------

  private renderHud(ctx: CanvasRenderingContext2D): void {
    const t = this.clock;
    const intro = this.phase === 'reveal' ? Math.max(0, Math.min(1, (this.time - 0.9) / 0.5)) : 1;
    if (this.phase === 'outro') return;

    // Enemy HP bars (briefly, after a hit) and the guard shields over heroes.
    for (const p of this.puppets.values()) {
      if (p.f.side === 'enemy' && p.f.hp > 0 && p.hurt < 1.6) {
        const a = this.at(p);
        const s = this.screenOf(a.x, p.homeY);
        drawBar(ctx, Math.round(s.x - 16), Math.round(s.y + 8), 32, 3, p.shown, p.trailHp, p.f.maxHp, ['#c84a3a', '#ff8a6a']);
      }
      if (p.f.side === 'party' && p.f.guarding && p.f.hp > 0) {
        const a = this.at(p);
        const s = this.screenOf(a.x, a.y - 64);
        drawIcon(ctx, 'shield', Math.round(s.x - 3), Math.round(s.y - 6 + Math.sin(t * 3) * 1.5), '#9ab8e8', '#ffffff', '#4a5a80');
      }
    }

    // Floating numbers.
    for (const f of this.floaters) {
      const k = f.t - f.delay;
      if (k < 0) continue;
      const s = this.screenOf(f.x, f.y);
      let dy: number;
      if (f.tag) dy = -Math.min(1, k * 6) * 6;
      else if (k < 0.18) dy = -Math.sin((k / 0.18) * Math.PI) * 16;
      else if (k < 0.3) dy = -Math.sin(((k - 0.18) / 0.12) * Math.PI) * 5;
      else dy = -(k - 0.3) * 8;
      if (k > 0.85 && Math.floor(k * 30) % 2 === 0) continue;
      drawText(ctx, f.text, s.x, Math.round(s.y + dy), f.style, 'center');
    }

    if (this.phase === 'target') {
      const tgt = this.targets[this.targetIndex];
      if (tgt) {
        const p = this.p(tgt.key);
        const box = this.boxOf(p);
        drawBrackets(ctx, box, t);
        const eff = this.effectiveness(tgt);
        const lx = Math.round(box.x + box.w / 2);
        const ly = Math.round(box.y - 26);
        const name = tgt.name.toUpperCase();
        drawText(ctx, name, lx, ly, { color: TEXT, outline: INK }, 'center');
        drawBar(ctx, lx - 22, ly + 12, 44, 3, p.shown, p.trailHp, tgt.maxHp, ['#c84a3a', '#ff8a6a']);
        if (eff) drawText(ctx, eff === 'weak' ? 'WEAK' : 'RESIST', lx, ly - 11, { color: eff === 'weak' ? '#ff9a4a' : '#a8b0c0', outline: INK }, 'center');
      }
    }

    // Turn order.
    if (intro >= 1 && this.phase !== 'result') {
      const cur = this.battle.current;
      const list = [...(cur && cur.hp > 0 ? [cur] : []), ...this.battle.upcoming(6)];
      drawTurnOrder(ctx, list.map((f) => ({ portrait: this.head(f), enemy: f.side === 'enemy' })), t);
    }

    // Party cards slide up.
    ctx.save();
    ctx.translate(0, Math.round((1 - easeOut(intro)) * 60));
    this.battle.party.forEach((f, i) => {
      const p = this.p(f.key);
      const card: CardView = {
        name: f.name,
        accent: ACCENT[f.hero!],
        portrait: this.portrait(f.hero!),
        hp: p.shown,
        trail: p.trailHp,
        maxHp: f.maxHp,
        active: this.battle.current === f && (this.phase === 'command' || this.phase === 'target'),
        down: f.hp === 0,
        guarding: f.guarding,
        line: this.battle.line === f.key,
        skill: f.skill!.name,
        cooldown: f.cooldown,
        lift: p.lift,
        flash: p.cardFlash,
        flashColor: p.cardFlashColor,
      };
      drawCard(ctx, i, card, t);
    });
    ctx.restore();

    // Command menu over the hero's head.
    this.menuRects = [];
    if (this.phase === 'command') {
      const f = this.battle.current!;
      const p = this.p(f.key);
      const s = this.screenOf(p.homeX, p.homeY - 64);
      this.menuRects = drawMenu(ctx, s.x, s.y, f.name, ACCENT[f.hero!], this.menuItems(f), this.menuIndex, t, easeOut(this.menuAppear));
    }

    // Narration / help line above the cards.
    const line = this.phase === 'command' && this.battle.current ? this.menuHelp(this.battle.current, this.menuIndex) : this.phase === 'target' ? 'Choose a foe. Back to cancel.' : this.phase === 'result' ? '' : this.logText;
    if (line && intro >= 1) {
      ctx.fillStyle = 'rgba(6, 5, 10, 0.55)';
      ctx.fillRect(0, CARD_Y - 17, cardX(3) + CARD_W + 8, 13);
      drawText(ctx, line, 12, CARD_Y - 15, { color: this.phase === 'playing' ? TEXT : DIM, shadow: INK });
    }

    if (this.banner) {
      const b = this.banner;
      const appear = Math.min(1, b.t / 0.15) * Math.min(1, (b.life - b.t) / 0.2);
      drawBanner(ctx, b.text, b.kind, appear);
    }

    if (this.phase === 'result') {
      const msg = this.outcome === 'victory' ? 'The dead lie still again.' : this.outcome === 'fled' ? 'The company got away.' : 'Darkness takes them…';
      drawText(ctx, msg, 320, 72, { color: TEXT, shadow: INK }, 'center');
      if (this.resultTime > 0.3 && Math.floor(this.resultTime * 2.5) % 2 === 0) {
        drawText(ctx, 'PRESS CONFIRM', 320, 88, { color: GOLD, shadow: INK, top: GOLD_TOP }, 'center');
        drawIcon(ctx, 'down', 318, 100, GOLD);
      }
    }
  }

  destroy(): void {
    this.root.remove();
  }
}

/** Order heroes run in from the right (nearest the foes first). */
function heroOrder(id: HeroId): number {
  return ['aldric', 'elira', 'malachai', 'garron'].indexOf(id);
}

/** Where the eyes are (left eye; the right is 4 px over), to glint in the dark. */
const EYES: Readonly<Record<EnemyId, readonly [number, number]>> = { drowned: [17, 14], skeleton: [17, 8], wraith: [17, 9] };
