import { LOGICAL_HEIGHT as H, LOGICAL_WIDTH as W } from '../../engine/constants';
import type { InputAction } from '../../engine/input';
import { assetUrl } from '../assets';
import type { GameContext } from '../GameContext';
import { getHero } from '../heroes/heroes';
import type { HeroId } from '../heroes/heroTypes';
import type { Overlay } from '../exploration/roomHost';
import { el } from '../ui/dom';
import type { Arena } from './arena';
import { baseDamage, type Battle, type Command, type Fighter, type Outcome } from './battle';
import { BATTLE_SPRITES, battleSprite, enemySlots, FORMATION, heroSlot, strikeOffset, type ArtId, type BattleSprite } from './battleArt';
import { bannerFor, easeIn, easeInOut, easeOut, groupEvents, styleOf, Timeline, type Effect, type Step } from './choreo';
import type { DamageKind } from './combatants';
import { bayer, columnStamp, dissolveKeys, dissolved, flashStamp, glowStamp, groundStamp, shadowStamp, silhouette } from './fx/lighting';
import { Particles } from './fx/particles';
import { BattleHud, U, type CardInfo, type MenuRow, type TurnEntry } from './hud';

/** Opening: the map flashes and is wiped away (seconds). */
export const INTRO = 1.0;
/** The scene fades in, the dead take shape, the company steps up. */
export const REVEAL = 1.2;
export const OUTRO = 0.45;
/** How long a line of narration holds (confirm skips it). */
export const SAY_TIME = 1.2;

const [AX, AY] = BATTLE_SPRITES.anchor;
const ms = (n: number) => n / 1000;

/** Oath Strike, as the handoff times it (seconds from the command). */
export const OATH = {
  banner: ms(500),
  dash: [ms(150), ms(330)],
  swap: ms(330),
  impact: ms(340),
  hitStop: ms(90),
  arc: [ms(340), ms(600)],
  number: ms(360),
  ret: [ms(700), ms(1000)],
  knockback: -12,
  knockbackBack: ms(250),
} as const;

const GOLD = '#C9A961';
const AFTERIMAGE = '#5A648C';
const HOLY = '#E8B860';
const SUBTITLE: Readonly<Partial<Record<HeroId, string>>> = { aldric: 'Lord of Ashford' };
/** Resource pips on the cards. The rules have cooldowns, so they fill as the skill recharges. */
const PIPS: Readonly<Record<HeroId, { total: number; color: string; label: string; narrow: boolean }>> = {
  aldric: { total: 5, color: GOLD, label: 'Resolve', narrow: false },
  elira: { total: 4, color: '#7AB06A', label: 'Focus', narrow: false },
  malachai: { total: 10, color: '#E8D9AE', label: 'Devotion', narrow: true },
  garron: { total: 4, color: '#9AA8BC', label: 'Guard', narrow: false },
};
const KIND_NAME: Readonly<Record<DamageKind, string>> = { slash: 'SLASH', pierce: 'PIERCE', blunt: 'BLUNT', holy: 'HOLY', cold: 'COLD' };

type Phase = 'intro' | 'reveal' | 'playing' | 'command' | 'target' | 'result' | 'outro';

export interface BattleArt {
  readonly arena: Arena;
  /** Every battle sprite this fight draws (heroes, the dead in it, aldric_strike). */
  readonly sprites: ReadonlyMap<ArtId, HTMLImageElement>;
}

interface Ghost {
  readonly img: HTMLImageElement;
  readonly x: number;
  readonly y: number;
  /** Seconds since it began to fade (negative: still holding). */
  age: number;
  newest: boolean;
}

/** A combatant on the stage: its slot, how far it has moved, how it is lit. */
interface Puppet {
  readonly f: Fighter;
  readonly id: ArtId;
  readonly spr: BattleSprite;
  readonly img: HTMLImageElement;
  readonly strike: HTMLImageElement | null;
  readonly slotX: number;
  readonly slotY: number;
  /** Idle phase (seconds), so nobody bobs in step. */
  readonly phase: number;
  ox: number;
  oy: number;
  /** Knockback, separate so it eases back on its own. */
  kx: number;
  /** Light strength multiplier (the crucifix ramp, the wraith's fingers). */
  boost: number;
  /** 1 = a black shape (before the reveal). */
  dark: number;
  pose: 'idle' | 'strike';
  /** Acting: no idle bob. */
  still: boolean;
  flashAt: number;
  flashColor: string;
  flashMode: 'triple' | 'once';
  /** HP the screen shows: the rules settle at once, the screen on the beat. */
  hp: number;
  down: boolean;
  /** Dissolve progress (enemies), null while it stands. */
  die: number | null;
  readonly keys: Float32Array | null;
  readonly dissolveBuf: HTMLCanvasElement;
  /** Ember flicker per light: current factor and when it changes. */
  readonly ember: number[];
  readonly emberNext: number[];
}

interface Shot {
  readonly x0: number;
  readonly y0: number;
  readonly x1: number;
  readonly y1: number;
  readonly dur: number;
  t: number;
}

interface Vfx {
  readonly kind: 'arc' | 'column' | 'ward' | 'ring';
  readonly x: number;
  readonly y: number;
  readonly dur: number;
  readonly color: string;
  /** Column: half-width. Ring: radius. */
  readonly size: number;
  t: number;
}

/**
 * The fight screen, laid over the exploration scene (which waits beneath,
 * exactly where the fight began).
 *
 * The world is drawn straight onto the 640×360 back buffer, back to front:
 * the arena, pools of light on the ground, contact shadows (and the active
 * hero's ring), afterimages, the fighters (by feet y, then x, each at
 * slot − anchor), their glows, the effects, the fog, the vignette and the
 * screen flash. Shake moves all of that by whole pixels; the interface is
 * DOM at output resolution (see hud.ts) and never shakes.
 *
 * Hit-stop freezes game time (idle life, particles, knockback); flashes,
 * shake and the screen flash run on real time, as do the action timelines,
 * which have the hit-stop written into them.
 */
export class BattleScreen implements Overlay {
  private phase: Phase = 'intro';
  private time = 0;
  /** Game time (idle life); stops during hit-stop. */
  private clock = 0;
  /** Real time (flashes, shake, the ring). */
  private real = 0;
  private stop = 0;
  private steps: Step[] = [];
  private timeline: Timeline | null = null;
  /** Knockbacks: game time, so they hold during hit-stop. */
  private side: Timeline[] = [];
  private stepText = '';
  private readonly puppets = new Map<string, Puppet>();
  private readonly fx = new Particles(1400);
  private ghosts: Ghost[] = [];
  private shots: Shot[] = [];
  private vfx: Vfx[] = [];
  private shakeAt = -1;
  private shakeAmp = 0;
  private flash: { x: number; y: number; at: number; strength: number } | null = null;
  private grey = 0;
  private menuIndex = 0;
  private targetIndex = 0;
  private pending: Command['kind'] | null = null;
  private outcome: Outcome | null = null;
  private logText = '';
  private resultTime = 0;
  private pauseAt: number | null = null;
  private paused = false;
  private readonly motion: boolean;
  private readonly arena: Arena;
  private readonly stageBuf: HTMLCanvasElement | null = null;
  private readonly frontBuf: HTMLCanvasElement | null = null;
  private readonly mosaic: HTMLCanvasElement;

  private readonly root: HTMLElement;
  private readonly live: HTMLElement;
  private readonly hud: BattleHud;

  constructor(
    private readonly game: GameContext,
    private readonly battle: Battle,
    art: BattleArt,
    private readonly snapshot: HTMLCanvasElement | null,
    private readonly opening: string,
    private readonly onEnd: (outcome: Outcome, hp: Record<HeroId, number>) => void,
  ) {
    this.motion = game.ambientMotion;
    this.arena = art.arena;
    if (this.arena.stage) {
      this.stageBuf = canvas(W / 2, H / 2);
      this.frontBuf = canvas(W / 2, H / 2);
    }
    this.mosaic = document.createElement('canvas');

    const slots = enemySlots(battle.enemies.length);
    battle.all.forEach((f, i) => {
      const id: ArtId = f.hero ?? f.enemy!.id;
      const spr = battleSprite(id);
      const img = art.sprites.get(id);
      if (!img) throw new Error(`Battle sprite ${id} was not loaded`);
      const slot = f.hero ? heroSlot(f.hero) : slots[battle.enemies.indexOf(f)]!;
      this.puppets.set(f.key, {
        f,
        id,
        spr,
        img,
        strike: f.hero === 'aldric' ? (art.sprites.get('aldric_strike') ?? null) : null,
        slotX: slot.x,
        slotY: slot.y,
        phase: (i * 0.37 + (f.side === 'enemy' ? 0.61 : 0)) % 1.7,
        ox: 0,
        oy: 0,
        kx: 0,
        boost: 1,
        dark: f.side === 'enemy' ? 1 : 0,
        pose: 'idle',
        still: false,
        flashAt: -1,
        flashColor: '#FFFFFF',
        flashMode: 'once',
        hp: f.hp,
        down: f.side === 'party' && f.hp <= 0,
        die: null,
        keys: f.side === 'enemy' ? dissolveKeys(img, id === 'wraith' ? 'rise' : 'dark') : null,
        dissolveBuf: document.createElement('canvas'),
        ember: spr.lights.map(() => 1),
        emberNext: spr.lights.map(() => 0),
      });
    });

    this.root = el('div', { className: 'scene battle-screen', attrs: { role: 'dialog', 'aria-label': 'Battle' } });
    this.live = el('p', { className: 'sr-only', attrs: { 'aria-live': 'polite' } });
    this.root.append(this.live);
    this.hud = new BattleHud(
      this.root,
      battle.party.map((f) => this.cardOf(f)),
      (i) => {
        if (this.phase !== 'command') return;
        this.menuIndex = i;
        this.choose(i);
      },
      (i) => {
        if (this.phase === 'command' && i !== this.menuIndex) this.highlight(i);
      },
    );
    this.root.addEventListener('pointerdown', (e) => this.onPointer(e));
    this.root.addEventListener('pointermove', (e) => this.onHover(e));
    this.root.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      this.onAction('back');
    });
    game.display.ui.append(this.root);
    this.fitHud();

    if (!this.motion || !snapshot) this.startReveal();
    game.audio.sfx('battle_start');
    game.audio.playMusic('battle', 0.3);
  }

  /** For tests and the debug handle. */
  get state(): { phase: Phase; outcome: Outcome | null; log: string; actionTime: number; current: string | null } {
    return { phase: this.phase, outcome: this.outcome, log: this.logText, actionTime: this.timeline?.time ?? 0, current: this.battle.current?.key ?? null };
  }

  // ---- Debug (reference screenshots) ---------------------------------------

  /** Hide the interface, to compare the world with the reference art. */
  debugHideUi(on: boolean): void {
    this.hud.setVisible(!on);
  }

  /** Freeze the next action at `seconds` into its timeline (null: run on). */
  debugPauseAt(seconds: number | null): void {
    this.pauseAt = seconds;
    this.paused = false;
    this.hud.setPaused(false);
  }

  /** Give the current hero a command without the menu (browser checks). */
  debugCommand(cmd: Command): void {
    if (this.phase !== 'command' && this.phase !== 'target') return;
    this.run(cmd);
  }

  // ---- Layout ---------------------------------------------------------------

  private p(key: string): Puppet {
    return this.puppets.get(key)!;
  }

  private gone(p: Puppet): boolean {
    return p.die !== null && p.die >= 1;
  }

  /** Idle life: whole-pixel offsets by kind, each on its own phase. */
  private idle(p: Puppet): { x: number; y: number } {
    if (!this.motion || p.still || p.die !== null || p.down) return { x: 0, y: 0 };
    const t = this.clock + p.phase;
    switch (p.id) {
      case 'wraith':
        return { x: 0, y: Math.round(2 * Math.sin(t * 1.7)) };
      case 'skeleton':
        return { x: frac(t / 1.6) < 0.5 ? 0 : 1, y: 0 };
      case 'ghoul': {
        // A jerk up every 0.9 s, and now and then a twitch sideways.
        const n = Math.floor(t / 0.9);
        const u = frac(t / 0.9);
        const twitch = hash(n + p.slotX) < 0.35 && u < 0.12;
        return { x: twitch ? (hash(n * 7 + 3) < 0.5 ? -1 : 1) : 0, y: u < 0.16 ? -1 : 0 };
      }
      case 'drowned':
        return { x: 0, y: frac(t / 1.4) < 0.5 ? 0 : 1 };
      default:
        return { x: 0, y: frac(t / 1.2) < 0.5 ? 0 : -1 };
    }
  }

  /** Feet point now (logical pixels, unrounded). */
  private feet(p: Puppet): { x: number; y: number } {
    const i = this.idle(p);
    return { x: p.slotX + p.ox + p.kx + i.x, y: p.slotY + p.oy + i.y };
  }

  /** Top-left of the 128×128 sprite, whole pixels. */
  private origin(p: Puppet): { x: number; y: number } {
    const f = this.feet(p);
    return { x: Math.round(f.x) - AX, y: Math.round(f.y) - AY };
  }

  private box(p: Puppet): { x: number; y: number; w: number; h: number } {
    const o = this.origin(p);
    const [x0, y0, x1, y1] = p.spr.targetBox;
    return { x: o.x + x0, y: o.y + y0, w: x1 - x0, h: y1 - y0 };
  }

  private centre(p: Puppet): { x: number; y: number } {
    const b = this.box(p);
    return { x: b.x + b.w / 2, y: b.y + b.h / 2 };
  }

  private portraitOf(f: Fighter): string {
    return assetUrl(battleSprite(f.hero ?? f.enemy!.id).portrait!.file);
  }

  private cardOf(f: Fighter): CardInfo {
    const id = f.hero!;
    const p = this.puppets.get(f.key);
    const pip = PIPS[id];
    const charge = f.skill ? 1 - f.cooldown / (f.skill.cooldown + 1) : 1;
    return {
      key: f.key,
      name: f.name,
      portrait: this.portraitOf(f),
      faith: f.faith,
      hp: p?.hp ?? f.hp,
      maxHp: f.maxHp,
      active: this.battle.current === f && (this.phase === 'command' || this.phase === 'target'),
      down: p?.down ?? f.hp <= 0,
      guarding: f.guarding,
      line: this.battle.line === f.key,
      pips: { ...pip, filled: Math.round(pip.total * charge) },
    };
  }

  private refreshCards(): void {
    for (const f of this.battle.party) this.hud.updateCard(this.cardOf(f));
  }

  private refreshTurns(): void {
    const cur = this.battle.current;
    const list = [...(cur ? [cur] : []), ...this.battle.upcoming(6)];
    const entries: TurnEntry[] = list.map((f) => ({ key: f.key, portrait: this.portraitOf(f), enemy: f.side === 'enemy' }));
    this.hud.setTurns(entries);
  }

  private fitHud(): void {
    this.hud.setScale(this.game.display.viewport.scale, window.devicePixelRatio || 1);
  }

  // ---- Flow -----------------------------------------------------------------

  private startReveal(): void {
    this.phase = 'reveal';
    this.time = 0;
    const tl = new Timeline();
    for (const p of this.puppets.values()) {
      if (p.f.side === 'enemy') tl.tween(p, 'dark', 0, this.motion ? 0.35 : 0, this.motion ? 0.55 : 0.01, easeInOut);
      else if (this.motion && p.hp > 0) {
        p.ox = 40;
        tl.tween(p, 'ox', 0, 0.25 + (p.slotX - 420) * 0.0015, 0.45, easeOut);
      }
    }
    tl.hold(REVEAL);
    this.timeline = tl;
    this.say(this.opening);
    this.hud.setShown(true);
    this.refreshTurns();
  }

  update(dt: number): void {
    this.fitHud();
    if (this.paused) return;
    this.real += dt;
    this.time += dt;
    this.arena.stage?.update(dt);

    if (this.phase === 'intro') {
      if (this.time >= INTRO) this.startReveal();
      return;
    }

    // Holding confirm hurries the action along.
    const fast = this.phase === 'playing' && this.game.input.isActionHeld('confirm') ? 2 : 1;
    let adt = dt * fast;
    if (this.timeline && this.pauseAt !== null && this.phase === 'playing' && this.timeline.time + adt >= this.pauseAt) {
      // A hair past, so cues timed exactly at the pause still fire.
      adt = Math.max(0, this.pauseAt - this.timeline.time + 1e-6);
      this.paused = true;
      this.hud.setPaused(true);
    }
    this.timeline?.update(adt);

    // Game time: frozen by the hit-stop.
    let gdt = adt;
    if (this.stop > 0) {
      const used = Math.min(this.stop, gdt);
      this.stop -= used;
      gdt -= used;
    }
    this.clock += gdt;
    for (const tl of this.side) tl.update(gdt);
    this.side = this.side.filter((tl) => !tl.done);
    this.fx.update(gdt);
    for (const g of this.ghosts) g.age += gdt;
    this.ghosts = this.ghosts.filter((g) => g.age < 0.2);
    this.ghosts.forEach((g, i) => (g.newest = i === this.ghosts.length - 1));
    for (const s of this.shots) s.t += adt;
    this.shots = this.shots.filter((s) => s.t < s.dur);
    for (const v of this.vfx) v.t += adt;
    this.vfx = this.vfx.filter((v) => v.t < v.dur);
    for (const p of this.puppets.values()) {
      // One white flash, then the 600 ms dissolve.
      if (p.die !== null && p.die < 1 && this.real - p.flashAt > 0.06) p.die = Math.min(1, p.die + gdt / 0.6);
      this.flicker(p);
    }
    if (this.outcome === 'defeat') this.grey = Math.min(1, this.grey + dt * 0.8);

    if (this.paused) return;
    if (this.phase === 'reveal') {
      if (this.timeline?.done) {
        this.timeline = null;
        this.advance();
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

  /** Ember eyes: a new random strength every 120–200 ms. */
  private flicker(p: Puppet): void {
    if (p.id !== 'skeleton' && p.id !== 'drowned') return;
    for (let i = 0; i < p.ember.length; i++) {
      if (this.clock < p.emberNext[i]!) continue;
      p.ember[i] = this.motion ? 0.7 + Math.random() * 0.3 : 0.85;
      p.emberNext[i] = this.clock + 0.12 + Math.random() * 0.08;
    }
  }

  private runSteps(steps: Step[]): void {
    this.steps = steps;
    this.phase = 'playing';
    this.hud.hideMenu();
    this.hud.hideTarget();
    this.refreshCards();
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
        tl.hold(SAY_TIME);
        this.stepText = step.text;
        break;
      case 'end':
        this.say(step.text);
        this.finishFight(step.outcome, tl);
        break;
      case 'action':
        this.stageAction(step, tl);
        break;
    }
  }

  /** Next fighter: heroes wait for a command, enemies act at once. */
  private advance(): void {
    const f = this.battle.next();
    this.refreshTurns();
    if (!f) return;
    if (f.side === 'enemy') return this.runSteps(groupEvents(this.battle.enemyTurn()));
    this.phase = 'command';
    this.menuIndex = 0;
    this.say(`${f.name}'s turn.`);
    this.showMenu();
    this.refreshCards();
    this.game.audio.sfx('menu_move');
  }

  private finishFight(outcome: Outcome, tl: Timeline): void {
    this.outcome = outcome;
    // The rules revive the fallen after a win; the screen catches up.
    for (const p of this.puppets.values()) {
      if (p.f.side !== 'party') continue;
      p.hp = p.f.hp;
      if (p.f.hp > 0) p.down = false;
    }
    this.refreshCards();
    this.game.audio.sfx(outcome === 'defeat' ? 'defeat' : 'victory');
    if (outcome === 'victory') {
      const heroes = [...this.puppets.values()].filter((p) => p.f.side === 'party');
      heroes.forEach((p, i) => {
        p.still = true;
        for (let k = 0; k < 2; k++) {
          const t0 = 0.15 + i * 0.07 + k * 0.36;
          tl.tween(p, 'oy', -6, t0, 0.14, easeOut);
          tl.tween(p, 'oy', 0, t0 + 0.14, 0.14, easeIn);
        }
      });
      for (let i = 0; i < 24; i++) {
        tl.at(0.2 + i * 0.05, () => {
          const c = this.centre(heroes[i % heroes.length]!);
          this.fx.add({ x: c.x + (Math.random() - 0.5) * 50, y: c.y - Math.random() * 50, vy: -16, life: 0.9, colors: ['#FFF6D6', '#E8C878', GOLD, '#6E5630'], glow: true });
        });
      }
    }
    tl.hold(0.8);
    tl.at(0.8, () => {
      this.phase = 'result';
      this.resultTime = 0;
      const [title, line] =
        outcome === 'victory' ? ['VICTORY', 'The dead lie still again.'] : outcome === 'defeat' ? ['THE COMPANY HAS FALLEN', 'Darkness takes the field…'] : ['ESCAPED', 'The company got away.'];
      this.hud.showResult(title, line, outcome);
      this.refreshTurns();
    });
  }

  // ---- Staging ----------------------------------------------------------------

  private stageAction(step: Extract<Step, { kind: 'action' }>, tl: Timeline): void {
    const act = step.act;
    const a = this.p(act.actor);
    const style = styleOf(a.f, act.move);
    const kind = this.kindOf(a.f, act.move);
    const banner = bannerFor(act, a.f);
    this.say(act.text, banner);
    if (banner) this.hud.showBanner(banner, a.f.side === 'enemy' ? 'enemy' : 'skill', OATH.banner * 1000);
    const targets = act.targets.map((k) => this.p(k));
    const t = targets[0];
    const effects = step.effects;
    a.still = true;

    switch (style) {
      case 'oath':
        if (t) this.dashStrike(tl, a, t, effects, true);
        break;
      case 'melee':
      case 'bash':
      case 'drag': {
        if (!t) break;
        if (a.f.hero === 'aldric') {
          this.dashStrike(tl, a, t, effects, false);
          break;
        }
        // Garron's spear lunge (40 px); the dead lunge 30 px at the company.
        const dir = a.f.side === 'party' ? -1 : 1;
        const reach = a.f.hero === 'garron' ? 40 : 30;
        const heavy = style !== 'melee';
        const wind = heavy ? 0.22 : 0.14;
        tl.tween(a, 'ox', -dir * 3, 0, wind, easeOut);
        tl.at(wind, () => this.game.audio.sfx('dash'));
        tl.tween(a, 'ox', dir * reach, wind, 0.12, easeIn);
        const hit = wind + 0.12;
        this.land(tl, effects, () => hit, kind, a, heavy ? 1.3 : 1);
        if (style === 'drag') tl.at(hit + 0.02, () => this.splash(t));
        tl.tween(a, 'ox', 0, hit + 0.3, 0.25, easeOut);
        tl.hold(hit + 0.62);
        break;
      }
      case 'rake':
      case 'chill': {
        if (!t) break;
        // The wraith glides (no float), its fingers brighten, the cold lands.
        tl.tween(a, 'boost', 1.9, 0, 0.3, easeIn);
        tl.at(0.05, () => this.game.audio.sfx('wraith_hiss'));
        tl.tween(a, 'ox', style === 'rake' ? 40 : 14, 0.1, 0.32, easeInOut);
        for (let k = 0.16; k < 0.42; k += 0.06) tl.at(k, () => this.ghost(a));
        const hit = 0.44;
        if (style === 'chill') {
          for (let i = 0; i <= 10; i++) {
            tl.at(0.2 + i * 0.022, () => {
              const from = this.feet(a);
              const to = this.feet(t);
              const x = from.x + ((to.x - from.x) * i) / 10;
              const y = a.slotY + ((t.slotY - a.slotY) * i) / 10;
              this.fx.burst(this.motion ? 4 : 2, x, y - 2, { speed: [20, 60], angle: [-Math.PI * 0.85, -Math.PI * 0.15], life: [0.3, 0.6], colors: ['#FFFFFF', '#9FD0F4', '#4A88B0'], ay: 90, glow: true, floor: y });
            });
          }
        }
        this.land(tl, effects, () => hit, kind, a, 1);
        tl.tween(a, 'boost', 1, hit + 0.1, 0.3, easeOut);
        tl.tween(a, 'ox', 0, hit + 0.25, 0.35, easeInOut);
        tl.hold(hit + 0.66);
        break;
      }
      case 'arrow': {
        if (!t) break;
        tl.tween(a, 'ox', 2, 0, 0.18, easeOut);
        tl.at(0.2, () => {
          const o = this.origin(a);
          const c = this.centre(t);
          this.shots.push({ x0: o.x + 46, y0: o.y + 40, x1: c.x, y1: c.y, dur: 0.18, t: 0 });
          this.game.audio.sfx('arrow');
        });
        tl.tween(a, 'ox', 0, 0.3, 0.2, easeOut);
        this.land(tl, effects, () => 0.38, kind, a, 0.8);
        tl.hold(0.9);
        break;
      }
      case 'volley': {
        tl.tween(a, 'ox', 2, 0, 0.14, easeOut);
        for (let i = 0; i < 3; i++) {
          tl.at(0.14 + i * 0.07, () => {
            const o = this.origin(a);
            this.shots.push({ x0: o.x + 46, y0: o.y + 40, x1: o.x - 60 - i * 30, y1: -20, dur: 0.2, t: 0 });
            this.game.audio.sfx('arrow');
          });
        }
        tl.tween(a, 'ox', 0, 0.36, 0.14, easeOut);
        targets.forEach((tp, i) => {
          for (let k = 0; k < 3; k++) {
            tl.at(0.5 + i * 0.12 + k * 0.04, () => {
              const c = this.centre(tp);
              const x = c.x + (k - 1) * 9;
              this.shots.push({ x0: x + 40, y0: -12, x1: x, y1: c.y + (k - 1) * 6, dur: 0.16, t: 0 });
            });
          }
        });
        const order = targets.map((p) => p.f.key);
        this.land(tl, effects, (e) => 0.66 + Math.max(0, order.indexOf(e.target)) * 0.12, kind, a, 0.7);
        tl.hold(0.66 + targets.length * 0.12 + 0.55);
        break;
      }
      case 'orb': {
        if (!t) break;
        this.holyRamp(tl, a);
        tl.at(0.42, () => this.column(t));
        this.land(tl, effects, () => 0.56, kind, a, 1);
        tl.tween(a, 'boost', 1, 0.75, 0.3, easeOut);
        tl.hold(1.05);
        break;
      }
      case 'prayer': {
        this.holyRamp(tl, a);
        targets.forEach((h, i) => {
          for (let k = 0; k < 8; k++) {
            tl.at(0.4 + i * 0.06 + k * 0.03, () => {
              const b = this.box(h);
              this.fx.add({ x: b.x + Math.random() * b.w, y: b.y + b.h - Math.random() * 20, vy: -24 - Math.random() * 16, life: 0.9, colors: ['#FFF6D6', '#E8D9AE', HOLY, '#6E5630'], glow: true });
            });
          }
        });
        const order = targets.map((p) => p.f.key);
        this.land(tl, effects, (e) => 0.55 + Math.max(0, order.indexOf(e.target)) * 0.09, kind, a, 1);
        tl.tween(a, 'boost', 1, 0.95, 0.3, easeOut);
        tl.hold(1.3);
        break;
      }
      case 'line': {
        tl.tween(a, 'ox', -8, 0, 0.18, easeOut);
        tl.at(0.22, () => {
          this.shake(2);
          this.vfx.push({ kind: 'ward', x: 505, y: 292, dur: 0.7, color: GOLD, size: 0, t: 0 });
          this.dust(this.feet(a), 12);
          this.game.audio.sfx('hit_heavy');
          this.refreshCards();
        });
        tl.tween(a, 'ox', 0, 0.6, 0.25, easeInOut);
        tl.hold(1.0);
        break;
      }
      case 'defend': {
        tl.tween(a, 'ox', 4, 0, 0.12, easeOut);
        tl.at(0.06, () => {
          this.flashPuppet(a, '#9AB8E8', 'once');
          this.vfx.push({ kind: 'ring', x: Math.round(this.feet(a).x), y: a.slotY, dur: 0.4, color: '#9AB8E8', size: 22, t: 0 });
          this.game.audio.sfx('shield');
          this.refreshCards();
        });
        tl.tween(a, 'ox', 0, 0.45, 0.2, easeInOut);
        tl.hold(0.75);
        break;
      }
      case 'flee': {
        const away = this.battle.outcome === 'fled';
        const heroes = [...this.puppets.values()].filter((p) => p.f.side === 'party' && !p.down);
        heroes.forEach((p, i) => {
          p.still = true;
          tl.tween(p, 'ox', away ? 220 : 26, 0.05 + i * 0.05, away ? 0.55 : 0.3, easeIn);
        });
        if (!away) {
          const foes = [...this.puppets.values()].filter((p) => p.f.side === 'enemy' && p.die === null);
          foes.forEach((p, i) => {
            tl.tween(p, 'ox', 30, 0.35 + i * 0.04, 0.18, easeIn);
            tl.tween(p, 'ox', 0, 0.9, 0.3, easeInOut);
          });
          heroes.forEach((p) => tl.tween(p, 'ox', 0, 0.55, 0.3, easeOut));
          tl.at(0.55, () => this.shake(2));
          tl.at(1.2, () => heroes.forEach((p) => (p.still = false)));
        }
        tl.hold(away ? 0.8 : 1.2);
        break;
      }
    }
    tl.at(tl.duration, () => {
      a.still = false;
      a.pose = 'idle';
    });
  }

  /**
   * Aldric's dash and strike, timed as the handoff's Oath Strike: dash
   * 150–330 ms (ease-in quad, then linear), afterimages every 60 ms, the
   * strike frame at 330, impact at 340 (hit-stop, flash, knockback, shake,
   * screen flash), the slash arc to 600, the number at 360, back from 700.
   */
  private dashStrike(tl: Timeline, a: Puppet, t: Puppet, effects: readonly Effect[], oath: boolean): void {
    const toX = t.slotX + strikeOffset() - a.slotX;
    const toY = t.slotY - a.slotY;
    const [d0, d1] = OATH.dash;
    tl.tween(a, 'ox', 3, 0, d0, easeOut);
    tl.at(d0, () => this.game.audio.sfx('dash'));
    tl.tween(a, 'ox', toX, d0, d1 - d0, dashEase);
    tl.tween(a, 'oy', toY, d0, d1 - d0, dashEase);
    for (let k = d0 + 0.06; k < d1 - 0.001; k += 0.06) tl.at(k, () => this.ghost(a, d1 - k));
    tl.at(OATH.swap, () => (a.pose = 'strike'));
    tl.at(OATH.impact, () => {
      this.vfx.push({ kind: 'arc', x: t.slotX - 2, y: t.slotY - 40, dur: OATH.arc[1] - OATH.arc[0], color: oath ? 'oath' : 'steel', size: 0, t: 0 });
    });
    this.land(tl, effects, () => OATH.impact, oath ? 'holy' : 'slash', a, oath ? 1.6 : 1.1, oath);
    tl.at(OATH.ret[0], () => (a.pose = 'idle'));
    tl.tween(a, 'ox', 0, OATH.ret[0], OATH.ret[1] - OATH.ret[0], easeOut);
    tl.tween(a, 'oy', 0, OATH.ret[0], OATH.ret[1] - OATH.ret[0], easeOut);
    tl.hold(OATH.ret[1] + 0.08);
  }

  /** Malachai raises the crucifix: its light ramps to k 2.0. */
  private holyRamp(tl: Timeline, a: Puppet): void {
    const base = a.spr.lights[0]?.k ?? 1;
    tl.tween(a, 'boost', 2 / base, 0, 0.38, easeIn);
    tl.at(0.1, () => this.game.audio.sfx('holy_chime'));
  }

  /** What kind of blow a move deals (for sparks and sounds). */
  private kindOf(f: Fighter, move: string): DamageKind {
    if (move === 'oath_strike' || move === 'prayer') return 'holy';
    if (move === 'volley') return 'pierce';
    if (move === 'special') return f.enemy!.special.kind;
    return f.enemy ? f.enemy.blow.kind : f.weapon;
  }

  /**
   * Land each effect: a hit's impact at `when(hit)` and its number 20 ms
   * later; the fall that follows a beat after; heals on their own beats.
   */
  private land(tl: Timeline, effects: readonly Effect[], when: (e: Effect) => number, kind: DamageKind, actor: Puppet, power: number, oath = false): void {
    let last = 0;
    for (const e of effects) {
      const at = e.kind === 'fall' ? last + 0.16 : when(e);
      last = at;
      if (e.kind === 'hit') {
        tl.at(at, () => this.impact(e, kind, actor, power, oath));
        tl.at(at + (OATH.number - OATH.impact), () => this.number(e));
      } else tl.at(at, () => this.apply(e));
    }
  }

  /** The blow connects: hit-stop, flash, knockback, shake, sparks. */
  private impact(e: Extract<Effect, { kind: 'hit' }>, kind: DamageKind, actor: Puppet, power: number, oath: boolean): void {
    const p = this.p(e.target);
    const away = p.f.side === 'enemy' ? -1 : 1;
    const heavy = oath || e.crit;
    this.stop = Math.max(this.stop, heavy ? OATH.hitStop : 0.05);
    const undead = p.f.side === 'enemy';
    // White, but the wraith's cold flashes ice-blue and Malachai's light burns the dead gold-white.
    const color = actor.id === 'wraith' ? '#9FD0F4' : actor.id === 'malachai' && undead ? '#FFF2C8' : '#FFFFFF';
    this.flashPuppet(p, color, heavy || power >= 1 ? 'triple' : 'once');
    p.kx = away * (heavy ? -OATH.knockback : Math.round(6 * power));
    this.side.push(new Timeline().tween(p, 'kx', 0, 0, OATH.knockbackBack, easeOut));
    this.shake(heavy ? 2 : 1);
    const c = this.centre(p);
    if (heavy) this.screenFlash(c.x, c.y, 0.22);
    this.sparks(p, kind, c.x, c.y, away, heavy ? 30 : 14);
    this.game.audio.sfx('hit_heavy');
    p.hp = Math.max(0, p.hp - e.amount);
    if (p.f.side === 'party') this.refreshCards();
    const tag = e.crit ? ' Critical!' : e.effect === 'weak' ? ' It burns!' : e.effect === 'resist' ? ' Barely scratched.' : '';
    this.live.textContent = `${p.f.name} takes ${e.amount}.${tag}`;
  }

  /** The number pops at the top centre of the target box. */
  private number(e: Extract<Effect, { kind: 'hit' }>): void {
    const p = this.p(e.target);
    const o = this.origin(p);
    const [x0, y0, x1] = p.spr.targetBox;
    const kind = e.effect === 'weak' ? 'weak' : e.effect === 'resist' ? 'resist' : e.crit ? 'crit' : 'hit';
    const tag = e.crit ? 'CRITICAL' : e.effect === 'weak' ? 'WEAK' : e.effect === 'resist' ? 'RESIST' : null;
    this.hud.float(o.x + (x0 + x1) / 2, o.y + y0, String(e.amount), kind, tag);
  }

  private apply(e: Exclude<Effect, { kind: 'hit' }>): void {
    const p = this.p(e.target);
    if (e.kind === 'heal') {
      p.hp = Math.min(p.f.maxHp, (p.down ? 0 : p.hp) + e.amount);
      p.down = false;
      this.flashPuppet(p, '#E8D9AE', 'once');
      const o = this.origin(p);
      const [x0, y0, x1] = p.spr.targetBox;
      this.hud.float(o.x + (x0 + x1) / 2, o.y + y0, `+${e.amount}`, 'heal', null);
      this.game.audio.sfx('heal');
      this.refreshCards();
      return;
    }
    // A fall: one white flash, then the dissolve (enemies) or the dark (heroes).
    this.say(e.text);
    p.hp = 0;
    this.flashPuppet(p, '#FFFFFF', 'once');
    if (p.f.side === 'enemy') {
      p.die = 0;
      const c = this.centre(p);
      if (p.id === 'skeleton') {
        this.shards(c.x, c.y, p.slotY, 8, -1);
        this.game.audio.sfx('bone_shatter');
      } else this.game.audio.sfx(p.id === 'wraith' ? 'wraith_hiss' : 'fall');
    } else {
      p.down = true;
      this.game.audio.sfx('fall');
      this.refreshCards();
    }
  }

  // ---- Effects --------------------------------------------------------------

  private flashPuppet(p: Puppet, color: string, mode: Puppet['flashMode']): void {
    p.flashAt = this.real;
    p.flashColor = color;
    p.flashMode = mode;
  }

  /** Is the silhouette flash on now? Triple: 2 frames on, 2 off, 2 on. */
  private flashOn(p: Puppet): boolean {
    if (p.flashAt < 0) return false;
    const f = Math.floor((this.real - p.flashAt) * 60);
    return p.flashMode === 'triple' ? f < 2 || (f >= 4 && f < 6) : f < 3;
  }

  /** An afterimage where `p` is now; it holds for `hold` seconds, then fades. */
  private ghost(p: Puppet, hold = 0): void {
    if (!this.motion) return;
    const o = this.origin(p);
    this.ghosts.push({ img: p.pose === 'strike' && p.strike ? p.strike : p.img, x: o.x, y: o.y, age: -hold, newest: true });
  }

  private shake(amp: number): void {
    if (!this.motion) return;
    this.shakeAt = this.real;
    this.shakeAmp = amp;
  }

  /** 6 steps over 180 ms, whole pixels. */
  private shakeOffset(): { x: number; y: number } {
    if (this.shakeAt < 0) return { x: 0, y: 0 };
    const step = Math.floor((this.real - this.shakeAt) / 0.03);
    if (step >= 6) return { x: 0, y: 0 };
    const pat = [[2, 0], [-2, 1], [1, -2], [-2, -1], [2, 1], [-1, 0]] as const;
    const [x, y] = pat[step]!;
    const k = this.shakeAmp / 2;
    return { x: Math.round(x * k), y: Math.round(y * k) };
  }

  private screenFlash(x: number, y: number, strength: number): void {
    if (!this.motion) return;
    this.flash = { x: Math.round(x), y: Math.round(y), at: this.real, strength };
  }

  private column(t: Puppet): void {
    const f = this.feet(t);
    this.vfx.push({ kind: 'column', x: Math.round(f.x), y: t.slotY, dur: 0.45, color: HOLY, size: 9, t: 0 });
    this.game.audio.sfx('holy_chime');
  }

  private dust(at: { x: number; y: number }, n: number): void {
    this.fx.burst(this.motion ? n : Math.ceil(n / 2), at.x, at.y - 1, { speed: [16, 60], angle: [-Math.PI, 0], life: [0.3, 0.6], colors: ['#5A6358', '#3E4640', '#262C28'], ay: 90, drag: 0.1, front: false, floor: at.y });
  }

  private splash(t: Puppet): void {
    const f = this.feet(t);
    this.fx.burst(this.motion ? 26 : 10, f.x, f.y - 2, { speed: [40, 120], angle: [-Math.PI * 0.9, -Math.PI * 0.1], life: [0.4, 0.8], colors: ['#D8F0FF', '#6A9AB8', '#2A4A62', '#16283A'], ay: 320, floor: f.y + 2 });
    this.game.audio.sfx('splash');
  }

  /** Bone shards with gravity, bouncing on the ground, gone in 400 ms. */
  private shards(x: number, y: number, floor: number, n: number, dir: number): void {
    const fan: [number, number] = dir < 0 ? [-Math.PI * 1.05, -Math.PI * 0.35] : [-Math.PI * 0.65, Math.PI * 0.05];
    this.fx.burst(n, x, y, { speed: [60, 150], angle: fan, life: [0.4, 0.4], colors: ['#E8E0C8', '#C8BCA0', '#8C8270'], size: 2, ay: 520, floor });
  }

  private sparks(p: Puppet, kind: DamageKind, x: number, y: number, away: number, n: number): void {
    const m = this.motion ? 1 : 0.5;
    const fan: [number, number] = away < 0 ? [Math.PI * 0.7, Math.PI * 1.35] : [-Math.PI * 0.35, Math.PI * 0.3];
    const colors = kind === 'holy' ? ['#FFF6D6', '#E8C878', GOLD] : kind === 'cold' ? ['#FFFFFF', '#9FD0F4', '#4A88B0'] : ['#FFF6D6', '#F0D8A0', '#B08850'];
    this.fx.burst(Math.ceil(n * m), x, y, { speed: [70, 190], angle: fan, life: [0.4, 0.4], colors, glow: true, streak: 3, ay: 380, drag: 0.08 });
    if (p.id === 'skeleton') this.shards(x, y, p.slotY, Math.ceil(6 * m), away);
    else if (p.id === 'ghoul' || p.id === 'drowned') this.fx.burst(Math.ceil(6 * m), x, y, { speed: [40, 110], angle: fan, life: [0.4, 0.4], colors: ['#4A5A3A', '#2E3826', '#1A2016'], size: 2, ay: 480, floor: p.slotY });
    else if (p.id === 'wraith') this.fx.burst(Math.ceil(8 * m), x, y, { speed: [10, 40], life: [0.5, 0.8], colors: ['#9FD0F4', '#4A6A88', '#22303E'], glow: true, ay: -20 });
  }

  // ---- Commands -------------------------------------------------------------

  private menuRows(f: Fighter): MenuRow[] {
    const skill = f.skill!;
    const ready = this.battle.canUseSkill(f);
    const wait = `${f.cooldown} turn${f.cooldown > 1 ? 's' : ''}`;
    return [
      { label: 'Attack', note: '', disabled: false, help: 'Strike one foe.' },
      { label: skill.name, note: ready ? 'Ready' : wait, disabled: !ready, help: ready ? skill.help : `${skill.help} Ready in ${wait}.` },
      { label: 'Guard', note: '', disabled: false, help: 'Half damage until this hero’s next turn.' },
      { label: 'Items', note: '0', disabled: true, help: 'The company carries nothing it can use in a fight.' },
      { label: 'Flee', note: '', disabled: false, help: 'Try to break away from the fight.' },
    ];
  }

  private showMenu(): void {
    const f = this.battle.current!;
    const p = this.p(f.key);
    // Aldric's sits where the reference has it; the others left of their sprite.
    const right = f.hero === 'aldric' ? 1240 : (p.slotX - AX + p.spr.bounds[0]) * U - 24;
    this.hud.showMenu(f.name, SUBTITLE[f.hero!] ?? getHero(f.hero!).class, this.menuRows(f), this.menuIndex, right, 250);
  }

  private highlight(i: number): void {
    const n = 5;
    const next = (i + n) % n;
    if (next !== this.menuIndex) this.game.audio.sfx('menu_move');
    this.menuIndex = next;
    this.hud.setMenuIndex(next);
    const f = this.battle.current;
    if (f) {
      const row = this.menuRows(f)[next]!;
      this.live.textContent = `${row.label}: ${row.help}`;
    }
  }

  private choose(i: number): void {
    if (this.phase !== 'command') return;
    const f = this.battle.current!;
    const row = this.menuRows(f)[i]!;
    if (row.disabled) {
      this.game.audio.sfx('menu_no');
      return;
    }
    this.game.audio.sfx('menu_confirm');
    const kind = (['attack', 'skill', 'defend', 'items', 'flee'] as const)[i]!;
    if (kind === 'items') return;
    if (kind === 'attack' || (kind === 'skill' && f.skill!.target === 'enemy')) {
      this.pending = kind;
      this.phase = 'target';
      this.targetIndex = Math.max(0, Math.min(this.targetIndex, this.targets.length - 1));
      this.showTarget();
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
    return this.battle.living('enemy').sort((a, b) => this.p(a.key).slotX - this.p(b.key).slotX || this.p(a.key).slotY - this.p(b.key).slotY);
  }

  private pickTarget(i: number): void {
    const t = this.targets;
    if (!t.length) return;
    this.targetIndex = (i + t.length) % t.length;
    this.game.audio.sfx('menu_move');
    this.showTarget();
  }

  private showTarget(): void {
    const t = this.targets[this.targetIndex];
    if (!t) return;
    const p = this.p(t.key);
    const [x0, y0, x1, y1] = p.spr.targetBox;
    const ox = p.slotX - AX;
    const oy = p.slotY - AY;
    const chips = (Object.entries(t.resist) as Array<[DamageKind, number]>)
      .filter(([, m]) => m !== 1)
      .sort((a, b) => b[1] - a[1])
      .map(([k, m]) => ({ text: `${m > 1 ? 'WEAK' : 'RESIST'} · ${KIND_NAME[k]}`, weak: m > 1 }));
    this.hud.showTarget({ x: ox + x0, y: oy + y0, w: x1 - x0, h: y1 - y0, name: t.name, chips, hp: t.hp, maxHp: t.maxHp });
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
    this.game.audio.sfx('menu_confirm');
    this.run(this.pending === 'attack' ? { kind: 'attack', target: t.key } : { kind: 'skill', target: t.key });
  }

  private backToMenu(): void {
    this.phase = 'command';
    this.pending = null;
    this.hud.hideTarget();
    this.game.audio.sfx('menu_back');
    this.say(`${this.battle.current!.name}'s turn.`);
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
      else if (action === 'back') this.backToMenu();
    } else if (this.phase === 'result' && action === 'confirm') {
      this.leave();
    } else if (this.phase === 'playing' && action === 'confirm') {
      // Skip the rest of a line of narration.
      if (this.timeline && this.stepText) this.timeline.finish();
    }
  }

  onKey(e: KeyboardEvent): boolean {
    // M (map) and the debug keys do nothing mid-fight.
    return e.code === 'KeyM' || e.code === 'F6' || e.code === 'F7' || e.code === 'Tab';
  }

  private leave(): void {
    if (this.phase !== 'result' || this.resultTime < 0.3) return;
    this.phase = 'outro';
    this.time = 0;
  }

  /** The foe under a logical point, by its target box. */
  private foeAt(x: number, y: number): number {
    return this.targets.findIndex((f) => {
      const b = this.box(this.p(f.key));
      return x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h;
    });
  }

  private onHover(e: PointerEvent): void {
    if (this.phase !== 'target') return;
    const p = this.game.display.clientToLogical(e.clientX, e.clientY);
    const i = this.foeAt(p.x, p.y);
    if (i >= 0 && i !== this.targetIndex) this.pickTarget(i);
  }

  private onPointer(e: PointerEvent): void {
    if (e.button === 2) return;
    if ((e.target as Element | null)?.closest('.bt-menu')) return;
    if (this.phase === 'result') return this.leave();
    if (this.phase === 'playing') return this.onAction('confirm');
    const p = this.game.display.clientToLogical(e.clientX, e.clientY);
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

  private say(text: string, highlight: string | null = null): void {
    this.logText = text;
    this.live.textContent = text;
    this.hud.setLog(text, highlight);
  }

  // ---- Drawing --------------------------------------------------------------

  render(ctx: CanvasRenderingContext2D): void {
    ctx.save();
    ctx.imageSmoothingEnabled = false;
    if (this.phase === 'intro') {
      this.renderIntro(ctx);
      ctx.restore();
      return;
    }
    // Shake moves the world by whole pixels; the edge it uncovers is black.
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, W, H);
    const s = this.shakeOffset();
    ctx.translate(s.x, s.y);
    this.drawArena(ctx);
    const order = [...this.puppets.values()]
      .filter((p) => !this.gone(p))
      .map((p) => ({ p, f: this.feet(p) }))
      .sort((a, b) => Math.round(a.f.y) - Math.round(b.f.y) || a.f.x - b.f.x)
      .map((o) => o.p);
    this.drawGroundLights(ctx, order);
    this.drawShadows(ctx, order);
    this.drawRing(ctx);
    this.drawGhosts(ctx);
    for (const p of order) this.drawPuppet(ctx, p);
    this.drawGlows(ctx, order);
    this.drawVfx(ctx);
    this.fx.draw(ctx, false);
    this.fx.draw(ctx, true);
    this.drawShots(ctx);
    if (this.arena.stage && this.frontBuf) {
      const g = this.frontBuf.getContext('2d')!;
      g.clearRect(0, 0, this.frontBuf.width, this.frontBuf.height);
      this.arena.stage.drawFront(g, 0, false);
      ctx.drawImage(this.frontBuf, 0, 0, W / 2, H / 2, 0, 0, W, H);
    }
    ctx.drawImage(this.arena.fog, 0, 0);
    ctx.drawImage(this.arena.vignette, 0, 0);
    if (this.grey > 0) {
      ctx.globalAlpha = this.grey;
      ctx.globalCompositeOperation = 'saturation';
      ctx.fillStyle = '#808080';
      ctx.fillRect(-4, -4, W + 8, H + 8);
      ctx.globalCompositeOperation = 'source-over';
      ctx.fillStyle = 'rgba(60, 0, 0, 0.3)';
      ctx.fillRect(-4, -4, W + 8, H + 8);
      ctx.globalAlpha = 1;
    }
    this.drawScreenFlash(ctx);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    if (this.phase === 'reveal') {
      const a = 1 - Math.min(1, this.time / 0.35);
      if (a > 0) {
        ctx.globalAlpha = a;
        ctx.fillStyle = '#000';
        ctx.fillRect(0, 0, W, H);
      }
    } else if (this.phase === 'outro') {
      ctx.globalAlpha = Math.min(1, this.time / OUTRO);
      ctx.fillStyle = '#000';
      ctx.fillRect(0, 0, W, H);
    }
    ctx.restore();
  }

  private drawArena(ctx: CanvasRenderingContext2D): void {
    if (this.arena.backdrop) {
      ctx.drawImage(this.arena.backdrop, 0, 0);
      return;
    }
    const buf = this.stageBuf!;
    this.arena.stage!.drawBack(buf.getContext('2d')!, 0);
    ctx.drawImage(buf, 0, 0, W / 2, H / 2, 0, 0, W, H);
  }

  /** The light's strength now: pulses, ember flicker, the ramp; dies with its owner. */
  private lightK(p: Puppet, base: number, i: number): number {
    if (p.down) return 0;
    const t = this.clock + p.phase;
    let k = base * p.boost;
    if (p.id === 'malachai') k *= this.motion ? 0.875 + 0.125 * Math.sin((t / 2.4) * Math.PI * 2) : 0.9;
    else if (p.id === 'wraith') k *= this.motion ? 0.9 + 0.1 * Math.sin((t / 1.9) * Math.PI * 2) : 0.9;
    else if (i >= 0) k *= p.ember[i] ?? 1;
    if (p.die !== null) k *= 1 - p.die;
    return k * (1 - p.dark);
  }

  private drawGroundLights(ctx: CanvasRenderingContext2D, order: readonly Puppet[]): void {
    ctx.globalCompositeOperation = 'lighter';
    for (const p of order) {
      const gl = p.spr.groundLight;
      if (!gl) continue;
      const k = this.lightK(p, gl.k, -1);
      if (k <= 0.01) continue;
      const cx = Math.round(this.feet(p).x) + gl.dx;
      const cy = p.slotY + gl.dy;
      const s = groundStamp(cx, cy, gl.w, gl.color, k);
      ctx.drawImage(s.canvas, cx - s.ox, cy - s.oy);
    }
    ctx.globalCompositeOperation = 'source-over';
  }

  private drawShadows(ctx: CanvasRenderingContext2D, order: readonly Puppet[]): void {
    for (const p of order) {
      let w = p.spr.shadowWidth;
      if (p.id === 'wraith' && this.motion && !p.still && p.die === null) {
        // 4 px narrower at the top of the float.
        const y = Math.round(2 * Math.sin((this.clock + p.phase) * 1.7));
        w -= Math.round(((2 - y) / 4) * 4);
      }
      const s = shadowStamp(w);
      ctx.globalAlpha = p.die !== null ? 1 - p.die : 1;
      ctx.drawImage(s.canvas, Math.round(p.slotX + p.ox + p.kx) - s.ox, p.slotY - s.oy);
    }
    ctx.globalAlpha = 1;
  }

  /** Dotted gold ring under the hero whose turn it is: 2×1 dots every 12°, turning 12° each 150 ms. */
  private drawRing(ctx: CanvasRenderingContext2D): void {
    if (this.phase !== 'command' && this.phase !== 'target') return;
    const f = this.battle.current;
    if (!f || f.side !== 'party') return;
    const p = this.p(f.key);
    const cx = Math.round(p.slotX + p.ox);
    const cy = p.slotY;
    const rot = this.motion ? Math.floor(this.real / 0.15) * 12 : 0;
    ctx.fillStyle = GOLD;
    for (let d = 0; d < 360; d += 12) {
      const a = ((d + rot) * Math.PI) / 180;
      ctx.fillRect(Math.round(cx + Math.cos(a) * 26) - 1, Math.round(cy + Math.sin(a) * 7), 2, 1);
    }
  }

  /** Afterimages: rgb(90,100,140), alpha 40 (the newest) and 22, fading over 200 ms. */
  private drawGhosts(ctx: CanvasRenderingContext2D): void {
    for (const g of this.ghosts) {
      const a = (g.newest ? 40 : 22) * Math.min(1, Math.max(0, 1 - g.age / 0.2));
      ctx.globalAlpha = a / 255;
      ctx.drawImage(silhouette(g.img, AFTERIMAGE), g.x, g.y);
    }
    ctx.globalAlpha = 1;
  }

  private drawPuppet(ctx: CanvasRenderingContext2D, p: Puppet): void {
    const o = this.origin(p);
    const img = p.pose === 'strike' && p.strike ? p.strike : p.img;
    const dissolving = p.die !== null && p.die > 0;
    const shown = dissolving ? dissolved(img, p.keys!, p.die!, p.dissolveBuf) : img;
    ctx.drawImage(shown, o.x, o.y);
    if (p.dark > 0) {
      ctx.globalAlpha = p.dark;
      ctx.drawImage(silhouette(img, '#05060A'), o.x, o.y);
    }
    if (p.down) {
      // Fallen: the hero sinks into the dark.
      ctx.globalAlpha = 0.6;
      ctx.drawImage(silhouette(img, '#08080F'), o.x, o.y);
    }
    ctx.globalAlpha = 1;
    if (this.flashOn(p) && !dissolving) ctx.drawImage(silhouette(img, p.flashColor), o.x, o.y);
  }

  /** Sprite lights (eyes, the crucifix, the wraith's hands): dithered, added. */
  private drawGlows(ctx: CanvasRenderingContext2D, order: readonly Puppet[]): void {
    ctx.globalCompositeOperation = 'lighter';
    for (const p of order) {
      // The strike frame moves the hands; lights belong to the idle frame.
      if (!p.spr.lights.length || p.pose === 'strike') continue;
      const o = this.origin(p);
      p.spr.lights.forEach((l, i) => {
        const k = this.lightK(p, l.k, i);
        if (k <= 0.01) return;
        const cx = o.x + l.x;
        const cy = o.y + l.y;
        const s = glowStamp(cx, cy, l.r, l.color, k);
        ctx.drawImage(s.canvas, cx - s.ox, cy - s.oy);
      });
    }
    ctx.globalCompositeOperation = 'source-over';
  }

  private drawVfx(ctx: CanvasRenderingContext2D): void {
    for (const v of this.vfx) {
      const p = v.t / v.dur;
      switch (v.kind) {
        case 'arc':
          drawSlashArc(ctx, v.x, v.y, p, v.color === 'oath');
          break;
        case 'column': {
          // Falls from the top in 120 ms, holds, fades.
          const fall = Math.min(1, v.t / 0.12);
          const h = Math.max(4, Math.round(v.y * easeIn(fall)));
          const k = p < 0.45 ? 1 : 1 - (p - 0.45) / 0.55;
          if (k <= 0) break;
          const s = columnStamp(v.x, h, v.size, h, v.color, k);
          ctx.globalCompositeOperation = 'lighter';
          ctx.drawImage(s.canvas, v.x - s.ox, h - s.oy);
          if (fall >= 1) {
            const g = groundStamp(v.x, v.y, 34, v.color, 0.9 * k);
            ctx.drawImage(g.canvas, v.x - g.ox, v.y - g.oy);
          }
          ctx.globalCompositeOperation = 'source-over';
          break;
        }
        case 'ward':
        case 'ring': {
          const rx = v.kind === 'ward' ? 118 : v.size + Math.round(10 * easeOut(p));
          const ry = v.kind === 'ward' ? 30 : Math.round(rx * 0.27);
          ctx.fillStyle = v.color;
          ctx.globalAlpha = 1 - p;
          const step = v.kind === 'ward' ? 4 : 12;
          for (let d = 0; d < 360; d += step) {
            const a = ((d + p * 40) * Math.PI) / 180;
            ctx.fillRect(Math.round(v.x + Math.cos(a) * rx), Math.round(v.y + Math.sin(a) * ry), 2, 1);
          }
          ctx.globalAlpha = 1;
          break;
        }
      }
    }
    // Hold the Line: a faint gold ward in front of the company while it lasts.
    if (this.battle.line && this.phase !== 'result' && this.phase !== 'outro') {
      ctx.fillStyle = GOLD;
      ctx.globalAlpha = 0.45;
      const rot = this.motion ? (Math.floor(this.real / 0.2) * 4) % 8 : 0;
      for (let d = 96; d <= 264; d += 8) {
        const a = ((d + rot) * Math.PI) / 180;
        ctx.fillRect(Math.round(505 + Math.cos(a) * 118), Math.round(292 + Math.sin(a) * 30), 1, 1);
      }
      ctx.globalAlpha = 1;
    }
  }

  /** Arrows: a 1 px shaft and a 3 px head. */
  private drawShots(ctx: CanvasRenderingContext2D): void {
    for (const s of this.shots) {
      const u = Math.min(1, s.t / s.dur);
      const x = s.x0 + (s.x1 - s.x0) * u;
      const y = s.y0 + (s.y1 - s.y0) * u;
      const len = Math.hypot(s.x1 - s.x0, s.y1 - s.y0) || 1;
      const dx = (s.x1 - s.x0) / len;
      const dy = (s.y1 - s.y0) / len;
      const px = (ax: number, ay: number) => ctx.fillRect(Math.round(ax), Math.round(ay), 1, 1);
      ctx.fillStyle = '#8C7A5A';
      for (let k = 2; k < 12; k++) px(x - dx * k, y - dy * k);
      ctx.fillStyle = '#C8BFAE';
      px(x - dx * 12 - dy, y - dy * 12 + dx);
      px(x - dx * 12 + dy, y - dy * 12 - dx);
      ctx.fillStyle = '#ECE4D3';
      px(x, y);
      px(x - dx - dy, y - dy + dx);
      px(x - dx + dy, y - dy - dx);
    }
  }

  /** Radial flash (rx 120, ry 90) fading over 200 ms. */
  private drawScreenFlash(ctx: CanvasRenderingContext2D): void {
    const f = this.flash;
    if (!f) return;
    const age = this.real - f.at;
    if (age >= 0.2) {
      this.flash = null;
      return;
    }
    const s = flashStamp(f.x, f.y, 120, 90, f.strength);
    ctx.globalCompositeOperation = 'lighter';
    ctx.globalAlpha = 1 - age / 0.2;
    ctx.drawImage(s.canvas, f.x - s.ox, f.y - s.oy);
    ctx.globalAlpha = 1;
    ctx.globalCompositeOperation = 'source-over';
  }

  private renderIntro(ctx: CanvasRenderingContext2D): void {
    const t = this.time;
    if (this.snapshot) {
      // The map breaks into ever bigger blocks.
      const block = t < 0.3 ? 1 : Math.min(32, Math.round(Math.pow(2, ((t - 0.3) / 0.45) * 5)));
      if (block <= 1) ctx.drawImage(this.snapshot, 0, 0);
      else {
        const w = Math.max(1, Math.round(W / block));
        const h = Math.max(1, Math.round(H / block));
        this.mosaic.width = w;
        this.mosaic.height = h;
        const m = this.mosaic.getContext('2d')!;
        m.imageSmoothingEnabled = true;
        m.drawImage(this.snapshot, 0, 0, w, h);
        ctx.drawImage(this.mosaic, 0, 0, w, h, 0, 0, W, H);
      }
    }
    if (t < 0.3) {
      // Three flashes.
      if (Math.floor((t / 0.3) * 6) % 2 === 0) {
        ctx.globalCompositeOperation = 'lighter';
        ctx.fillStyle = 'rgba(200, 200, 230, 0.7)';
        ctx.fillRect(0, 0, W, H);
        ctx.globalCompositeOperation = 'source-over';
      }
      return;
    }
    // A dithered wipe to black, left to right, in 4 px cells.
    const p = Math.max(0, Math.min(1, (t - 0.45) / 0.5));
    if (p <= 0) return;
    ctx.fillStyle = '#000';
    const edge = p * (W + 64) - 32;
    for (let y = 0; y < H; y += 4) {
      for (let x = 0; x < W; x += 4) {
        const d = (edge - x) / 32;
        if (d >= 1 || d > bayer(x / 4, y / 4)) ctx.fillRect(x, y, 4, 4);
      }
    }
  }

  destroy(): void {
    this.hud.destroy();
    this.root.remove();
  }
}

/** The handoff's slash: three strokes from 120° round to 300° (radius, width, colour). */
const ARC_STROKES = [
  { r: 55, w: 1, oath: '#C9A961', steel: '#8A96B0', a: 160 / 255 },
  { r: 46, w: 2, oath: '#E8C878', steel: '#B8C4D8', a: 1 },
  { r: 50, w: 3, oath: '#FFF6D6', steel: '#F4F8FF', a: 1 },
] as const;

function drawSlashArc(ctx: CanvasRenderingContext2D, cx: number, cy: number, p: number, oath: boolean): void {
  const [d0, d1] = FORMATION.oathStrike.arc.deg;
  const head = d0 + (d1 - d0) * Math.min(1, p / 0.08);
  const tail = d0 + (d1 - d0) * easeIn(Math.max(0, Math.min(1, (p - 0.3) / 0.7)));
  if (head - tail < 1) return;
  const fade = p > 0.75 ? 1 - (p - 0.75) / 0.25 : 1;
  for (const s of ARC_STROKES) {
    ctx.fillStyle = oath ? s.oath : s.steel;
    ctx.globalAlpha = s.a * fade;
    const seen = new Set<number>();
    for (let d = tail; d <= head; d += 0.4) {
      // Thickest mid-sweep, tapering to the ends.
      const along = (d - tail) / (head - tail);
      const w = Math.max(1, Math.round(s.w * Math.min(1, Math.sin(Math.PI * along) * 1.6)));
      const a = (d * Math.PI) / 180;
      for (let k = 0; k < w; k++) {
        const x = Math.round(cx + Math.cos(a) * (s.r - k));
        const y = Math.round(cy + Math.sin(a) * (s.r - k));
        const key = y * 4096 + x;
        if (seen.has(key)) continue;
        seen.add(key);
        ctx.fillRect(x, y, 1, 1);
      }
    }
  }
  ctx.globalAlpha = 1;
}

/** Ease-in quad for the first half, then linear at the speed it reached. */
export function dashEase(u: number): number {
  return u < 0.5 ? (4 / 3) * u * u : 1 / 3 + (4 / 3) * (u - 0.5);
}

function frac(x: number): number {
  return x - Math.floor(x);
}

function hash(n: number): number {
  const s = Math.sin(n * 127.1 + 311.7) * 43758.5453;
  return s - Math.floor(s);
}

function canvas(w: number, h: number): HTMLCanvasElement {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  return c;
}
