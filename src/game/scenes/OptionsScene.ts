import { fullscreenSupported, setFullscreen } from '../../engine/fullscreen';
import type { InputAction } from '../../engine/input';
import type { Scene } from '../../engine/scene';
import type { GameContext } from '../GameContext';
import {
  PIXEL_SCALE_OPTIONS,
  VOLUME_MAX,
  cycleOption,
  cycleVolume,
  stepVolume,
  type Settings,
} from '../settings/SettingsService';
import { ARROW_LEFT, ARROW_RIGHT, el, pixelGlyph } from '../ui/dom';
import { MenuModel, type MenuItem } from '../ui/MenuModel';
import { MenuView } from '../ui/MenuView';

type OptionId = 'music' | 'sfx' | 'fullscreen' | 'scale' | 'back';

interface ValueRow {
  readonly button: HTMLButtonElement;
  readonly value: HTMLElement;
  readonly label: string;
}

export function formatPixelScale(v: Settings['pixelScale']): string {
  return v === 'auto' ? 'Auto' : `${v}×`;
}

/** Options screen in the title style. Every change is saved immediately. */
export class OptionsScene implements Scene {
  private root: HTMLElement | null = null;
  private menu: MenuView<OptionId> | null = null;
  private status: HTMLElement | null = null;
  private readonly rows = new Map<OptionId, ValueRow>();
  private unsubscribe: (() => void) | null = null;

  constructor(
    private readonly game: GameContext,
    private readonly onBack: () => void,
  ) {}

  enter(): void {
    const root = el('div', { className: 'scene low-res options-scene' });
    root.append(el('h1', { className: 'screen-title', text: 'Options' }));
    this.status = el('p', { className: 'sr-only', attrs: { role: 'status', 'aria-live': 'polite' } });
    root.append(this.status);
    this.game.display.ui.append(root);
    this.root = root;

    const items: MenuItem<OptionId>[] = [
      { id: 'music', label: 'Music volume' },
      { id: 'sfx', label: 'SFX volume' },
      { id: 'fullscreen', label: 'Fullscreen', disabled: !fullscreenSupported() },
      { id: 'scale', label: 'Pixel scale' },
      { id: 'back', label: 'Back' },
    ];
    this.menu = new MenuView(root, new MenuModel(items), {
      label: 'Options',
      className: 'options-menu',
      x: 22,
      y: 60,
      step: 13,
      onConfirm: (item) => this.activate(item.id),
      decorate: (row, button, item) => this.decorate(row, button, item),
    });
    this.refresh();
    this.unsubscribe = this.game.settings.subscribe(() => this.refresh());
  }

  exit(): void {
    this.unsubscribe?.();
    this.root?.remove();
    this.root = this.menu = this.status = null;
    this.rows.clear();
  }

  update(dt: number): void {
    this.game.backdrop.update(dt);
  }

  render(ctx: CanvasRenderingContext2D): void {
    this.game.backdrop.render(ctx);
  }

  onAction(action: InputAction): void {
    const menu = this.menu;
    if (!menu) return;
    const id = menu.model.selected?.id;
    switch (action) {
      case 'back':
        this.onBack();
        return;
      case 'left':
      case 'right':
        if (id && id !== 'back') this.adjust(id, action === 'left' ? -1 : 1);
        return;
      default:
        menu.handle(action);
    }
  }

  private decorate(row: HTMLLIElement, button: HTMLButtonElement, item: MenuItem<OptionId>): void {
    if (item.id === 'back') return;
    const id = item.id;
    const arrow = (glyph: readonly string[], delta: number, verb: string) => {
      const b = el('button', {
        className: 'arrow',
        attrs: { type: 'button', tabindex: '-1', 'aria-label': `${verb} ${item.label}` },
      }, [pixelGlyph(glyph, 'arrow-glyph')]);
      b.disabled = !!item.disabled;
      b.addEventListener('click', () => {
        this.menu?.model.selectId(id);
        this.menu?.sync();
        this.adjust(id, delta);
      });
      return b;
    };
    const value = el('span', { className: 'value', attrs: { 'aria-hidden': 'true' } });
    row.append(el('span', { className: 'value-cell' }, [arrow(ARROW_LEFT, -1, 'Decrease'), value, arrow(ARROW_RIGHT, 1, 'Increase')]));
    this.rows.set(id, { button, value, label: item.label });
  }

  /** Enter / click on a row. */
  private activate(id: OptionId): void {
    const s = this.game.settings.get();
    switch (id) {
      case 'music':
        return this.set({ musicVolume: cycleVolume(s.musicVolume) }, id);
      case 'sfx':
        return this.set({ sfxVolume: cycleVolume(s.sfxVolume) }, id);
      case 'fullscreen':
        return this.toggleFullscreen(!s.fullscreen);
      case 'scale':
        return this.set({ pixelScale: cycleOption(PIXEL_SCALE_OPTIONS, s.pixelScale, 1) }, id);
      case 'back':
        return this.onBack();
    }
  }

  /** ← / → on a row. */
  private adjust(id: Exclude<OptionId, 'back'>, delta: number): void {
    const s = this.game.settings.get();
    switch (id) {
      case 'music':
        return this.set({ musicVolume: stepVolume(s.musicVolume, delta) }, id);
      case 'sfx':
        return this.set({ sfxVolume: stepVolume(s.sfxVolume, delta) }, id);
      case 'fullscreen':
        return this.toggleFullscreen(!s.fullscreen);
      case 'scale':
        return this.set({ pixelScale: cycleOption(PIXEL_SCALE_OPTIONS, s.pixelScale, delta) }, id);
    }
  }

  private toggleFullscreen(on: boolean): void {
    if (!fullscreenSupported()) return;
    this.set({ fullscreen: on }, 'fullscreen');
    void setFullscreen(on).then((ok) => {
      if (!ok) this.set({ fullscreen: !on }, 'fullscreen');
    });
  }

  private set(patch: Partial<Settings>, id: OptionId): void {
    this.game.settings.update(patch);
    const row = this.rows.get(id);
    if (row && this.status) this.status.textContent = row.button.getAttribute('aria-label') ?? '';
  }

  private refresh(): void {
    const s = this.game.settings.get();
    for (const [id, row] of this.rows) {
      let text: string;
      if (id === 'music' || id === 'sfx') {
        const v = id === 'music' ? s.musicVolume : s.sfxVolume;
        text = `${v} of ${VOLUME_MAX}`;
        row.value.replaceChildren(volumeBar(v));
      } else {
        text = id === 'fullscreen' ? (s.fullscreen ? 'On' : 'Off') : formatPixelScale(s.pixelScale);
        row.value.replaceChildren(el('span', { className: 'value-text', text }));
      }
      row.button.setAttribute('aria-label', `${row.label}: ${text}`);
    }
  }
}

function volumeBar(value: number): HTMLElement {
  const bar = el('span', { className: 'volume-bar' });
  for (let i = 0; i < VOLUME_MAX; i++) {
    bar.append(el('span', { className: i < value ? 'seg on' : 'seg' }));
  }
  return bar;
}
