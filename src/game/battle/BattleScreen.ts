import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from '../../engine/constants';
import type { InputAction } from '../../engine/input';
import type { GameContext } from '../GameContext';
import type { HeroId } from '../heroes/heroTypes';
import { drawBitmap, selectionRing, type Bitmap } from '../exploration/glyphs';
import type { Overlay } from '../exploration/roomHost';
import { el } from '../ui/dom';
import type { Battle, BattleEvent, Command, Fighter, Outcome } from './battle';
import type { EnemyId } from './combatants';

/** Opening: flashes over the map, then black blinds close (seconds). */
export const INTRO_FLASH = 0.45;
export const INTRO_WIPE = 0.55;
/** Battle view fades in from black and the dead take shape. */
export const REVEAL = 0.5;
export const OUTRO = 0.4;

/** Sprites are drawn at 2× (40×64 → 80×128); feet on row 60 → 120 px above the feet point. */
const SCALE = 2;
const FEET = 60 * SCALE;
const HALF_W = 20 * SCALE;

/** Where the dead stand (left) by group size, and the company (right), as feet points. */
const ENEMY_SPOTS: ReadonlyArray<ReadonlyArray<readonly [number, number]>> = [
  [],
  [[160, 268]],
  [[110, 252], [230, 282]],
  [[80, 246], [185, 284], [280, 250]],
];
const HERO_SPOTS: Readonly<Record<HeroId, readonly [number, number]>> = {
  aldric: [410, 252],
  elira: [468, 284],
  malachai: [530, 248],
  garron: [590, 280],
};

type Phase = 'intro' | 'reveal' | 'playing' | 'command' | 'target' | 'result' | 'outro';

interface Images {
  readonly backdrop: HTMLImageElement;
  readonly enemies: ReadonlyMap<EnemyId, HTMLImageElement>;
}

interface Anim {
  /** Lunge (seconds left) and direction. */
  lunge: number;
  flash: number;
  shake: number;
  /** Fallen: 0 → 1 as it dissolves (enemies) or slumps (heroes). */
  fall: number;
  falling: boolean;
}

/** One step of the playback queue: an event and how long it holds the screen. */
interface Beat {
  readonly event: BattleEvent;
  time: number;
  started: boolean;
}

/**
 * The fight screen, laid over the exploration scene (which waits beneath,
 * hero and all, exactly where the fight began). Pokémon-style opening:
 * the map flashes, black blinds close, and the battle fades in with the
 * dead on the left and the company on the right. Commands come from a
 * bar at the bottom; enemies act on their own.
 */
export class BattleScreen implements Overlay {
  private phase: Phase = 'intro';
  private time = 0;
  private clock = 0;
  private beats: Beat[] = [];
  private readonly anims = new Map<string, Anim>();
  private readonly white = new Map<string, HTMLCanvasElement>();
  private readonly ring: Bitmap = selectionRing(44, 14);
  private menuIndex = 0;
  private targetIndex = 0;
  private pending: Command['kind'] | null = null;
  private outcome: Outcome | null = null;

  private readonly root: HTMLElement;
  private readonly log: HTMLElement;
  private readonly bar: HTMLElement;
  private readonly menu: HTMLElement;
  private readonly who: HTMLElement;
  private readonly help: HTMLElement;
  private readonly status = new Map<string, { row: HTMLElement; fill: HTMLElement; text: HTMLElement }>();
  private readonly floats: HTMLElement;
  private buttons: HTMLButtonElement[] = [];

  constructor(
    private readonly game: GameContext,
    private readonly battle: Battle,
    private readonly images: Images,
    private readonly snapshot: HTMLCanvasElement | null,
    private readonly opening: string,
    private readonly onEnd: (outcome: Outcome, hp: Record<HeroId, number>) => void,
  ) {
    for (const f of battle.all) this.anims.set(f.key, { lunge: 0, flash: 0, shake: 0, fall: f.hp > 0 ? 0 : 1, falling: false });
    this.root = el('div', { className: 'scene battle-screen', attrs: { role: 'dialog', 'aria-label': 'Battle' } });
    this.log = el('div', { className: 'game-box battle-log', attrs: { 'aria-live': 'polite' } }, [el('p')]);
    this.who = el('p', { className: 'battle-who' });
    this.menu = el('div', { className: 'battle-menu', attrs: { role: 'menu' } });
    this.help = el('p', { className: 'battle-help' });
    const commands = el('div', { className: 'game-box battle-commands' }, [this.who, this.menu, this.help]);
    const party = el('div', { className: 'game-box battle-party' });
    for (const f of battle.party) {
      const fill = el('span', { className: 'battle-hp-fill' });
      const text = el('span', { className: 'battle-hp-text' });
      const row = el('div', { className: 'battle-member' }, [el('span', { className: 'battle-name', text: f.name }), el('span', { className: 'battle-hp' }, [fill]), text]);
      this.status.set(f.key, { row, fill, text });
      party.append(row);
    }
    this.bar = el('div', { className: 'battle-bar' }, [commands, party]);
    this.floats = el('div', { className: 'battle-floats' });
    this.root.append(this.floats, this.log, this.bar);
    this.root.addEventListener('pointerdown', (e) => this.onPointer(e));
    this.root.addEventListener('contextmenu', (e) => e.preventDefault());
    game.display.ui.append(this.root);
    this.root.classList.add('is-intro');
    this.refreshStatus();
    if (!game.ambientMotion || !snapshot) {
      this.phase = 'reveal';
      this.time = 0;
    }
    game.audio.sfx('battle_start');
    game.audio.playMusic('battle', 0.3);
  }

  /** For tests and the debug handle. */
  get state(): { phase: Phase; outcome: Outcome | null; log: string } {
    return { phase: this.phase, outcome: this.outcome, log: this.log.textContent ?? '' };
  }

  // ---- Flow ---------------------------------------------------------------

  update(dt: number): void {
    this.time += dt;
    this.clock += dt;
    for (const a of this.anims.values()) {
      a.lunge = Math.max(0, a.lunge - dt);
      a.flash = Math.max(0, a.flash - dt);
      a.shake = Math.max(0, a.shake - dt);
      if (a.falling) a.fall = Math.min(1, a.fall + dt / 0.6);
    }
    const motion = this.game.ambientMotion ? 1 : 0.5;
    if (this.phase === 'intro' && this.time >= INTRO_FLASH + INTRO_WIPE) {
      this.phase = 'reveal';
      this.time = 0;
    } else if (this.phase === 'reveal' && this.time >= REVEAL * motion) {
      this.root.classList.remove('is-intro');
      this.say(this.opening);
      this.queue([{ kind: 'say', text: this.opening }]);
    } else if (this.phase === 'playing') {
      this.play(dt);
    } else if (this.phase === 'outro' && this.time >= OUTRO) {
      this.onEnd(this.outcome ?? 'fled', this.battle.partyHp());
    }
  }

  private queue(events: BattleEvent[]): void {
    this.beats = events.map((event) => ({ event, time: 0, started: false }));
    this.phase = 'playing';
    this.showMenu(false);
  }

  private play(dt: number): void {
    const beat = this.beats[0];
    if (!beat) return this.advance();
    if (!beat.started) {
      beat.started = true;
      this.startBeat(beat.event);
    }
    beat.time += dt;
    if (beat.event.kind === 'end') {
      this.outcome = beat.event.outcome;
      this.phase = 'result';
      this.help.textContent = '';
      return;
    }
    // Holding confirm hurries the playback along.
    const speed = this.game.input.isActionHeld('confirm') ? 2.5 : 1;
    if (beat.time * speed >= beatLength(beat.event) * (this.game.ambientMotion ? 1 : 0.6)) this.beats.shift();
  }

  private startBeat(e: BattleEvent): void {
    switch (e.kind) {
      case 'act':
        this.anim(e.actor).lunge = 0.3;
        this.say(e.text);
        break;
      case 'hit': {
        const a = this.anim(e.target);
        a.flash = 0.16;
        a.shake = 0.25;
        const tag = e.crit ? 'Critical! ' : e.effect === 'weak' ? 'It burns! ' : e.effect === 'resist' ? 'Barely scratched. ' : '';
        this.float(e.target, String(e.amount), e.crit ? 'is-crit' : '');
        if (tag) this.say(`${this.log.textContent ?? ''} ${tag}`.trim());
        this.game.audio.sfx('hit');
        this.refreshStatus();
        break;
      }
      case 'heal':
        this.float(e.target, `+${e.amount}`, 'is-heal');
        this.anim(e.target).falling = false;
        this.anim(e.target).fall = 0;
        this.refreshStatus();
        break;
      case 'fall':
        this.anim(e.target).falling = true;
        this.say(e.text);
        this.refreshStatus();
        break;
      case 'say':
        this.say(e.text);
        break;
      case 'end':
        this.say(e.text);
        this.refreshStatus();
        this.root.classList.add('is-over');
        this.game.audio.sfx(e.outcome === 'defeat' ? 'defeat' : 'victory');
        break;
    }
  }

  /** Next fighter: heroes wait for a command, enemies act at once. */
  private advance(): void {
    const f = this.battle.next();
    if (!f) return;
    if (f.side === 'enemy') return this.queue(this.battle.enemyTurn());
    this.phase = 'command';
    this.menuIndex = 0;
    this.say(`${f.name}'s turn.`);
    this.buildMenu(f);
  }

  // ---- Commands -------------------------------------------------------------

  private buildMenu(f: Fighter): void {
    this.who.textContent = f.name;
    const skill = f.skill!;
    const items: Array<{ label: string; kind: Command['kind']; help: string; disabled?: boolean }> = [
      { label: 'Attack', kind: 'attack', help: 'Strike one foe.' },
      {
        label: f.cooldown > 0 ? `${skill.name} (${f.cooldown})` : skill.name,
        kind: 'skill',
        help: f.cooldown > 0 ? `${skill.help} Ready in ${f.cooldown} turn${f.cooldown > 1 ? 's' : ''}.` : skill.help,
        disabled: !this.battle.canUseSkill(f),
      },
      { label: 'Defend', kind: 'defend', help: 'Half damage until this hero’s next turn.' },
      { label: 'Flee', kind: 'flee', help: 'Try to break away from the fight.' },
    ];
    this.menu.replaceChildren();
    this.buttons = items.map((it, i) => {
      const b = el('button', { className: 'battle-command', text: it.label, attrs: { type: 'button', role: 'menuitem', tabindex: '-1' } });
      b.disabled = !!it.disabled;
      b.dataset.help = it.help;
      b.addEventListener('click', () => {
        this.menuIndex = i;
        this.choose(it.kind);
      });
      b.addEventListener('pointerenter', () => this.highlight(i));
      this.menu.append(b);
      return b;
    });
    this.showMenu(true);
    this.highlight(0);
    this.refreshStatus();
  }

  private showMenu(on: boolean): void {
    this.bar.classList.toggle('is-choosing', on);
    if (!on) {
      this.who.textContent = '';
      this.help.textContent = '';
      for (const b of this.buttons) b.disabled = true;
    }
  }

  private highlight(i: number): void {
    this.menuIndex = (i + this.buttons.length) % this.buttons.length;
    this.buttons.forEach((b, k) => b.classList.toggle('is-selected', k === this.menuIndex));
    this.help.textContent = this.buttons[this.menuIndex]?.dataset.help ?? '';
  }

  private choose(kind: Command['kind']): void {
    if (this.phase !== 'command') return;
    const f = this.battle.current!;
    if (kind === 'skill' && !this.battle.canUseSkill(f)) return;
    if (kind === 'attack' || (kind === 'skill' && f.skill!.target === 'enemy')) {
      this.pending = kind;
      this.phase = 'target';
      this.targetIndex = 0;
      this.say(`${kind === 'attack' ? 'Attack' : f.skill!.name}: choose a foe.`);
      this.help.textContent = 'Left / right to choose, confirm to strike, back to cancel.';
      return;
    }
    this.run(kind === 'skill' ? { kind: 'skill' } : kind === 'defend' ? { kind: 'defend' } : { kind: 'flee' });
  }

  private run(cmd: Command): void {
    this.pending = null;
    this.queue(this.battle.command(cmd));
  }

  private get targets(): Fighter[] {
    return this.battle.living('enemy');
  }

  private pickTarget(i: number): void {
    const t = this.targets;
    if (!t.length) return;
    this.targetIndex = (i + t.length) % t.length;
    this.say(`${this.pending === 'attack' ? 'Attack' : this.battle.current!.skill!.name}: ${t[this.targetIndex]!.name}`);
  }

  private confirmTarget(): void {
    const t = this.targets[this.targetIndex];
    if (!t || !this.pending) return;
    this.run(this.pending === 'attack' ? { kind: 'attack', target: t.key } : { kind: 'skill', target: t.key });
  }

  onAction(action: InputAction): void {
    if (this.phase === 'command') {
      if (action === 'up' || action === 'left') this.highlight(this.menuIndex - 1);
      else if (action === 'down' || action === 'right') this.highlight(this.menuIndex + 1);
      else if (action === 'confirm') {
        const b = this.buttons[this.menuIndex];
        if (b && !b.disabled) b.click();
      }
    } else if (this.phase === 'target') {
      if (action === 'left' || action === 'up') this.pickTarget(this.targetIndex - 1);
      else if (action === 'right' || action === 'down') this.pickTarget(this.targetIndex + 1);
      else if (action === 'confirm') this.confirmTarget();
      else if (action === 'back') {
        this.phase = 'command';
        this.pending = null;
        this.say(`${this.battle.current!.name}'s turn.`);
        this.highlight(this.menuIndex);
      }
    } else if (this.phase === 'result' && action === 'confirm') {
      this.finishBattle();
    } else if (this.phase === 'playing' && action === 'confirm') {
      // Skip the rest of a "say" beat.
      const b = this.beats[0];
      if (b?.event.kind === 'say') b.time = 99;
    }
  }

  onKey(e: KeyboardEvent): boolean {
    // M (map) and the debug keys do nothing mid-fight.
    return e.code === 'KeyM' || e.code === 'F7' || e.code === 'Tab';
  }

  private finishBattle(): void {
    if (this.phase !== 'result') return;
    this.phase = 'outro';
    this.time = 0;
    this.root.classList.add('is-leaving');
  }

  private onPointer(e: PointerEvent): void {
    if ((e.target as HTMLElement).closest('.battle-bar')) return;
    if (this.phase === 'result') return this.finishBattle();
    if (this.phase === 'playing') return this.onAction('confirm');
    const p = this.game.display.clientToLogical(e.clientX, e.clientY);
    const hit = this.targets.findIndex((f) => {
      const [x, y] = this.spot(f);
      return p.x >= x - HALF_W + 8 && p.x <= x + HALF_W - 8 && p.y >= y - FEET + 8 && p.y <= y + 4;
    });
    if (hit < 0) return;
    if (this.phase === 'command') {
      // Clicking a foe straight away means "attack it".
      this.pending = 'attack';
      this.phase = 'target';
    }
    if (this.phase === 'target') {
      this.pickTarget(hit);
      this.confirmTarget();
    }
  }

  // ---- Text -----------------------------------------------------------------

  private say(text: string): void {
    this.log.querySelector('p')!.textContent = text;
  }

  private float(key: string, text: string, cls: string): void {
    const f = this.battle.fighter(key);
    const [x, y] = this.spot(f);
    const n = el('span', { className: `battle-float ${cls}`.trim(), text });
    n.style.setProperty('--x', String(x));
    n.style.setProperty('--y', String(y - FEET + 10));
    this.floats.append(n);
    window.setTimeout(() => n.remove(), 1000);
  }

  private refreshStatus(): void {
    const cur = this.battle.current;
    for (const f of this.battle.party) {
      const s = this.status.get(f.key)!;
      s.fill.style.setProperty('--hp', String(f.hp / f.maxHp));
      s.fill.classList.toggle('is-low', f.hp > 0 && f.hp / f.maxHp < 0.3);
      s.text.textContent = `${f.hp}/${f.maxHp}`;
      s.row.classList.toggle('is-down', f.hp === 0);
      s.row.classList.toggle('is-turn', cur === f && (this.phase === 'command' || this.phase === 'target'));
    }
  }

  // ---- Drawing --------------------------------------------------------------

  private anim(key: string): Anim {
    return this.anims.get(key)!;
  }

  private spot(f: Fighter): readonly [number, number] {
    if (f.hero) return HERO_SPOTS[f.hero];
    const i = this.battle.enemies.indexOf(f);
    const spots = ENEMY_SPOTS[Math.min(3, this.battle.enemies.length)]!;
    return spots[i % spots.length]!;
  }

  render(ctx: CanvasRenderingContext2D): void {
    ctx.save();
    ctx.imageSmoothingEnabled = false;
    if (this.phase === 'intro') {
      this.renderIntro(ctx);
      ctx.restore();
      return;
    }
    ctx.drawImage(this.images.backdrop, 0, 0);
    const order = [...this.battle.all].sort((a, b) => this.spot(a)[1] - this.spot(b)[1]);
    const cur = this.battle.current;
    const reveal = this.phase === 'reveal' ? Math.min(1, this.time / REVEAL) : 1;
    for (const f of order) {
      const a = this.anim(f.key);
      if (f.side === 'enemy' && a.fall >= 1) continue;
      const [x, y] = this.spot(f);
      ctx.fillStyle = 'rgba(5, 5, 4, 0.55)';
      ctx.beginPath();
      ctx.ellipse(x, y + 1, 22, 6, 0, 0, Math.PI * 2);
      ctx.fill();
      if (f === cur && (this.phase === 'command' || this.phase === 'target')) {
        drawBitmap(ctx, this.ring, { x, y: y + 1 }, { O: '#C9A961', i: '#786439' });
      }
    }
    for (const f of order) this.drawFighter(ctx, f, reveal);
    if (this.phase === 'target') {
      const t = this.targets[this.targetIndex];
      if (t) {
        const [x, y] = this.spot(t);
        const bob = Math.round(Math.sin(this.clock * 6) * 2);
        drawArrow(ctx, x, y - FEET - 6 + bob);
      }
    }
    if (this.phase === 'reveal') {
      ctx.globalAlpha = 1 - reveal;
      ctx.fillStyle = '#000';
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    } else if (this.phase === 'outro') {
      ctx.globalAlpha = Math.min(1, this.time / OUTRO);
      ctx.fillStyle = '#000';
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    }
    ctx.restore();
  }

  private renderIntro(ctx: CanvasRenderingContext2D): void {
    if (this.snapshot) ctx.drawImage(this.snapshot, 0, 0);
    const t = this.time;
    if (t < INTRO_FLASH) {
      // Three white flashes.
      const k = Math.floor((t / INTRO_FLASH) * 6);
      if (k % 2 === 0) {
        ctx.fillStyle = 'rgba(240, 236, 224, 0.85)';
        ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
      }
      return;
    }
    // Blinds: 12 bands close in from alternate sides.
    const p = Math.min(1, (t - INTRO_FLASH) / INTRO_WIPE);
    const bands = 12;
    const bh = LOGICAL_HEIGHT / bands;
    ctx.fillStyle = '#000';
    for (let i = 0; i < bands; i++) {
      const w = Math.ceil(LOGICAL_WIDTH * Math.min(1, p * 1.25 - (i % 3) * 0.08));
      if (w <= 0) continue;
      const y = Math.floor(i * bh);
      if (i % 2 === 0) ctx.fillRect(0, y, w, Math.ceil(bh));
      else ctx.fillRect(LOGICAL_WIDTH - w, y, w, Math.ceil(bh));
    }
  }

  private drawFighter(ctx: CanvasRenderingContext2D, f: Fighter, reveal: number): void {
    const a = this.anim(f.key);
    let [x, y] = this.spot(f);
    if (a.lunge > 0) x += Math.round(Math.sin((a.lunge / 0.3) * Math.PI) * 14) * (f.side === 'party' ? -1 : 1);
    if (a.shake > 0) x += Math.round(Math.sin(a.shake * 60) * 3);
    if (f.enemy?.id === 'wraith' && this.game.ambientMotion) y += Math.round(Math.sin(this.clock * 2 + x) * 3) - 4;
    const src = this.source(f);
    ctx.save();
    if (f.side === 'enemy') {
      if (a.fall > 0) {
        ctx.globalAlpha = 1 - a.fall;
        y += Math.round(a.fall * 10);
      }
      if (reveal < 1) ctx.filter = `brightness(${Math.round(reveal * 100)}%)`;
    } else if (f.hp === 0 || a.fall > 0) {
      ctx.globalAlpha = 0.45;
      y += 6;
    }
    const dx = Math.round(x - HALF_W);
    const dy = Math.round(y - FEET);
    ctx.drawImage(src.image, src.sx, src.sy, 40, 64, dx, dy, 40 * SCALE, 64 * SCALE);
    if (a.flash > 0) ctx.drawImage(this.whiteOf(f), dx, dy, 40 * SCALE, 64 * SCALE);
    ctx.restore();
  }

  private source(f: Fighter): { image: CanvasImageSource; sx: number; sy: number } {
    if (f.hero) {
      const frame = this.game.heroSprites.get(f.hero)!.animations.idle.frames[0]!;
      return { image: this.game.assets.heroSheet, sx: frame.x, sy: frame.y };
    }
    return { image: this.images.enemies.get(f.enemy!.id)!, sx: 0, sy: 0 };
  }

  /** The sprite as a white silhouette (the hit flash). */
  private whiteOf(f: Fighter): HTMLCanvasElement {
    const id = f.hero ?? f.enemy!.id;
    let c = this.white.get(id);
    if (!c) {
      c = document.createElement('canvas');
      c.width = 40;
      c.height = 64;
      const g = c.getContext('2d')!;
      const s = this.source(f);
      g.drawImage(s.image, s.sx, s.sy, 40, 64, 0, 0, 40, 64);
      g.globalCompositeOperation = 'source-in';
      g.fillStyle = '#f4f0e6';
      g.fillRect(0, 0, 40, 64);
      this.white.set(id, c);
    }
    return c;
  }

  destroy(): void {
    this.root.remove();
  }
}

/** How long each kind of event holds the screen (seconds). */
export function beatLength(e: BattleEvent): number {
  switch (e.kind) {
    case 'act':
      return 0.55;
    case 'hit':
      return 0.5;
    case 'heal':
      return 0.35;
    case 'fall':
      return 0.7;
    case 'say':
      return 1.1;
    case 'end':
      return 0;
  }
}

function drawArrow(ctx: CanvasRenderingContext2D, x: number, y: number): void {
  const rows = ['#######', '.#####.', '..###..', '...#...'];
  ctx.fillStyle = '#0B0A0D';
  rows.forEach((r, j) => {
    for (let i = 0; i < r.length; i++) if (r[i] === '#') ctx.fillRect(x - 3 + i - 1, y + j - 1, 3, 3);
  });
  ctx.fillStyle = '#C9A961';
  rows.forEach((r, j) => {
    for (let i = 0; i < r.length; i++) if (r[i] === '#') ctx.fillRect(x - 3 + i, y + j, 1, 1);
  });
}
