import type { InputAction } from '../../engine/input';
import type { Scene } from '../../engine/scene';
import type { GameContext } from '../GameContext';
import { getHero, HEROES_MANIFEST } from '../heroes/heroes';
import type { HeroId } from '../heroes/heroTypes';
import type { SaveData } from '../save/SaveService';
import { drawLineup, type HeroPlacement } from '../title/backdrop';
import { el } from '../ui/dom';
import { MenuModel } from '../ui/MenuModel';
import { MenuView } from '../ui/MenuView';

export type PartySceneParams =
  | { mode: 'new'; party: readonly HeroId[]; onBack: () => void }
  | { mode: 'load'; save: SaveData; onBack: () => void };

/** Ground line the title heroes stand on (feet row). Kept here so all scenes share it. */
const GROUND_TOP = 112;
const SPACING = 64;

/**
 * Placeholder for the game's first scene: shows the party and a Back item.
 * TODO(story): replace with the real opening scene / save loading.
 */
export class PartyScene implements Scene {
  private root: HTMLElement | null = null;
  private menu: MenuView<'back'> | null = null;
  private readonly lineup: HeroPlacement[];

  constructor(
    private readonly game: GameContext,
    private readonly params: PartySceneParams,
  ) {
    const party = params.mode === 'new' ? params.party : params.save.party;
    // Same back-to-front order as the title screen, centred.
    const ordered = HEROES_MANIFEST.titleScreen.drawOrder.filter((id) => party.includes(id));
    const width = HEROES_MANIFEST.spriteSize.w + SPACING * (ordered.length - 1);
    const left = Math.floor((320 - width) / 2);
    this.lineup = ordered.map((id, i) => ({ id, topLeft: { x: left + i * SPACING, y: GROUND_TOP } }));
  }

  enter(): void {
    const p = this.params;
    const root = el('div', { className: 'scene party-scene' });
    const subtitle =
      p.mode === 'new'
        ? 'The company gathers. The first chapter is not written yet.'
        : `Save from ${new Date(p.save.savedAt).toLocaleString()}. Loading is not wired up yet.`;
    root.append(
      el('h1', { className: 'screen-title', text: p.mode === 'new' ? 'A Vow Is Sworn' : 'The Vow Resumes' }),
      el('p', { className: 'subtitle', text: subtitle }),
    );
    const names = el('ul', { className: 'hero-names', attrs: { 'aria-label': 'Party' } });
    for (const { id, topLeft } of this.lineup) {
      const hero = getHero(id);
      const li = el('li', {}, [
        el('span', { className: 'hero-name', text: hero.name }),
        el('span', { className: 'hero-class', text: hero.class }),
      ]);
      li.style.setProperty('--cx', String(topLeft.x + HEROES_MANIFEST.spriteSize.w / 2));
      names.append(li);
    }
    root.append(names);
    this.game.display.ui.append(root);
    this.root = root;
    this.menu = new MenuView(root, new MenuModel([{ id: 'back', label: 'Back' }]), {
      label: 'Party',
      x: 22,
      y: 64,
      step: 13,
      onConfirm: () => p.onBack(),
    });
  }

  exit(): void {
    this.root?.remove();
    this.root = this.menu = null;
  }

  update(dt: number): void {
    this.game.backdrop.update(dt);
  }

  render(ctx: CanvasRenderingContext2D): void {
    this.game.backdrop.render(ctx, { heroes: false });
    drawLineup(ctx, this.game.assets, this.game.heroSprites, this.lineup);
  }

  onAction(action: InputAction): void {
    if (action === 'back') this.params.onBack();
    else if (action === 'up' || action === 'down' || action === 'confirm') this.menu?.handle(action);
  }
}
