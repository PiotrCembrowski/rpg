export const TIMES_OF_DAY = ['day', 'dusk', 'night', 'midnight'] as const;
export type TimeOfDay = (typeof TIMES_OF_DAY)[number];

/** True when `t` is `atLeast` or later in the day. */
export function timeAtLeast(t: TimeOfDay, atLeast: TimeOfDay): boolean {
  return TIMES_OF_DAY.indexOf(t) >= TIMES_OF_DAY.indexOf(atLeast);
}

/** Plain, JSON-safe form of the world state, as stored in the save. */
export interface GameStateData {
  readonly node: string;
  readonly timeOfDay: TimeOfDay;
  readonly flags: readonly string[];
  readonly inventory: readonly string[];
  readonly visited: readonly string[];
  /** Link ids (A, B1, C…) the player has passed through. */
  readonly usedLinks: readonly string[];
}

/**
 * Everything about the world that changes as you play: where you are, what
 * time it is, story flags, key items, and which rooms you have seen.
 */
export class GameState {
  node: string;
  timeOfDay: TimeOfDay;
  readonly flags: Set<string>;
  readonly inventory: Set<string>;
  readonly visited: Set<string>;
  readonly usedLinks: Set<string>;
  private readonly listeners = new Set<() => void>();

  constructor(data: Partial<GameStateData> & { node: string }) {
    this.node = data.node;
    this.timeOfDay = data.timeOfDay ?? 'day';
    this.flags = new Set(data.flags ?? []);
    this.inventory = new Set(data.inventory ?? []);
    this.visited = new Set(data.visited ?? []);
    this.usedLinks = new Set(data.usedLinks ?? []);
  }

  hasFlag(flag: string): boolean {
    return this.flags.has(flag);
  }

  setFlag(flag: string, on = true): void {
    if (on === this.flags.has(flag)) return;
    if (on) this.flags.add(flag);
    else this.flags.delete(flag);
    this.changed();
  }

  hasItem(item: string): boolean {
    return this.inventory.has(item);
  }

  setItem(item: string, held = true): void {
    if (held === this.inventory.has(item)) return;
    if (held) this.inventory.add(item);
    else this.inventory.delete(item);
    this.changed();
  }

  setTime(t: TimeOfDay): void {
    if (t === this.timeOfDay) return;
    this.timeOfDay = t;
    this.changed();
  }

  /** Move to a node and mark it visited. */
  arrive(node: string): void {
    this.node = node;
    this.visited.add(node);
    this.changed();
  }

  useLink(id: string): void {
    if (this.usedLinks.has(id)) return;
    this.usedLinks.add(id);
    this.changed();
  }

  /** Called after every change (used for autosave and debug UI). */
  subscribe(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private changed(): void {
    for (const fn of this.listeners) fn();
  }

  toJSON(): GameStateData {
    return {
      node: this.node,
      timeOfDay: this.timeOfDay,
      flags: [...this.flags].sort(),
      inventory: [...this.inventory].sort(),
      visited: [...this.visited].sort(),
      usedLinks: [...this.usedLinks].sort(),
    };
  }
}

/** Validate saved state; null when it is missing or malformed. */
export function parseGameState(v: unknown): GameStateData | null {
  if (typeof v !== 'object' || v === null) return null;
  const o = v as Record<string, unknown>;
  if (typeof o.node !== 'string' || !o.node) return null;
  if (!(TIMES_OF_DAY as readonly unknown[]).includes(o.timeOfDay)) return null;
  const list = (x: unknown) => (Array.isArray(x) && x.every((s) => typeof s === 'string') ? (x as string[]) : null);
  const flags = list(o.flags);
  const inventory = list(o.inventory);
  const visited = list(o.visited);
  const usedLinks = list(o.usedLinks ?? []);
  if (!flags || !inventory || !visited || !usedLinks) return null;
  return { node: o.node, timeOfDay: o.timeOfDay as TimeOfDay, flags, inventory, visited, usedLinks };
}
