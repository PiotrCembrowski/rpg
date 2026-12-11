import type { InputAction } from '../../engine/input';
import type { Scene } from '../../engine/scene';
import type { GameContext } from '../GameContext';
import { ConfirmDialog } from '../ui/ConfirmDialog';
import { ARROW_DOWN, ARROW_UP, el, pixelGlyph } from '../ui/dom';
import { MenuModel } from '../ui/MenuModel';
import { MenuView } from '../ui/MenuView';
import { OptionsScene } from './OptionsScene';
import { ExplorationScene } from '../exploration/ExplorationScene';
import { SCENES } from '../exploration/sceneRegistry';
import { GameState } from '../manor/GameState';
import { ManorSession, isLocation, migrateWorld } from '../manor/ManorSession';
import { LEGACY_ASHFORD } from '../story/ashford';
import { NEW_GAME_LOCATION } from '../story/story';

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
  /** True while a scene is loading, so a double press can't start two. */
  private starting = false;

  constructor(
    private readonly game: GameContext,
    private readonly initialItem: TitleItemId = 'new',
  ) {}

  enter(): void {
    const g = this.game;
    g.audio.stopAll();
    const root = el('div', { className: 'scene low-res title-scene' });
    root.append(
      el('h1', { className: 'game-title' }, [
        el('span', { text: 'The Light' }),
        el('span', { text: 'and Dark' }),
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
        // A save in the chapel square from before the prologue ended plays it again (prologue_done unset).
        // Saves from the old 2D Ashford resume in the rebuilt town (migrateWorld).
        const world = save.world ? migrateWorld(save.world) : null;
        const sceneId = LEGACY_ASHFORD[save.sceneId] ?? save.sceneId;
        if (world && isLocation(world.node)) this.start(() => ManorSession.fromSave(g, world).start());
        else if (isLocation(sceneId)) this.start(() => new ManorSession(g, new GameState({ node: sceneId })).start());
        else if (SCENES.has(save.sceneId)) this.start(() => this.openScene(save.sceneId));
        else this.startNewGame();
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
      'Start a new game? Your saved progress will be replaced.',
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

  /** New Game: the prologue in Ashford's chapel square. */
  private startNewGame(): void {
    this.start(() => ManorSession.newGame(this.game, NEW_GAME_LOCATION).start());
  }

  private async openScene(sceneKey: string): Promise<void> {
    const scene = await ExplorationScene.create(this.game, sceneKey);
    if (this.game.scenes.current === this) this.game.scenes.switchTo(scene);
  }

  private start(run: () => Promise<void>): void {
    if (this.starting) return;
    this.starting = true;
    run()
      .catch((err: unknown) => console.error('Could not start the game', err))
      .finally(() => {
        this.starting = false;
      });
  }
}
