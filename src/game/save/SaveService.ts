import { HERO_IDS, type HeroId } from '../heroes/heroTypes';
import { browserStorage, type StorageLike } from '../storage';

export const SAVE_KEY = 'ashenVow.save.v1';

export interface SaveData {
  readonly version: 1;
  /** ISO timestamp. */
  readonly savedAt: string;
  /** Scene to resume in. */
  readonly sceneId: string;
  readonly party: readonly HeroId[];
}

/**
 * Minimal single-slot save store backed by localStorage. Starting a New Game
 * never writes here, so it can't destroy progress.
 */
export class SaveService {
  /**
   * Whether starting a new game overwrites the existing save. The title screen
   * only asks for confirmation when this is true.
   */
  readonly newGameOverwritesSave: boolean = false;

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
  return { version: 1, savedAt: o.savedAt, sceneId: o.sceneId, party: o.party as HeroId[] };
}
