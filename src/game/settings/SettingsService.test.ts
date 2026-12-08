import { describe, expect, it, vi } from 'vitest';
import { MemoryStorage } from '../storage';
import {
  DEFAULT_SETTINGS,
  PIXEL_SCALE_OPTIONS,
  SETTINGS_KEY,
  SettingsService,
  cycleOption,
  cycleVolume,
  sanitizeSettings,
  stepVolume,
} from './SettingsService';

describe('SettingsService persistence', () => {
  it('uses the ashenVow.settings.v1 key', () => {
    expect(SETTINGS_KEY).toBe('ashenVow.settings.v1');
  });

  it('starts from defaults', () => {
    expect(new SettingsService(new MemoryStorage()).get()).toEqual(DEFAULT_SETTINGS);
  });

  it('persists changes across instances (page reloads)', () => {
    const storage = new MemoryStorage();
    new SettingsService(storage).update({ musicVolume: 3, sfxVolume: 10, fullscreen: true, pixelScale: 4 });
    expect(new SettingsService(storage).get()).toEqual({
      musicVolume: 3,
      sfxVolume: 10,
      fullscreen: true,
      pixelScale: 4,
    });
    expect(JSON.parse(storage.getItem(SETTINGS_KEY) ?? '')).toMatchObject({ musicVolume: 3 });
  });

  it('merges partial updates', () => {
    const s = new SettingsService(new MemoryStorage());
    s.update({ musicVolume: 2 });
    s.update({ pixelScale: 3 });
    expect(s.get()).toEqual({ ...DEFAULT_SETTINGS, musicVolume: 2, pixelScale: 3 });
  });

  it('recovers from corrupt stored data', () => {
    const storage = new MemoryStorage();
    storage.setItem(SETTINGS_KEY, '{not json');
    expect(new SettingsService(storage).get()).toEqual(DEFAULT_SETTINGS);
  });

  it('notifies subscribers and stops after unsubscribe', () => {
    const s = new SettingsService(new MemoryStorage());
    const fn = vi.fn();
    const off = s.subscribe(fn);
    s.update({ sfxVolume: 1 });
    expect(fn).toHaveBeenCalledWith(expect.objectContaining({ sfxVolume: 1 }));
    off();
    s.update({ sfxVolume: 2 });
    expect(fn).toHaveBeenCalledTimes(1);
  });

  it('works without storage', () => {
    const s = new SettingsService(null);
    expect(s.update({ musicVolume: 0 }).musicVolume).toBe(0);
  });
});

describe('sanitizeSettings', () => {
  it('clamps and rounds volumes to 0–10 steps', () => {
    expect(sanitizeSettings({ musicVolume: 14, sfxVolume: -3 })).toMatchObject({ musicVolume: 10, sfxVolume: 0 });
    expect(sanitizeSettings({ musicVolume: 4.6 }).musicVolume).toBe(5);
  });

  it('rejects unknown pixel scales and bad types', () => {
    expect(sanitizeSettings({ pixelScale: 7, fullscreen: 'yes', musicVolume: '5' })).toEqual(DEFAULT_SETTINGS);
  });

  it('accepts every offered pixel scale', () => {
    for (const pixelScale of PIXEL_SCALE_OPTIONS) {
      expect(sanitizeSettings({ pixelScale }).pixelScale).toBe(pixelScale);
    }
  });
});

describe('option helpers', () => {
  it('offers Auto and 2×–6×', () => {
    expect(PIXEL_SCALE_OPTIONS).toEqual(['auto', 2, 3, 4, 5, 6]);
  });

  it('cycles options with wrap', () => {
    expect(cycleOption(PIXEL_SCALE_OPTIONS, 'auto', 1)).toBe(2);
    expect(cycleOption(PIXEL_SCALE_OPTIONS, 6, 1)).toBe('auto');
    expect(cycleOption(PIXEL_SCALE_OPTIONS, 'auto', -1)).toBe(6);
  });

  it('steps volume without wrapping', () => {
    expect(stepVolume(10, 1)).toBe(10);
    expect(stepVolume(0, -1)).toBe(0);
    expect(stepVolume(5, -1)).toBe(4);
  });

  it('cycles volume with wrap on confirm', () => {
    expect(cycleVolume(9)).toBe(10);
    expect(cycleVolume(10)).toBe(0);
  });
});
