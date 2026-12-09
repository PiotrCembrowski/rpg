import { PIXEL_SCALE_CHOICES, type PixelScaleSetting } from '../../engine/scale';
import { browserStorage, type StorageLike } from '../storage';

export const SETTINGS_KEY = 'ashenVow.settings.v1';

export const VOLUME_MIN = 0;
export const VOLUME_MAX = 10;

export interface Settings {
  /** 0–10 steps. */
  readonly musicVolume: number;
  /** 0–10 steps. */
  readonly sfxVolume: number;
  readonly fullscreen: boolean;
  readonly pixelScale: PixelScaleSetting;
}

export const DEFAULT_SETTINGS: Settings = {
  musicVolume: 7,
  sfxVolume: 7,
  fullscreen: false,
  pixelScale: 'auto',
};

/** Every pixel-scale choice, in the order Options cycles through them. */
export const PIXEL_SCALE_OPTIONS: readonly PixelScaleSetting[] = ['auto', ...PIXEL_SCALE_CHOICES];

/** Coerce anything (old/corrupt saved JSON) into valid settings. */
export function sanitizeSettings(raw: unknown): Settings {
  const o = typeof raw === 'object' && raw !== null ? (raw as Record<string, unknown>) : {};
  return {
    musicVolume: volume(o.musicVolume, DEFAULT_SETTINGS.musicVolume),
    sfxVolume: volume(o.sfxVolume, DEFAULT_SETTINGS.sfxVolume),
    fullscreen: typeof o.fullscreen === 'boolean' ? o.fullscreen : DEFAULT_SETTINGS.fullscreen,
    pixelScale: PIXEL_SCALE_OPTIONS.includes(o.pixelScale as PixelScaleSetting)
      ? (o.pixelScale as PixelScaleSetting)
      : DEFAULT_SETTINGS.pixelScale,
  };
}

function volume(v: unknown, fallback: number): number {
  if (typeof v !== 'number' || !Number.isFinite(v)) return fallback;
  return Math.min(VOLUME_MAX, Math.max(VOLUME_MIN, Math.round(v)));
}

/** Volume ± delta, clamped to 0–10 (used by ←/→). */
export function stepVolume(value: number, delta: number): number {
  return Math.min(VOLUME_MAX, Math.max(VOLUME_MIN, value + delta));
}

/** Volume +1, wrapping 10 → 0 (used by Enter/click on the row). */
export function cycleVolume(value: number): number {
  return value >= VOLUME_MAX ? VOLUME_MIN : value + 1;
}

/** Next/previous entry of `options`, wrapping. */
export function cycleOption<T>(options: readonly T[], current: T, delta: number): T {
  const i = options.indexOf(current);
  const n = options.length;
  const next = ((i < 0 ? 0 : i + delta) % n + n) % n;
  return options[next] as T;
}

type Listener = (settings: Settings) => void;

/** Loads, validates, persists and broadcasts player settings. */
export class SettingsService {
  private value: Settings;
  private listeners: Listener[] = [];

  constructor(private readonly storage: StorageLike | null = browserStorage()) {
    this.value = this.read();
  }

  get(): Settings {
    return this.value;
  }

  update(patch: Partial<Settings>): Settings {
    this.value = sanitizeSettings({ ...this.value, ...patch });
    try {
      this.storage?.setItem(SETTINGS_KEY, JSON.stringify(this.value));
    } catch {
      // Storage full or blocked: keep the in-memory value for this session.
    }
    for (const fn of this.listeners) fn(this.value);
    return this.value;
  }

  subscribe(fn: Listener): () => void {
    this.listeners.push(fn);
    return () => {
      this.listeners = this.listeners.filter((l) => l !== fn);
    };
  }

  private read(): Settings {
    try {
      const raw = this.storage?.getItem(SETTINGS_KEY);
      return sanitizeSettings(raw ? JSON.parse(raw) : null);
    } catch {
      return DEFAULT_SETTINGS;
    }
  }
}
