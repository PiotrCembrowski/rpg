import { timeAtLeast, type GameState } from './GameState';
import type { LocationGraph } from './LocationGraph';
import { CONDITIONS, ITEM_LOCKS, LOCK_TEXTS, REST_POINTS, type Condition, type ConditionId } from './lockConfig';

/** A lock on one move, with the text to show while it is shut. */
export interface Lock {
  /** null: a lock text with no mapped condition (stays shut; see lockConfig). */
  readonly condition: ConditionId | null;
  readonly text: string;
}

export interface LockResult {
  readonly open: boolean;
  /** Text of the first lock that is shut. */
  readonly text: string | null;
}

/** Condition for a lock text, or null if the text isn't in LOCK_TEXTS. */
export function conditionForText(text: string): ConditionId | null {
  return LOCK_TEXTS[text] ?? null;
}

/** Is the condition met for a move that starts in `from`? */
export function conditionMet(id: ConditionId, state: GameState, from: string): boolean {
  const c: Condition = CONDITIONS[id];
  switch (c.kind) {
    case 'flag':
      return state.hasFlag(c.flag);
    case 'items':
      return c.items.every((i) => state.hasItem(i));
    case 'time':
      return timeAtLeast(state.timeOfDay, c.atLeast);
    case 'openFrom':
      return state.hasFlag(c.flag) || from === c.side;
    case 'oneWay':
      return from === c.from;
    case 'never':
      return false;
  }
}

/**
 * All locks on the move from → to: the exit's own text (if any), the graph
 * connection's text, and key-item locks. Duplicate conditions are merged,
 * keeping the first (most specific) text.
 */
export function locksOnMove(graph: LocationGraph, from: string, to: string, exitLocked: string | null = null): Lock[] {
  const locks: Lock[] = [];
  const add = (condition: ConditionId | null, text: string) => {
    if (condition !== null && locks.some((l) => l.condition === condition)) return;
    locks.push({ condition, text });
  };
  if (exitLocked) add(conditionForText(exitLocked), exitLocked);
  const conn = graph.has(from) ? graph.connection(from, to) : null;
  if (conn?.locked) add(conditionForText(conn.locked), conn.locked);
  for (const l of ITEM_LOCKS) {
    const hit = 'node' in l ? l.node === to : (l.a === from && l.b === to) || (l.b === from && l.a === to);
    if (hit) add(l.condition, l.text);
  }
  return locks;
}

export function checkMove(graph: LocationGraph, state: GameState, from: string, to: string, exitLocked: string | null = null): LockResult {
  for (const lock of locksOnMove(graph, from, to, exitLocked)) {
    if (lock.condition === null || !conditionMet(lock.condition, state, from)) return { open: false, text: lock.text };
  }
  return { open: true, text: null };
}

/**
 * Record a move that was allowed: "opened from this side" locks stay open,
 * and the link used is remembered (for the map's link letters).
 */
export function applyMove(graph: LocationGraph, state: GameState, from: string, to: string, exitLocked: string | null = null): void {
  for (const lock of locksOnMove(graph, from, to, exitLocked)) {
    const c: Condition | null = lock.condition ? CONDITIONS[lock.condition] : null;
    if (c?.kind === 'openFrom' && from === c.side) state.setFlag(c.flag);
  }
  const conn = graph.has(from) ? graph.connection(from, to) : null;
  if (conn?.linkId) state.useLink(conn.linkId);
}

/** Every lock text used anywhere is mapped (checked by the tests). */
export function unmappedLockTexts(texts: Iterable<string>): string[] {
  return [...new Set(texts)].filter((t) => conditionForText(t) === null);
}

export function isRestPoint(node: string, state: GameState): boolean {
  return REST_POINTS.some((r) => r.node === node && (!r.flag || state.hasFlag(r.flag)));
}
