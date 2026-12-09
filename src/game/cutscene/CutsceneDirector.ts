import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from '../../engine/constants';
import type { InputAction } from '../../engine/input';
import type { ExplorationScene } from '../exploration/ExplorationScene';
import type { Director } from '../exploration/roomHost';
import type { Point } from '../exploration/sceneTypes';
import type { GameContext } from '../GameContext';
import type { Speaker } from '../dialogue/DialogueView';
import { ConfirmDialog } from '../ui/ConfirmDialog';
import { el } from '../ui/dom';
import { CutscenePlayer, QUEST_TOAST_SECONDS, type CutsceneHost } from './CutscenePlayer';
import type { CastMember, Cutscene } from './cutsceneTypes';

/** Title card text: Jacquard 24, at a whole number of font pixels (24 px steps). */
export const TITLE_CARD = { gridPx: 24, maxWidth: 560, color: '#ECE4D3', shadow: '#3E1E1A' } as const;

/** Largest whole-pixel title size (a multiple of the font's 24 px grid) whose text fits `maxWidth`. */
export function titleCardSize(widthAt24: number, maxWidth: number = TITLE_CARD.maxWidth): number {
  const k = Math.max(1, Math.floor(maxWidth / Math.max(1, widthAt24)));
  return TITLE_CARD.gridPx * k;
}

/** Spotlight darkness and its two dithered steps (2×2 ordered dither). */
const SPOTLIGHT_DARK = 'rgba(2, 2, 4, 0.78)';
const SPOT_STEP = 3;
const BAYER2 = [0, 2, 3, 1];

/** Mask canvas for a spotlight: clear inside, two dithered rings, dark outside. */
export function spotlightCoverage(x: number, y: number, centre: Point, radius: number): boolean {
  const d = Math.hypot(x + 0.5 - centre.x, y + 0.5 - centre.y);
  if (d <= radius) return false;
  if (d > radius + SPOT_STEP * 2) return true;
  const level = d <= radius + SPOT_STEP ? 1 : 3; // of 4 pixels dark
  return BAYER2[(y & 1) * 2 + (x & 1)]! < level;
}

function speakerOf(scene: ExplorationScene, c: CastMember): Speaker {
  return scene.speakerFor({
    name: c.name,
    title: c.title,
    portrait: c.hero && c.portrait ? { hero: c.hero, rect: c.portrait } : null,
  });
}

export interface CutsceneHooks extends Pick<CutsceneHost, 'setFlag' | 'addQuest' | 'sfx' | 'music'> {
  /** The script reached `control`: give the player `actor`. */
  control(actor: string): void;
}

/**
 * Plays a cutscene over an exploration scene: feeds the CutscenePlayer with
 * time and input, and draws what it presents (fades, caption, dialogue,
 * spotlight, title card, quest toast). Esc asks "Skip scene?".
 */
export class CutsceneDirector implements Director {
  readonly player: CutscenePlayer;
  private root: HTMLElement | null = null;
  private caption: HTMLElement | null = null;
  private title: HTMLElement | null = null;
  private skipBox: HTMLElement | null = null;
  private skipDialog: ConfirmDialog | null = null;
  private pointerHeld = false;
  private destroyed = false;
  private lineKey = -1;
  private choiceKey = -1;
  private toastTitle: string | null = null;
  private spot: { key: string; canvas: HTMLCanvasElement } | null = null;

  constructor(
    private readonly game: GameContext,
    private readonly scene: ExplorationScene,
    readonly cutscene: Cutscene,
    hooks: CutsceneHooks,
  ) {
    const castHero = (id: string) => cutscene.cast[id]?.hero ?? id;
    this.player = new CutscenePlayer(
      cutscene,
      {
        actor: (id) => scene.actor(castHero(id)),
        route: (from, to) => scene.route(from, to),
        spotlightFor: (id) => scene.spotlightFor(id),
      },
      {
        setFlag: (f, v) => hooks.setFlag(f, v),
        addQuest: (q) => hooks.addQuest(q),
        sfx: (id, o) => hooks.sfx(id, o),
        music: (id, fade) => hooks.music(id, fade),
        control: (actor) => hooks.control(castHero(actor)),
      },
    );
  }

  mount(root: HTMLElement): void {
    this.root = root;
    this.caption = el('div', { className: 'game-box location-card cutscene-caption', attrs: { role: 'status' } }, [
      el('p', { className: 'location-name' }),
    ]);
    this.caption.hidden = true;
    this.title = el('p', { className: 'title-card', attrs: { role: 'heading', 'aria-level': '1' } });
    this.title.hidden = true;
    root.append(this.caption, this.title);
  }

  // ---- Input ------------------------------------------------------------

  onAction(action: InputAction): void {
    if (this.skipDialog) return this.skipDialog.handle(action);
    switch (action) {
      case 'back':
        this.askSkip();
        return;
      case 'confirm':
        this.player.advance();
        return;
      case 'up':
        this.player.moveSelection(-1);
        return;
      case 'down':
        this.player.moveSelection(1);
        return;
      default:
        return;
    }
  }

  onPointer(down: boolean): void {
    this.pointerHeld = down;
    if (down && !this.skipDialog) this.player.advance();
  }

  private askSkip(): void {
    if (!this.root || this.skipDialog || this.player.done) return;
    this.skipBox = el('div', { className: 'skip-prompt' });
    this.root.append(this.skipBox);
    this.skipDialog = new ConfirmDialog(this.skipBox, 'Skip scene?', { yes: 'Yes', no: 'No' }, (yes) => {
      this.skipDialog?.destroy();
      this.skipDialog = null;
      this.skipBox?.remove();
      this.skipBox = null;
      if (yes) this.player.skip();
      this.sync();
    });
  }

  /** Skip straight to the end (debug / tests). */
  skip(): void {
    this.player.skip();
    this.sync();
  }

  // ---- Frame ------------------------------------------------------------

  update(dt: number): void {
    if (this.destroyed) return;
    this.player.setHeld(this.pointerHeld || this.game.input.isActionHeld('confirm'));
    if (!this.skipDialog) this.player.update(dt);
    if (!this.destroyed) this.sync();
  }

  /** Mirror the player's presentation into the DOM. */
  private sync(): void {
    if (this.destroyed || !this.root) return;
    const p = this.player.presentation;
    const view = this.scene.dialogueView;

    if (this.caption) {
      this.caption.hidden = !p.caption;
      if (p.caption) {
        this.caption.firstElementChild!.textContent = p.caption.text;
        this.caption.style.opacity = String(p.caption.alpha);
      }
    }
    if (this.title) {
      this.title.hidden = !p.titleCard;
      if (p.titleCard) {
        if (this.title.textContent !== p.titleCard.text) {
          this.title.textContent = p.titleCard.text;
          this.title.style.setProperty('--size', String(this.titleSize(p.titleCard.text)));
        }
        this.title.style.opacity = String(p.titleCard.alpha);
      }
    }

    const key = this.player.started.length;
    if (p.line && view) {
      const c = this.cutscene.cast[p.line.who]!;
      if (this.lineKey !== key) {
        this.lineKey = key;
        view.showLine(speakerOf(this.scene, c), p.line.text);
      }
      view.setShown(p.line.shown, p.line.complete);
    } else if (p.choice && view) {
      if (this.choiceKey !== key) {
        this.choiceKey = key;
        view.showChoice(speakerOf(this.scene, this.cutscene.cast[p.choice.who]!), p.choice.options, p.choice.selected, {
          hover: (i) => this.player.select(i),
          pick: (i) => {
            this.player.pick(i);
          },
        });
      }
      view.setSelected(p.choice.selected);
    } else if (view?.visible && (this.lineKey >= 0 || this.choiceKey >= 0)) {
      view.hide();
      this.lineKey = this.choiceKey = -1;
    }

    if (p.toast && p.toast.title !== this.toastTitle) {
      this.toastTitle = p.toast.title;
      this.showToast(p.toast.title);
    }
  }

  private titleSize(text: string): number {
    const ctx = document.createElement('canvas').getContext('2d')!;
    ctx.font = `${TITLE_CARD.gridPx}px "Jacquard 24"`;
    return titleCardSize(ctx.measureText(text).width);
  }

  /** "New quest" toast: lives on the scene's root, so it outlasts the cutscene. */
  private showToast(title: string): void {
    if (!this.root) return;
    const toast = el('div', { className: 'game-box quest-toast', attrs: { role: 'status' } }, [
      el('p', { className: 'quest-toast-label', text: 'New quest' }),
      el('p', { className: 'quest-toast-title', text: title }),
    ]);
    toast.style.setProperty('--seconds', `${QUEST_TOAST_SECONDS}s`);
    toast.addEventListener('animationend', () => toast.remove());
    this.root.append(toast);
  }

  render(ctx: CanvasRenderingContext2D): void {
    const p = this.player.presentation;
    if (p.spotlight && p.spotlight.alpha > 0) {
      ctx.save();
      ctx.globalAlpha = p.spotlight.alpha;
      ctx.drawImage(this.spotlightCanvas(p.spotlight.centre, p.spotlight.radius), 0, 0);
      ctx.restore();
    }
    if (p.fade > 0) {
      ctx.fillStyle = `rgba(0, 0, 0, ${p.fade})`;
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    }
    if (p.titleCard) {
      ctx.fillStyle = `rgba(0, 0, 0, ${p.titleCard.alpha})`;
      ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    }
  }

  private spotlightCanvas(centre: Point, radius: number): HTMLCanvasElement {
    const key = `${centre.x},${centre.y},${radius}`;
    if (this.spot?.key === key) return this.spot.canvas;
    const canvas = document.createElement('canvas');
    canvas.width = LOGICAL_WIDTH;
    canvas.height = LOGICAL_HEIGHT;
    const ctx = canvas.getContext('2d')!;
    ctx.fillStyle = SPOTLIGHT_DARK;
    for (let y = 0; y < LOGICAL_HEIGHT; y++) {
      // Runs of dark pixels per row, so this is one pass of fillRects.
      let start = -1;
      for (let x = 0; x <= LOGICAL_WIDTH; x++) {
        const dark = x < LOGICAL_WIDTH && spotlightCoverage(x, y, centre, radius);
        if (dark && start < 0) start = x;
        if (!dark && start >= 0) {
          ctx.fillRect(start, y, x - start, 1);
          start = -1;
        }
      }
    }
    this.spot = { key, canvas };
    return canvas;
  }

  destroy(): void {
    this.destroyed = true;
    this.skipDialog?.destroy();
    this.skipBox?.remove();
    this.caption?.remove();
    this.title?.remove();
    this.scene.dialogueView?.hide();
    this.skipDialog = null;
  }
}
