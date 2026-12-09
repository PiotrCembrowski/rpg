import { HERO_IDS, type HeroId } from '../heroes/heroTypes';
import { parseGameState, type GameStateData } from '../manor/GameState';
import { browserStorage, type StorageLike } from '../storage';

export const SAVE_KEY = 'ashenVow.save.v1';

export interface SaveData {
  readonly version: 1;
  /** ISO timestamp. */
  readonly savedAt: string;
  /** Location (manor node id) or scene to resume in. */
  readonly sceneId: string;
  readonly party: readonly HeroId[];
  /** Flags, key items, visited rooms, time of day (absent in older saves). */
  readonly world?: GameStateData;
}

/**
 * Minimal single-slot save store backed by localStorage. The manor autosaves
 * on every room change, so a New Game replaces the save (the title screen
 * asks first).
 */
export class SaveService {
  /**
   * Whether starting a new game overwrites the existing save. The title screen
   * only asks for confirmation when this is true.
   */
  readonly newGameOverwritesSave: boolean = true;

  constructor(private readonly storage: StorageLike | null = browserStorage()) {}

  hasSave(): boolean {
    return this.load() !== null;
  }

  load(): SaveData | null {
    let raw: string | null;
    try {
      raw = this.storage?.getItem(SAVE_KEY) ?? null;
    } catch {
      return null;
    }
    if (!raw) return null;
    try {
      return parseSave(JSON.parse(raw));
    } catch {
      return null;
    }
  }

  save(data: Omit<SaveData, 'version' | 'savedAt'>, now = new Date()): SaveData {
    const full: SaveData = { version: 1, savedAt: now.toISOString(), ...data };
    this.storage?.setItem(SAVE_KEY, JSON.stringify(full));
    return full;
  }

  clear(): void {
    this.storage?.removeItem(SAVE_KEY);
  }
}

function parseSave(v: unknown): SaveData | null {
  if (typeof v !== 'object' || v === null) return null;
  const o = v as Record<string, unknown>;
  if (o.version !== 1) return null;
  if (typeof o.savedAt !== 'string' || typeof o.sceneId !== 'string') return null;
  if (!Array.isArray(o.party)) return null;
  const ids = HERO_IDS as readonly string[];
  if (!o.party.every((p) => typeof p === 'string' && ids.includes(p))) return null;
  const base = { version: 1 as const, savedAt: o.savedAt, sceneId: o.sceneId, party: o.party as HeroId[] };
  if (o.world === undefined) return base;
  const world = parseGameState(o.world);
  return world ? { ...base, world } : null;
}
