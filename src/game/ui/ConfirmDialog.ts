import type { InputAction } from '../../engine/input';
import { el } from './dom';
import { MenuModel } from './MenuModel';
import { MenuView } from './MenuView';

type Choice = 'yes' | 'no';

/** Modal yes/no prompt in the menu style. "No" is preselected. */
export class ConfirmDialog {
  private readonly root: HTMLElement;
  private readonly menu: MenuView<Choice>;

  constructor(
    parent: HTMLElement,
    message: string,
    labels: { yes: string; no: string },
    private readonly onChoice: (yes: boolean) => void,
  ) {
    const id = `dlg-${Math.random().toString(36).slice(2)}`;
    this.root = el('div', {
      className: 'dialog',
      attrs: { role: 'alertdialog', 'aria-modal': 'true', 'aria-labelledby': id },
    });
    this.root.append(el('p', { className: 'dialog-message', text: message, attrs: { id } }));
    parent.append(this.root);
    const model = new MenuModel<Choice>(
      [
        { id: 'yes', label: labels.yes },
        { id: 'no', label: labels.no },
      ],
      'no',
    );
    this.menu = new MenuView(this.root, model, {
      label: message,
      className: 'dialog-menu',
      x: 0,
      y: 0,
      step: 13,
      onConfirm: (item) => this.onChoice(item.id === 'yes'),
    });
  }

  handle(action: InputAction): void {
    if (action === 'back') this.onChoice(false);
    else if (action === 'up' || action === 'down' || action === 'confirm') this.menu.handle(action);
  }

  destroy(): void {
    this.root.remove();
  }
}
