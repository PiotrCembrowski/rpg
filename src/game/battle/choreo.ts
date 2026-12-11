import type { BattleEvent, Fighter, Move, Outcome } from './battle';

/**
 * Turning the battle's event list into staged actions. An `act` and the
 * hits, heals and falls that follow it are one action: the screen plays
 * the actor's move and lands each effect on its beat (the sword connects,
 * then the number pops), instead of reading out events one by one.
 */

type ActEvent = Extract<BattleEvent, { kind: 'act' }>;
export type Effect = Extract<BattleEvent, { kind: 'hit' | 'heal' | 'fall' }>;

export type Step =
  | { readonly kind: 'action'; readonly act: ActEvent; readonly effects: readonly Effect[] }
  | { readonly kind: 'say'; readonly text: string }
  | { readonly kind: 'end'; readonly outcome: Outcome; readonly text: string };

export function groupEvents(events: readonly BattleEvent[]): Step[] {
  const steps: Step[] = [];
  let current: { act: ActEvent; effects: Effect[] } | null = null;
  const close = () => {
    if (current) steps.push({ kind: 'action', act: current.act, effects: current.effects });
    current = null;
  };
  for (const e of events) {
    switch (e.kind) {
      case 'act':
        close();
        current = { act: e, effects: [] };
        break;
      case 'hit':
      case 'heal':
      case 'fall':
        if (!current) throw new Error(`A ${e.kind} with no action before it`);
        current.effects.push(e);
        break;
      case 'say':
        close();
        steps.push({ kind: 'say', text: e.text });
        break;
      case 'end':
        close();
        steps.push({ kind: 'end', outcome: e.outcome, text: e.text });
        break;
    }
  }
  close();
  return steps;
}

/** How a move is staged. */
export type Style =
  /** Dash in (Aldric) or lunge (Garron and the dead), strike, back to the slot. */
  | 'melee'
  /** Heavier melee: the skeleton's Pommel Blow, the ghoul's Frenzy. */
  | 'bash'
  /** Melee that drags the target into a burst of black water (the drowned's Drag Under). */
  | 'drag'
  /** The wraith glides through its target, three cold claw marks. */
  | 'rake'
  /** A wave of frost along the ground (Grave Chill). */
  | 'chill'
  /** Elira's arrow. */
  | 'arrow'
  /** Malachai's blessed staff: a column of light falls on the foe. */
  | 'orb'
  | 'oath'
  | 'volley'
  | 'prayer'
  | 'line'
  | 'defend'
  | 'flee';

export function styleOf(actor: Pick<Fighter, 'hero' | 'enemy'>, move: Move): Style {
  switch (move) {
    case 'oath_strike':
      return 'oath';
    case 'volley':
      return 'volley';
    case 'prayer':
      return 'prayer';
    case 'hold_the_line':
      return 'line';
    case 'defend':
      return 'defend';
    case 'flee':
      return 'flee';
    case 'special':
      if (actor.enemy?.id === 'skeleton' || actor.enemy?.id === 'ghoul') return 'bash';
      return actor.enemy?.id === 'drowned' ? 'drag' : 'chill';
    case 'attack':
      if (actor.hero === 'elira') return 'arrow';
      if (actor.hero === 'malachai') return 'orb';
      if (actor.enemy?.id === 'wraith') return 'rake';
      return 'melee';
  }
}

/** Skills and specials get their name in a banner across the top. */
export function bannerFor(act: ActEvent, actor: Pick<Fighter, 'skill' | 'enemy'>): string | null {
  if (act.move === 'special') return actor.enemy?.special.name ?? null;
  if (act.move === 'attack' || act.move === 'defend' || act.move === 'flee') return null;
  return actor.skill?.name ?? null;
}

export function easeOut(t: number): number {
  return 1 - (1 - t) * (1 - t);
}
export function easeIn(t: number): number {
  return t * t;
}
export function easeInOut(t: number): number {
  return t < 0.5 ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t);
}
/** Overshoots and settles (for things that pop in). */
export function easeBack(t: number): number {
  const c = 1.9;
  return 1 + (c + 1) * Math.pow(t - 1, 3) + c * Math.pow(t - 1, 2);
}

type NumKeys<T> = { [K in keyof T]: T[K] extends number ? K : never }[keyof T];

interface Tween<T> {
  readonly obj: T;
  readonly key: NumKeys<T>;
  from: number | null;
  readonly to: number;
  readonly t0: number;
  readonly dur: number;
  readonly ease: (t: number) => number;
}

/**
 * A little timeline: cues fire once at their time, tweens move a number
 * from wherever it is when they start to their target. Time only moves in
 * `update`, so the hit-stop is just not calling it.
 */
export class Timeline {
  time = 0;
  private cues: Array<{ at: number; fn: () => void }> = [];
  private tweens: Array<Tween<object>> = [];
  private length = 0;

  at(t: number, fn: () => void): this {
    this.cues.push({ at: t, fn });
    this.length = Math.max(this.length, t);
    return this;
  }

  tween<T extends object>(obj: T, key: NumKeys<T>, to: number, t0: number, dur: number, ease: (t: number) => number = easeOut): this {
    this.tweens.push({ obj, key, from: null, to, t0, dur, ease } as unknown as Tween<object>);
    this.length = Math.max(this.length, t0 + dur);
    return this;
  }

  /** Make the timeline last at least until `t`. */
  hold(t: number): this {
    this.length = Math.max(this.length, t);
    return this;
  }

  get duration(): number {
    return this.length;
  }

  get done(): boolean {
    return this.time >= this.length && this.cues.length === 0;
  }

  update(dt: number): void {
    this.time += dt;
    // Cues in time order (a cue may add more).
    for (;;) {
      let i = -1;
      for (let k = 0; k < this.cues.length; k++) if (this.cues[k]!.at <= this.time && (i < 0 || this.cues[k]!.at < this.cues[i]!.at)) i = k;
      if (i < 0) break;
      const [cue] = this.cues.splice(i, 1);
      cue!.fn();
    }
    for (let i = this.tweens.length - 1; i >= 0; i--) {
      const tw = this.tweens[i]!;
      if (this.time < tw.t0) continue;
      const o = tw.obj as Record<string, number>;
      const k = tw.key as string;
      if (tw.from === null) tw.from = o[k]!;
      const p = tw.dur <= 0 ? 1 : Math.min(1, (this.time - tw.t0) / tw.dur);
      o[k] = tw.from + (tw.to - tw.from) * tw.ease(p);
      if (p >= 1) this.tweens.splice(i, 1);
    }
  }

  /** Run everything to the end at once. */
  finish(): void {
    this.update(Math.max(0, this.length - this.time) + 0.001);
    while (this.cues.length || this.tweens.length) this.update(1);
  }
}
