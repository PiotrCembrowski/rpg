import { CROSS_CURSOR, el, pixelGlyph } from './dom';
import type { MenuItem, MenuModel } from './MenuModel';

export interface MenuViewOptions<Id extends string> {
  /** Accessible name of the menu. */
  label: string;
  className?: string;
  /** Top-left of the first item's text, logical pixels. */
  x: number;
  y: number;
  /** Logical pixels between items. */
  step: number;
  onConfirm(item: MenuItem<Id>): void;
  /** Add extra content to a row (e.g. option values). */
  decorate?(row: HTMLLIElement, button: HTMLButtonElement, item: MenuItem<Id>): void;
}

/**
 * Renders a MenuModel as real <button>s in the overlay. Selection and focus
 * are kept in step: the selected item is always the focused one, and hover /
 * Tab focus update the model.
 */
export class MenuView<Id extends string = string> {
  readonly root: HTMLElement;
  private buttons: HTMLButtonElement[] = [];

  constructor(
    parent: HTMLElement,
    readonly model: MenuModel<Id>,
    private readonly opts: MenuViewOptions<Id>,
  ) {
    this.root = el('nav', {
      className: `menu ${opts.className ?? ''}`.trim(),
      attrs: { 'aria-label': opts.label },
    });
    this.root.style.setProperty('--x', String(opts.x));
    this.root.style.setProperty('--y', String(opts.y));
    this.root.style.setProperty('--step', String(opts.step));
    parent.append(this.root);
    this.build();
  }

  /** Rebuild rows (labels/disabled state changed). */
  build(): void {
    const list = el('ul');
    this.buttons = this.model.items.map((item, index) => {
      const button = el('button', { className: 'menu-item', attrs: { type: 'button' } }, [
        pixelGlyph(CROSS_CURSOR, 'cursor'),
        el('span', { className: 'label', text: item.label }),
      ]);
      button.disabled = !!item.disabled;
      button.addEventListener('pointermove', () => {
        if (this.model.select(index)) this.sync();
      });
      button.addEventListener('focus', () => {
        if (this.model.select(index)) this.sync();
      });
      button.addEventListener('click', () => {
        this.model.select(index);
        this.sync();
        this.opts.onConfirm(item);
      });
      const row = el('li', {}, [button]);
      row.style.setProperty('--i', String(index));
      this.opts.decorate?.(row, button, item);
      list.append(row);
      return button;
    });
    this.root.replaceChildren(list);
    this.sync();
  }

  /** Reflect the model's selection in classes and focus. */
  sync(focus = true): void {
    const selected = this.model.selectedIndex;
    this.buttons.forEach((b, i) => {
      const on = i === selected;
      b.classList.toggle('is-selected', on);
      if (on) b.setAttribute('aria-current', 'true');
      else b.removeAttribute('aria-current');
    });
    const target = this.buttons[selected];
    if (focus && target && document.activeElement !== target) target.focus({ preventScroll: true });
  }

  /** Default keyboard handling. Returns true if the action was consumed. */
  handle(action: 'up' | 'down' | 'confirm'): boolean {
    if (action === 'confirm') {
      const item = this.model.selected;
      if (item && !item.disabled) this.opts.onConfirm(item);
      return true;
    }
    this.model.move(action === 'up' ? -1 : 1);
    this.sync();
    return true;
  }

  buttonFor(index: number): HTMLButtonElement | undefined {
    return this.buttons[index];
  }

  destroy(): void {
    this.root.remove();
  }
}
