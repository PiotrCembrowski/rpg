import { describe, expect, it } from 'vitest';
import { MemoryStorage, type StorageLike } from '../storage';
import { SAVE_KEY, SaveService } from './SaveService';

describe('SaveService.hasSave', () => {
  it('uses the ashenVow.save.v1 key', () => {
    expect(SAVE_KEY).toBe('ashenVow.save.v1');
  });

  it('is false with no save', () => {
    expect(new SaveService(new MemoryStorage()).hasSave()).toBe(false);
  });

  it('is true after saving, and survives a new instance (reload)', () => {
    const storage = new MemoryStorage();
    new SaveService(storage).save({ sceneId: 'prologue', party: ['aldric', 'elira'] });
    const reloaded = new SaveService(storage);
    expect(reloaded.hasSave()).toBe(true);
    expect(reloaded.load()).toMatchObject({ version: 1, sceneId: 'prologue', party: ['aldric', 'elira'] });
  });

  it('is false after clearing', () => {
    const s = new SaveService(new MemoryStorage());
    s.save({ sceneId: 'x', party: [] });
    s.clear();
    expect(s.hasSave()).toBe(false);
  });

  it.each([
    ['not json', '{oops'],
    ['wrong version', JSON.stringify({ version: 2, savedAt: 'x', sceneId: 'x', party: [] })],
    ['unknown hero', JSON.stringify({ version: 1, savedAt: 'x', sceneId: 'x', party: ['merlin'] })],
    ['missing fields', JSON.stringify({ version: 1 })],
    ['null', 'null'],
  ])('is false for a corrupt save (%s)', (_name, raw) => {
    const storage = new MemoryStorage();
    storage.setItem(SAVE_KEY, raw);
    expect(new SaveService(storage).hasSave()).toBe(false);
  });

  it('is false when storage is unavailable', () => {
    expect(new SaveService(null).hasSave()).toBe(false);
  });

  it('is false when storage throws', () => {
    const throwing: StorageLike = {
      getItem: () => {
        throw new Error('SecurityError');
      },
      setItem: () => {},
      removeItem: () => {},
    };
    expect(new SaveService(throwing).hasSave()).toBe(false);
  });

  it('New Game replaces the save (the manor autosaves), so the title asks first', () => {
    expect(new SaveService(new MemoryStorage()).newGameOverwritesSave).toBe(true);
  });
});
