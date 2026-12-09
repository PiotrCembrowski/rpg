import { describe, expect, it } from 'vitest';
import { MenuModel, type MenuItem } from './MenuModel';

const title = (loadDisabled: boolean): MenuItem[] => [
  { id: 'new', label: 'New Game' },
  { id: 'load', label: 'Load Game', disabled: loadDisabled },
  { id: 'options', label: 'Options' },
];

describe('MenuModel', () => {
  it('starts on the first item', () => {
    expect(new MenuModel(title(false)).selected?.id).toBe('new');
  });

  it('moves down and up through enabled items', () => {
    const m = new MenuModel(title(false));
    m.move(1);
    expect(m.selected?.id).toBe('load');
    m.move(1);
    expect(m.selected?.id).toBe('options');
    m.move(-1);
    expect(m.selected?.id).toBe('load');
  });

  it('wraps around at both ends', () => {
    const m = new MenuModel(title(false));
    m.move(-1);
    expect(m.selected?.id).toBe('options');
    m.move(1);
    expect(m.selected?.id).toBe('new');
  });

  it('skips disabled items in both directions', () => {
    const m = new MenuModel(title(true));
    m.move(1);
    expect(m.selected?.id).toBe('options');
    m.move(-1);
    expect(m.selected?.id).toBe('new');
  });

  it('skips disabled items when wrapping', () => {
    const m = new MenuModel<string>(
      [
        { id: 'a', label: 'A', disabled: true },
        { id: 'b', label: 'B' },
        { id: 'c', label: 'C', disabled: true },
      ],
    );
    expect(m.selected?.id).toBe('b');
    expect(m.move(1)).toBe(false);
    expect(m.move(-1)).toBe(false);
    expect(m.selected?.id).toBe('b');
  });

  it('never selects a disabled initial item', () => {
    const m = new MenuModel(title(true), 'load');
    expect(m.selected?.id).toBe('options');
  });

  it('honours an enabled initial item', () => {
    expect(new MenuModel(title(false), 'options').selected?.id).toBe('options');
  });

  it('has no selection when everything is disabled', () => {
    const m = new MenuModel([{ id: 'x', label: 'X', disabled: true }]);
    expect(m.selectedIndex).toBe(-1);
    expect(m.selected).toBeNull();
    expect(m.move(1)).toBe(false);
  });

  it('pointer select ignores disabled items', () => {
    const m = new MenuModel(title(true));
    expect(m.select(1)).toBe(false);
    expect(m.selected?.id).toBe('new');
    expect(m.select(2)).toBe(true);
    expect(m.selected?.id).toBe('options');
    expect(m.select(99)).toBe(false);
  });

  it('moves off an item that becomes disabled', () => {
    const m = new MenuModel(title(false), 'load');
    m.setDisabled('load', true);
    expect(m.selected?.id).toBe('options');
    m.setDisabled('load', false);
    m.move(-1);
    expect(m.selected?.id).toBe('load');
  });
});
