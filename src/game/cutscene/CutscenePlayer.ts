import { directionFromVector, type Direction8 } from '../heroes/heroSprites';
import { followPath } from '../exploration/movement';
import type { Point } from '../exploration/sceneTypes';
import type { FlagValue } from '../manor/GameState';
import type { ChoiceOption, Command, CommandOf, Cutscene, QuestDef } from './cutsceneTypes';
import { Typewriter } from '../dialogue/dialogue';

/** Caption fade in / out, seconds (the caption holds for its `seconds`). */
export const CAPTION_FADE = 0.4;
/** Title card fade in / out, seconds (it holds for its `seconds`). */
export const TITLE_FADE = 0.8;
/** Spotlight fade in / out, inside its `seconds`. */
export const SPOTLIGHT_FADE = 0.3;
/** How long the "New quest" toast stays up. */
export const QUEST_TOAST_SECONDS = 3;
/** Holding the advance button: typing ×4, everything timed ×2. */
export const HOLD_TYPE_SPEED = 4;
export const HOLD_TIME_SPEED = 2;

/** An actor on the stage, as the cutscene sees it. */
export interface StageActor {
  pos: Point;
  facing: Direction8;
  walking: boolean;
  visible: boolean;
}

/** The scene a cutscene runs over. */
export interface CutsceneStage {
  /** The actor for a cast id (created hidden on first use). */
  actor(id: string): StageActor;
  /** Route along the walk mask (points after `from`, ending at `to`), or null if none. */
  route(from: Point, to: Point): Point[] | null;
  /** Spotlight circle around a hotspot. */
  spotlightFor(hotspot: string): { centre: Point; radius: number } | null;
}

/** What a cutscene changes outside itself. */
export interface CutsceneHost {
  setFlag(flag: string, value: FlagValue): void;
  addQuest(quest: QuestDef): void;
  /** Play a sound (a no-op when the file is missing). */
  sfx(id: string, opts: { loop: boolean }): void;
  music(id: string, fade: number): void;
  /** The cutscene is over: hand `actor` to the player. */
  control(actor: string): void;
}

/** What the view draws, read every frame. */
export interface CutscenePresentation {
  /** 0 = clear, 1 = black. */
  readonly fade: number;
  readonly caption: { readonly text: string; readonly alpha: number } | null;
  readonly line: { readonly who: string; readonly text: string; readonly shown: number; readonly complete: boolean } | null;
  readonly choice: { readonly who: string; readonly options: readonly string[]; readonly selected: number } | null;
  readonly spotlight: { readonly centre: Point; readonly radius: number; readonly alpha: number } | null;
  readonly titleCard: { readonly text: string; readonly alpha: number } | null;
  readonly toast: { readonly title: string; readonly age: number } | null;
}

/** One running command. `update` returns true once it has finished. */
interface Task {
  update(dt: number): boolean;
  /** Jump to the end state (skipping). */
  finish(): void;
}

/**
 * Runs a cutscene script over a stage, one command at a time. Commands block
 * until they finish, except `move` with `wait: false`, `sfx` (unless it
 * repeats with a gap) and `music`, which run alongside. Pure logic: the view
 * draws `presentation`, the scene feeds `update` and input.
 */
export class CutscenePlayer {
  private readonly queue: Command[];
  private current: Task | null = null;
  private readonly background: Task[] = [];
  private held = false;
  private ended = false;

  // Presentation state.
  private fade = 0;
  private caption: { text: string; alpha: number } | null = null;
  private typewriter: { who: string; tw: Typewriter } | null = null;
  private choice: { who: string; options: readonly ChoiceOption[]; selected: number; picked: number | null } | null = null;
  private spotlight: { centre: Point; radius: number; alpha: number } | null = null;
  private titleCard: { text: string; alpha: number } | null = null;
  private toast: { title: string; age: number } | null = null;
  /** Log of commands started, in order (for tests and debugging). */
  readonly started: string[] = [];

  constructor(
    readonly cutscene: Cutscene,
    private readonly stage: CutsceneStage,
    private readonly host: CutsceneHost,
  ) {
    this.queue = [...cutscene.script];
  }

  get done(): boolean {
    return this.ended;
  }

  /** True while a line is up and waiting for the player. */
  get waitingForInput(): boolean {
    return this.typewriter !== null || this.choice !== null;
  }

  get presentation(): CutscenePresentation {
    const tw = this.typewriter;
    return {
      fade: this.fade,
      caption: this.caption,
      line: tw ? { who: tw.who, text: tw.tw.text, shown: tw.tw.shown, complete: tw.tw.done } : null,
      choice: this.choice ? { who: this.choice.who, options: this.choice.options.map((o) => o.text), selected: this.choice.selected } : null,
      spotlight: this.spotlight,
      titleCard: this.titleCard,
      toast: this.toast,
    };
  }

  /** Holding advance fast-forwards (typing ×4, fades and waits ×2). */
  setHeld(held: boolean): void {
    this.held = held;
  }

  update(dt: number): void {
    if (this.ended) return;
    const scale = this.held ? HOLD_TIME_SPEED : 1;
    if (this.toast) this.toast.age += dt * scale;
    this.runQueue(dt, scale);
    // After the queue, so a move started this frame takes its first step now.
    for (let i = this.background.length - 1; i >= 0; i--) if (this.background[i]!.update(dt * scale)) this.background.splice(i, 1);
  }

  /** Start commands until one blocks; instant ones all run this frame. */
  private runQueue(dt: number, scale: number): void {
    let budget = dt;
    for (let guard = 0; guard < 1000 && !this.ended; guard++) {
      if (!this.current) {
        const next = this.queue.shift();
        if (!next) return;
        this.current = this.start(next);
        if (!this.current) continue;
      }
      if (this.current.update(budget * (this.current === this.typingTask ? 1 : scale))) {
        this.current = null;
        budget = 0;
        continue;
      }
      return;
    }
  }

  /** Click / Enter / Space / A: finish typing, else go to the next line. */
  advance(): void {
    if (this.choice) {
      this.pick(this.choice.selected);
      return;
    }
    const tw = this.typewriter;
    if (!tw) return;
    if (!tw.tw.done) tw.tw.complete();
    else this.lineAdvanced = true;
  }

  moveSelection(delta: number): void {
    const c = this.choice;
    if (!c) return;
    c.selected = (c.selected + delta + c.options.length) % c.options.length;
  }

  select(i: number): void {
    if (this.choice && i >= 0 && i < this.choice.options.length) this.choice.selected = i;
  }

  pick(i: number): void {
    const c = this.choice;
    if (!c || c.picked !== null || i < 0 || i >= c.options.length) return;
    c.picked = i;
  }

  /**
   * Skip to the end: the running command and everything after it jump to
   * their end state. Flags, the first option of an unanswered choice, quests,
   * positions and looping sounds end up exactly as if the scene had played.
   */
  skip(): void {
    if (this.ended) return;
    if (this.choice && this.choice.picked === null) this.choice.picked = 0;
    this.current?.finish();
    this.current = null;
    for (const t of this.background.splice(0)) t.finish();
    this.skipping = true;
    for (let guard = 0; guard < 1000 && !this.ended; guard++) {
      const next = this.queue.shift();
      if (!next) break;
      this.start(next)?.finish();
      for (const t of this.background.splice(0)) t.finish();
    }
    this.skipping = false;
    this.caption = null;
    this.typewriter = null;
    this.choice = null;
    this.spotlight = null;
    this.titleCard = null;
  }

  // ---- Commands ---------------------------------------------------------

  private lineAdvanced = false;
  private skipping = false;
  private typingTask: Task | null = null;

  /** Start a command; null when it finished at once. */
  private start(c: Command): Task | null {
    this.started.push(c.cmd);
    return this.skipping ? this.startSkipped(c) : this.run(c);
  }

  private run(c: Command): Task | null {
    switch (c.cmd) {
      case 'black':
        this.fade = 1;
        return null;
      case 'place': {
        const a = this.stage.actor(c.actor);
        a.pos = { ...this.mark(c.at) };
        a.facing = c.face;
        a.walking = false;
        a.visible = true;
        return null;
      }
      case 'move': {
        const task = this.moveTask(c);
        if (c.wait) return task;
        this.background.push(task);
        return null;
      }
      case 'fade_in':
      case 'fade_out':
        return this.fadeTask(c);
      case 'caption':
        return this.ramp(CAPTION_FADE, c.seconds, (alpha) => (this.caption = alpha === null ? null : { text: c.text, alpha }));
      case 'title_card':
        return this.ramp(TITLE_FADE, c.seconds, (alpha) => (this.titleCard = alpha === null ? null : { text: c.text, alpha }));
      case 'spotlight': {
        const s = this.stage.spotlightFor(c.hotspot);
        if (!s) return null;
        const fade = Math.min(SPOTLIGHT_FADE, c.seconds / 2);
        return this.ramp(fade, c.seconds - 2 * fade, (alpha) => (this.spotlight = alpha === null ? null : { ...s, alpha }));
      }
      case 'say':
        return this.sayTask(c);
      case 'choice':
        return this.choiceTask(c);
      case 'sfx':
        return this.sfxTask(c);
      case 'music':
        this.host.music(c.id, c.fade);
        return null;
      case 'set_flag':
        this.host.setFlag(c.flag, c.value);
        return null;
      case 'quest': {
        this.host.addQuest({ id: c.id, title: c.title, objective: c.objective, marker: c.marker });
        this.toast = { title: c.title, age: 0 };
        const timer = { left: QUEST_TOAST_SECONDS };
        return {
          update: (dt) => (timer.left -= dt) <= 0,
          finish: () => undefined,
        };
      }
      case 'control':
        // Anyone still walking arrives: the player gets the stage as scripted.
        for (const t of this.background.splice(0)) t.finish();
        this.ended = true;
        this.host.control(c.actor);
        return null;
    }
  }

  /**
   * A command reached while skipping: only its end state. Sounds that would
   * have finished by now aren't played; looping ones and music start.
   */
  private startSkipped(c: Command): Task | null {
    switch (c.cmd) {
      case 'sfx':
        if (c.loop) this.host.sfx(c.id, { loop: true });
        return null;
      case 'music':
        this.host.music(c.id, 0);
        return null;
      case 'caption':
      case 'title_card':
      case 'spotlight':
      case 'say':
        return null;
      default:
        return this.run(c);
    }
  }

  private mark(name: string): Point {
    const m = this.cutscene.marks[name];
    if (!m) throw new Error(`${this.cutscene.id}: unknown mark "${name}"`);
    return m;
  }

  private moveTask(c: CommandOf<'move'>): Task {
    const a = this.stage.actor(c.actor);
    const to = this.mark(c.to);
    let path = this.stage.route(a.pos, to) ?? [to];
    if (!path.length || path[path.length - 1]!.x !== to.x || path[path.length - 1]!.y !== to.y) path = [...path, to];
    a.visible = true;
    const finish = () => {
      const last = path.length ? path[path.length - 1]! : a.pos;
      const prev = path.length > 1 ? path[path.length - 2]! : a.pos;
      if (last.x !== prev.x || last.y !== prev.y) a.facing = directionFromVector(last.x - prev.x, last.y - prev.y, a.facing);
      a.pos = { ...to };
      a.walking = false;
      path = [];
    };
    return {
      update: (dt) => {
        const r = followPath(a.pos, path, c.speed * dt);
        a.pos = r.pos;
        path = r.path;
        if (r.heading) a.facing = directionFromVector(r.heading.x, r.heading.y, a.facing);
        a.walking = path.length > 0;
        if (!path.length) {
          a.pos = { ...to };
          return true;
        }
        return false;
      },
      finish,
    };
  }

  private fadeTask(c: CommandOf<'fade_in' | 'fade_out'>): Task {
    const target = c.cmd === 'fade_in' ? 0 : 1;
    const from = this.fade;
    let t = 0;
    return {
      update: (dt) => {
        t += dt;
        const k = c.seconds <= 0 ? 1 : Math.min(1, t / c.seconds);
        this.fade = from + (target - from) * k;
        return k >= 1;
      },
      finish: () => {
        this.fade = target;
      },
    };
  }

  /** Fade in, hold, fade out; `set(null)` when gone. */
  private ramp(fade: number, hold: number, set: (alpha: number | null) => void): Task {
    let t = 0;
    const total = fade * 2 + Math.max(0, hold);
    set(fade > 0 ? 0 : 1);
    return {
      update: (dt) => {
        t += dt;
        if (t >= total) {
          set(null);
          return true;
        }
        const alpha = fade <= 0 ? 1 : t < fade ? t / fade : t > total - fade ? (total - t) / fade : 1;
        set(alpha);
        return false;
      },
      finish: () => set(null),
    };
  }

  private sayTask(c: CommandOf<'say'>): Task {
    const tw = new Typewriter(c.text.split(/\s+/).filter(Boolean).join(' '));
    this.typewriter = { who: c.who, tw };
    this.lineAdvanced = false;
    const task: Task = {
      update: (dt) => {
        tw.update(dt, this.held ? HOLD_TYPE_SPEED : 1);
        if (!this.lineAdvanced) return false;
        this.typewriter = null;
        this.typingTask = null;
        return true;
      },
      finish: () => {
        this.typewriter = null;
        this.typingTask = null;
      },
    };
    this.typingTask = task;
    return task;
  }

  private choiceTask(c: CommandOf<'choice'>): Task {
    this.choice = { who: c.who, options: c.options, selected: 0, picked: null };
    const apply = (): boolean => {
      const ch = this.choice;
      if (!ch || ch.picked === null) return false;
      const opt = c.options[ch.picked]!;
      for (const [flag, value] of Object.entries(opt.set)) this.host.setFlag(flag, value);
      this.queue.unshift(...opt.then);
      this.choice = null;
      return true;
    };
    return {
      update: () => apply(),
      finish: () => {
        if (this.choice && this.choice.picked === null) this.choice.picked = 0;
        apply();
      },
    };
  }

  private sfxTask(c: CommandOf<'sfx'>): Task | null {
    this.host.sfx(c.id, { loop: c.loop });
    if (c.repeat <= 1) return null;
    // Repeats: one every `gap` seconds; blocks until the last gap is over.
    if (c.gap <= 0) {
      for (let i = 1; i < c.repeat; i++) this.host.sfx(c.id, { loop: false });
      return null;
    }
    const s = { played: 1, t: 0 };
    return {
      update: (dt) => {
        s.t += dt;
        while (s.played < c.repeat && s.t >= s.played * c.gap) {
          this.host.sfx(c.id, { loop: false });
          s.played++;
        }
        return s.t >= c.repeat * c.gap;
      },
      // Skipped tolls are not played late.
      finish: () => undefined,
    };
  }
}
