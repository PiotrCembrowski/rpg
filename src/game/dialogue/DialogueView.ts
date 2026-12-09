import type { HeroSprite } from '../heroes/heroSprites';
import { el } from '../ui/dom';
import { DIALOGUE, textWidth, visibleLines, wrapText, type Measure } from './dialogue';

/** Who is talking: name, optional title, optional portrait crop of a hero sprite. */
export interface Speaker {
  readonly name: string;
  readonly title: string | null;
  readonly portrait: { readonly sprite: HeroSprite; readonly rect: readonly [number, number, number, number] } | null;
}

export const DIALOGUE_COLORS = {
  fill: 'rgba(10, 9, 8, 0.9)',
  border: '#4A4128',
  outer: '#0A0908',
  frame: '#8E6F34',
  gold: '#C9A961',
} as const;

/** 5×3 "more" arrow and the 3×5 one-pixel choice cursor. */
const MORE_ARROW = ['#####', '.###.', '..#..'];
const CHOICE_CURSOR = ['#..', '.#.', '..#', '.#.', '#..'];

/** Canvas text measurement in logical pixels, for Pixelify Sans at the dialogue size. */
export function canvasMeasure(sizePx: number, weight = 400): Measure {
  const ctx = document.createElement('canvas').getContext('2d')!;
  // Measure large and scale down: widths are linear in the font size.
  ctx.font = `${weight} ${sizePx * 10}px "Pixelify Sans"`;
  return (text) => ctx.measureText(text).width / 10;
}

function drawRows(ctx: CanvasRenderingContext2D, rows: readonly string[], x: number, y: number, color: string): void {
  ctx.fillStyle = color;
  rows.forEach((row, j) => {
    for (let i = 0; i < row.length; i++) if (row[i] === '#') ctx.fillRect(x + i, y + j, 1, 1);
  });
}

/**
 * The dialogue box at the bottom of the screen: frame, portrait and arrows
 * in the pixel buffer; name, text and choices as DOM text over it.
 */
export class DialogueView {
  private readonly root: HTMLElement;
  private readonly nameEl: HTMLElement;
  private readonly lineEls: HTMLElement[] = [];
  private readonly live: HTMLElement;
  private speaker: Speaker | null = null;
  private lines: string[] = [];
  private complete = false;
  private choice: { buttons: HTMLButtonElement[]; selected: number } | null = null;
  private time = 0;

  constructor(
    parent: HTMLElement,
    private readonly sheet: CanvasImageSource,
    private readonly measure: Measure = canvasMeasure(DIALOGUE.textSize),
  ) {
    this.root = el('div', { className: 'dialogue', attrs: { 'aria-hidden': 'false' } });
    this.nameEl = el('p', { className: 'dialogue-name' });
    this.live = el('p', { className: 'sr-only', attrs: { 'aria-live': 'polite' } });
    this.root.append(this.nameEl, this.live);
    this.root.hidden = true;
    parent.append(this.root);
  }

  get visible(): boolean {
    return !this.root.hidden;
  }

  /** Lines a text wraps to in this box (the same wrapping the tests check). */
  wrap(text: string, hasPortrait: boolean): string[] {
    return wrapText(text, textWidth(hasPortrait) - 2, this.measure);
  }

  private setSpeaker(speaker: Speaker): void {
    this.speaker = speaker;
    this.root.hidden = false;
    this.root.classList.toggle('has-portrait', speaker.portrait !== null);
    this.nameEl.replaceChildren(speaker.name);
    if (speaker.title) this.nameEl.append(el('span', { className: 'dialogue-title', text: speaker.title }));
  }

  private setRows(count: number): void {
    while (this.lineEls.length > count) this.lineEls.pop()!.remove();
    while (this.lineEls.length < count) {
      const p = el('p', { className: 'dialogue-line', attrs: { 'aria-hidden': 'true' } });
      p.style.setProperty('--row', String(this.lineEls.length));
      this.lineEls.push(p);
      this.root.append(p);
    }
  }

  /** Start a line (text revealed later through `setShown`). */
  showLine(speaker: Speaker, text: string): void {
    this.clearChoice();
    this.setSpeaker(speaker);
    this.lines = this.wrap(text, speaker.portrait !== null);
    this.setRows(this.lines.length);
    this.complete = false;
    this.live.textContent = `${speaker.name}: ${this.lines.join(' ')}`;
    this.setShown(0, false);
  }

  /** Reveal the first `shown` characters (of the lines joined by single spaces). */
  setShown(shown: number, complete: boolean): void {
    visibleLines(this.lines, shown).forEach((t, i) => {
      const e = this.lineEls[i];
      if (e && e.textContent !== t) e.textContent = t;
    });
    this.complete = complete;
  }

  showChoice(speaker: Speaker, options: readonly string[], selected: number, on: { hover(i: number): void; pick(i: number): void }): void {
    this.setSpeaker(speaker);
    this.setRows(0);
    this.lines = [];
    this.clearChoice();
    const buttons = options.map((text, i) => {
      const b = el('button', { className: 'dialogue-option', text, attrs: { type: 'button' } });
      b.style.setProperty('--row', String(i));
      b.addEventListener('pointerdown', (e) => e.stopPropagation());
      b.addEventListener('pointerenter', () => on.hover(i));
      b.addEventListener('click', () => on.pick(i));
      this.root.append(b);
      return b;
    });
    this.choice = { buttons, selected: -1 };
    this.live.textContent = `${speaker.name}: choose. ${options.join(' / ')}`;
    this.setSelected(selected);
  }

  setSelected(i: number): void {
    const c = this.choice;
    if (!c || c.selected === i) return;
    c.selected = i;
    c.buttons.forEach((b, j) => {
      b.classList.toggle('is-selected', j === i);
      b.setAttribute('aria-pressed', String(j === i));
    });
  }

  private clearChoice(): void {
    for (const b of this.choice?.buttons ?? []) b.remove();
    this.choice = null;
  }

  hide(): void {
    this.clearChoice();
    this.setRows(0);
    this.root.hidden = true;
    this.speaker = null;
  }

  update(dt: number): void {
    this.time += dt;
  }

  /** Box, portrait and arrows into the pixel buffer (screen space). */
  render(ctx: CanvasRenderingContext2D): void {
    const s = this.speaker;
    if (!s || this.root.hidden) return;
    const b = DIALOGUE.box;
    ctx.fillStyle = DIALOGUE_COLORS.outer;
    ctx.fillRect(b.x, b.y, b.w, b.h);
    ctx.fillStyle = DIALOGUE_COLORS.border;
    ctx.fillRect(b.x + 1, b.y + 1, b.w - 2, b.h - 2);
    // The fill is translucent: clear the inside first so it is the same on any background.
    ctx.clearRect(b.x + 2, b.y + 2, b.w - 4, b.h - 4);
    ctx.fillStyle = DIALOGUE_COLORS.fill;
    ctx.fillRect(b.x + 2, b.y + 2, b.w - 4, b.h - 4);

    if (s.portrait) {
      const [px, py, pw, ph] = s.portrait.rect;
      const p = DIALOGUE.portrait;
      const w = pw * p.scale + p.frame * 2;
      const h = ph * p.scale + p.frame * 2;
      const x = p.x;
      const y = b.y + Math.floor((b.h - h) / 2);
      ctx.fillStyle = DIALOGUE_COLORS.frame;
      ctx.fillRect(x, y, w, h);
      ctx.fillStyle = DIALOGUE_COLORS.outer;
      ctx.fillRect(x + p.frame, y + p.frame, w - p.frame * 2, h - p.frame * 2);
      const frame = s.portrait.sprite.animations.idle.frames[0]!;
      ctx.imageSmoothingEnabled = false;
      ctx.drawImage(this.sheet, frame.x + px, frame.y + py, pw, ph, x + p.frame, y + p.frame, pw * p.scale, ph * p.scale);
    }

    const textX = s.portrait ? DIALOGUE.textX.portrait : DIALOGUE.textX.none;
    if (this.choice) {
      const y = DIALOGUE.textY + this.choice.selected * DIALOGUE.lineHeight + Math.floor((DIALOGUE.lineHeight - 5) / 2) - 1;
      if (this.choice.selected >= 0) drawRows(ctx, CHOICE_CURSOR, textX, y, DIALOGUE_COLORS.gold);
    } else if (this.complete && Math.floor(this.time / 0.4) % 2 === 0) {
      drawRows(ctx, MORE_ARROW, DIALOGUE.more.x - 2, DIALOGUE.more.y, DIALOGUE_COLORS.gold);
    }
  }

  destroy(): void {
    this.root.remove();
  }
}
