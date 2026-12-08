import type { InputAction } from '../../engine/input';
import type { Scene } from '../../engine/scene';
import type { GameContext } from '../GameContext';
import { HERO_IDS } from '../heroes/heroTypes';
import { ConfirmDialog } from '../ui/ConfirmDialog';
import { ARROW_DOWN, ARROW_UP, el, pixelGlyph } from '../ui/dom';
import { MenuModel } from '../ui/MenuModel';
import { MenuView } from '../ui/MenuView';
import { OptionsScene } from './OptionsScene';
import { PartyScene } from './PartyScene';

export type TitleItemId = 'new' | 'load' | 'options';

export const TITLE_MENU_ITEMS = [
  { id: 'new', label: 'New Game' },
  { id: 'load', label: 'Load Game' },
  { id: 'options', label: 'Options' },
] as const satisfies ReadonlyArray<{ id: TitleItemId; label: string }>;

export class TitleScene implements Scene {
  private root: HTMLElement | null = null;
  private menu: MenuView<TitleItemId> | null = null;
  private dialog: ConfirmDialog | null = null;
  private unsubscribeTouch: (() => void) | null = null;

  constructor(
    private readonly game: GameContext,
    private readonly initialItem: TitleItemId = 'new',
  ) {}

  enter(): void {
    const g = this.game;
    const root = el('div', { className: 'scene title-scene' });
    root.append(
      el('h1', { className: 'game-title' }, [
        el('span', { text: 'The Ashen' }),
        el('span', { text: 'Vow' }),
      ]),
      el('p', { className: 'tagline', text: 'STEEL · SACRIFICE · FAITH' }),
      el('p', { className: 'version', text: `v${g.version}` }),
      el('p', { className: 'hint', attrs: { 'aria-hidden': 'true' } }, [
        pixelGlyph(ARROW_UP, 'hint-glyph'),
        pixelGlyph(ARROW_DOWN, 'hint-glyph'),
        el('span', { text: 'choose · Enter confirm' }),
      ]),
    );
    g.display.ui.append(root);
    this.root = root;

    const toggleTouch = () => root.classList.toggle('touch', g.input.usedTouch);
    toggleTouch();
    this.unsubscribeTouch = g.input.onFirstTouch(toggleTouch);

    const hasSave = g.saves.hasSave();
    const model = new MenuModel<TitleItemId>(
      TITLE_MENU_ITEMS.map((i) => ({ ...i, disabled: i.id === 'load' && !hasSave })),
      this.initialItem,
    );
    this.menu = new MenuView(root, model, {
      label: 'Main menu',
      className: 'title-menu',
      x: 22,
      y: 107,
      step: 13,
      onConfirm: (item) => this.choose(item.id),
    });
  }

  exit(): void {
    this.dialog?.destroy();
    this.unsubscribeTouch?.();
    this.root?.remove();
    this.root = this.menu = this.dialog = null;
  }

  update(dt: number): void {
    this.game.backdrop.update(dt);
  }

  render(ctx: CanvasRenderingContext2D): void {
    this.game.backdrop.render(ctx);
  }

  onAction(action: InputAction): void {
    if (this.dialog) return this.dialog.handle(action);
    if (action === 'up' || action === 'down' || action === 'confirm') this.menu?.handle(action);
  }

  private choose(id: TitleItemId): void {
    const g = this.game;
    switch (id) {
      case 'new':
        if (g.saves.hasSave() && g.saves.newGameOverwritesSave) this.confirmNewGame();
        else this.startNewGame();
        return;
      case 'load': {
        const save = g.saves.load();
        if (!save) return; // Disabled in the menu; guard anyway.
        g.scenes.switchTo(
          new PartyScene(g, { mode: 'load', save, onBack: () => g.scenes.switchTo(new TitleScene(g, 'load')) }),
        );
        return;
      }
      case 'options':
        g.scenes.switchTo(new OptionsScene(g, () => g.scenes.switchTo(new TitleScene(g, 'options'))));
        return;
    }
  }

  private confirmNewGame(): void {
    if (!this.root || !this.menu) return;
    this.menu.root.inert = true;
    this.dialog = new ConfirmDialog(
      this.root,
      'Start a new game? Your current progress will not be deleted.',
      { yes: 'Start', no: 'Cancel' },
      (yes) => {
        this.dialog?.destroy();
        this.dialog = null;
        if (this.menu) {
          this.menu.root.inert = false;
          this.menu.sync();
        }
        if (yes) this.startNewGame();
      },
    );
  }

  private startNewGame(): void {
    const g = this.game;
    // TODO(story): replace with the first real scene once it exists.
    g.scenes.switchTo(
      new PartyScene(g, { mode: 'new', party: HERO_IDS, onBack: () => g.scenes.switchTo(new TitleScene(g, 'new')) }),
    );
  }
}
