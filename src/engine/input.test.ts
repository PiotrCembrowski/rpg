import { describe, expect, it } from 'vitest';
import { keyToAction } from './input';

describe('keyToAction', () => {
  it.each([
    ['ArrowUp', 'up'],
    ['KeyW', 'up'],
    ['ArrowDown', 'down'],
    ['KeyS', 'down'],
    ['ArrowLeft', 'left'],
    ['ArrowRight', 'right'],
    ['Enter', 'confirm'],
    ['NumpadEnter', 'confirm'],
    ['Space', 'confirm'],
    ['Escape', 'back'],
    ['Backspace', 'back'],
  ])('%s → %s', (code, action) => {
    expect(keyToAction(code)).toBe(action);
  });

  it('ignores unrelated keys', () => {
    expect(keyToAction('KeyQ')).toBeNull();
    expect(keyToAction('Tab')).toBeNull();
  });
});
