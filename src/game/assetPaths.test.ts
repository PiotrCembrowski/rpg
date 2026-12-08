import { describe, expect, it } from 'vitest';
import { resolveAssetPath } from './assetPaths';

describe('resolveAssetPath', () => {
  it('resolves heroes.json paths', () => {
    expect(resolveAssetPath('sprites/heroes', 'heroes_sheet.png')).toBe('sprites/heroes/heroes_sheet.png');
    expect(resolveAssetPath('sprites/heroes', '../../ui/title_bg.png')).toBe('ui/title_bg.png');
    expect(resolveAssetPath('sprites/heroes', './a/../b.png')).toBe('sprites/heroes/b.png');
  });

  it('refuses to leave assets/', () => {
    expect(() => resolveAssetPath('ui', '../../x.png')).toThrow();
  });
});
