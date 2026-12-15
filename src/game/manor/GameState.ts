export const TIMES_OF_DAY = ['day', 'dusk', 'night', 'midnight'] as const;
export type TimeOfDay = (typeof TIMES_OF_DAY)[number];

/** True when `t` is `atLeast` or later in the day. */
export function timeAtLeast(t: TimeOfDay, atLeast: TimeOfDay): boolean {
  return TIMES_OF_DAY.indexOf(t) >= TIMES_OF_DAY.indexOf(atLeast);
}

/** A flag is on/off, or holds a word (e.g. aldric_resolve = "bold"). */
export type FlagValue = boolean | string;

export interface QuestState {
  readonly id: string;
  readonly title: string;
  readonly objective: string;
  /** Exit id that gets the objective marker, if any. */
  readonly marker: string | null;
  readonly status: 'active' | 'done';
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
  /** Flags that hold a word rather than on/off. */
  readonly values?: Readonly<Record<string, string>>;
  readonly quests?: readonly QuestState[];
  /** Hit points of hurt heroes (hero id → hp); a hero not listed is at full health. */
  readonly partyHp?: Readonly<Record<string, number>>;
  /** World position (x, y, z) in a baked scene (Ashford); absent elsewhere. */
  readonly pos?: readonly [number, number, number];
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
  readonly values: Map<string, string>;
  readonly quests: QuestState[];
  /** Hurt heroes' hit points; missing = full health. */
  readonly partyHp: Map<string, number>;
  /**
   * Where the hero stands in a baked scene (world units). Changing it doesn't
   * notify listeners (it changes every step); the session saves it itself.
   */
  position: { x: number; y: number; z: number } | null;
  private readonly listeners = new Set<() => void>();

  constructor(data: Partial<GameStateData> & { node: string }) {
    this.node = data.node;
    this.timeOfDay = data.timeOfDay ?? 'day';
    this.flags = new Set(data.flags ?? []);
    this.inventory = new Set(data.inventory ?? []);
    this.visited = new Set(data.visited ?? []);
    this.usedLinks = new Set(data.usedLinks ?? []);
    this.values = new Map(Object.entries(data.values ?? {}));
    this.quests = [...(data.quests ?? [])];
    this.partyHp = new Map(Object.entries(data.partyHp ?? {}));
    this.position = data.pos ? { x: data.pos[0], y: data.pos[1], z: data.pos[2] } : null;
  }

  /** After a fight: keep each hero's hit points (`max` per hero says which count as full). */
  setPartyHp(hp: Readonly<Record<string, number>>, max: Readonly<Record<string, number>>): void {
    const before = JSON.stringify([...this.partyHp].sort());
    this.partyHp.clear();
    for (const [id, v] of Object.entries(hp)) if (v < (max[id] ?? Infinity)) this.partyHp.set(id, v);
    if (JSON.stringify([...this.partyHp].sort()) !== before) this.changed();
  }

  /** Rest: everyone back to full health. */
  healParty(): void {
    if (!this.partyHp.size) return;
    this.partyHp.clear();
    this.changed();
  }

  /** On/off flags; a flag holding a word also counts as set. */
  hasFlag(flag: string): boolean {
    return this.flags.has(flag) || this.values.has(flag);
  }

  /** The word a flag holds, true/false for on/off flags. */
  flagValue(flag: string): FlagValue {
    return this.values.get(flag) ?? this.flags.has(flag);
  }

  setFlag(flag: string, value: FlagValue = true): void {
    if (value === this.flagValue(flag)) return;
    this.flags.delete(flag);
    this.values.delete(flag);
    if (typeof value === 'string') this.values.set(flag, value);
    else if (value) this.flags.add(flag);
    this.changed();
  }

  quest(id: string): QuestState | null {
    return this.quests.find((q) => q.id === id) ?? null;
  }

  /** Add a quest to the log (or update it); returns false if it was already there unchanged. */
  addQuest(q: Omit<QuestState, 'status'> & { status?: QuestState['status'] }): boolean {
    const next: QuestState = { ...q, status: q.status ?? 'active' };
    const i = this.quests.findIndex((x) => x.id === q.id);
    if (i >= 0 && JSON.stringify(this.quests[i]) === JSON.stringify(next)) return false;
    if (i >= 0) this.quests[i] = next;
    else this.quests.push(next);
    this.changed();
    return true;
  }

  get activeQuests(): QuestState[] {
    return this.quests.filter((q) => q.status === 'active');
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
      values: Object.fromEntries([...this.values].sort(([a], [b]) => a.localeCompare(b))),
      quests: this.quests.map((q) => ({ ...q })),
      partyHp: Object.fromEntries([...this.partyHp].sort(([a], [b]) => a.localeCompare(b))),
      ...(this.position ? { pos: [round2(this.position.x), round2(this.position.y), round2(this.position.z)] as const } : {}),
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
  const values = o.values ?? {};
  if (typeof values !== 'object' || values === null || Array.isArray(values)) return null;
  if (!Object.values(values).every((x) => typeof x === 'string')) return null;
  const quests = o.quests ?? [];
  if (!Array.isArray(quests) || !quests.every(isQuest)) return null;
  const partyHp = o.partyHp ?? {};
  if (typeof partyHp !== 'object' || partyHp === null || Array.isArray(partyHp)) return null;
  if (!Object.values(partyHp).every((x) => typeof x === 'number' && Number.isFinite(x) && x >= 0)) return null;
  let pos: [number, number, number] | null = null;
  if (o.pos !== undefined) {
    if (!Array.isArray(o.pos) || o.pos.length !== 3 || !o.pos.every((x) => typeof x === 'number' && Number.isFinite(x))) return null;
    pos = [o.pos[0] as number, o.pos[1] as number, o.pos[2] as number];
  }
  return {
    node: o.node,
    timeOfDay: o.timeOfDay as TimeOfDay,
    flags,
    inventory,
    visited,
    usedLinks,
    values: values as Record<string, string>,
    quests: quests as QuestState[],
    partyHp: partyHp as Record<string, number>,
    ...(pos ? { pos } : {}),
  };
}

function round2(v: number): number {
  return Math.round(v * 100) / 100;
}

function isQuest(q: unknown): q is QuestState {
  if (typeof q !== 'object' || q === null) return false;
  const o = q as Record<string, unknown>;
  return (
    typeof o.id === 'string' &&
    typeof o.title === 'string' &&
    typeof o.objective === 'string' &&
    (o.marker === null || typeof o.marker === 'string') &&
    (o.status === 'active' || o.status === 'done')
  );
}
