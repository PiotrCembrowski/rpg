import { el } from '../ui/dom';

/**
 * The battle interface, in the DOM over the canvas so text stays crisp at
 * the output resolution (Pixelify Sans; banners in Jacquard 24). Sizes are
 * the 1920×1080 design values in `--u` units (one 1080p pixel = a third of
 * a logical pixel), so the layout scales with the integer game scale. World
 * positions come in logical pixels and are multiplied by 3.
 */

export const U = 3; // 1080p pixels per logical pixel

export interface CardInfo {
  readonly key: string;
  readonly name: string;
  readonly portrait: string;
  readonly faith: number;
  readonly hp: number;
  readonly maxHp: number;
  readonly active: boolean;
  readonly down: boolean;
  readonly guarding: boolean;
  readonly line: boolean;
  /** Skill readiness pips: `filled` of `total`; the pip colour and the label. */
  readonly pips: { readonly total: number; readonly filled: number; readonly color: string; readonly label: string; readonly narrow: boolean };
}

export interface MenuRow {
  readonly label: string;
  readonly note: string;
  readonly disabled: boolean;
  readonly help: string;
}

export interface TurnEntry {
  readonly key: string;
  readonly portrait: string;
  readonly enemy: boolean;
}

export interface TargetInfo {
  /** Target box in logical pixels. */
  readonly x: number;
  readonly y: number;
  readonly w: number;
  readonly h: number;
  readonly name: string;
  readonly chips: ReadonlyArray<{ readonly text: string; readonly weak: boolean }>;
  readonly hp: number;
  readonly maxHp: number;
}

const u = (n: number) => `calc(${n} * var(--u))`;

interface CardEls {
  readonly root: HTMLElement;
  readonly fill: HTMLElement;
  readonly lost: HTMLElement;
  readonly nums: HTMLElement;
  readonly pips: HTMLElement;
  readonly pipLabel: HTMLElement;
  readonly status: HTMLElement;
  hp: number;
}

export class BattleHud {
  readonly root: HTMLElement;
  private readonly turnStrip: HTMLElement;
  private readonly turnPanel: HTMLElement;
  private turnKeys: string[] = [];
  private readonly log: HTMLElement;
  private readonly banner: HTMLElement;
  private readonly bannerText: HTMLElement;
  private bannerTimer = 0;
  private readonly menu: HTMLElement;
  private readonly menuName: HTMLElement;
  private readonly menuSub: HTMLElement;
  private readonly menuList: HTMLElement;
  private readonly desc: HTMLElement;
  private rows: HTMLButtonElement[] = [];
  private rowHelp: string[] = [];
  private readonly target: HTMLElement;
  private readonly targetName: HTMLElement;
  private readonly targetChips: HTMLElement;
  private readonly targetFill: HTMLElement;
  private readonly cards = new Map<string, CardEls>();
  private readonly floats: HTMLElement;
  private readonly result: HTMLElement;
  private readonly resultTitle: HTMLElement;
  private readonly resultLine: HTMLElement;
  private scaleKey = '';

  constructor(
    parent: HTMLElement,
    party: readonly CardInfo[],
    private readonly onRow: (i: number) => void,
    private readonly onHover: (i: number) => void,
  ) {
    this.root = el('div', { className: 'bt-hud', attrs: { 'aria-hidden': 'false' } });

    this.turnStrip = el('div', { className: 'bt-turn-strip' });
    this.turnPanel = el('div', { className: 'bt-turns', attrs: { 'aria-hidden': 'true' } }, [el('span', { className: 'bt-turn-label', text: 'TURN' }), el('div', { className: 'bt-turn-window' }, [this.turnStrip])]);

    this.log = el('p', { className: 'bt-log', attrs: { 'aria-hidden': 'true' } });

    this.bannerText = el('span');
    this.banner = el('div', { className: 'bt-banner', attrs: { 'aria-hidden': 'true' } }, [this.bannerText]);

    this.menuName = el('span', { className: 'bt-menu-name' });
    this.menuSub = el('span', { className: 'bt-menu-sub' });
    this.menuList = el('div', { className: 'bt-menu-list', attrs: { role: 'menu' } });
    this.desc = el('p', { className: 'bt-desc' });
    this.menu = el('div', { className: 'bt-menu' }, [el('div', { className: 'bt-menu-panel' }, [el('div', { className: 'bt-menu-head' }, [this.menuName, this.menuSub]), this.menuList]), this.desc]);

    this.targetName = el('span', { className: 'bt-target-name' });
    this.targetChips = el('span', { className: 'bt-target-chips' });
    this.targetFill = el('span', { className: 'bt-target-fill' });
    const label = el('div', { className: 'bt-target-label' }, [this.targetName, this.targetChips, el('span', { className: 'bt-target-bar' }, [this.targetFill])]);
    const corners = ['tl', 'tr', 'bl', 'br'].map((c) => el('span', { className: `bt-corner bt-${c}` }));
    this.target = el('div', { className: 'bt-target', attrs: { 'aria-hidden': 'true' } }, [label, ...corners]);

    const cardRow = el('div', { className: 'bt-cards', attrs: { 'aria-hidden': 'true' } });
    for (const c of party) {
      const fill = el('span', { className: 'bt-hp-fill' });
      const lost = el('span', { className: 'bt-hp-lost' });
      const nums = el('span', { className: 'bt-hp-nums' });
      const pips = el('span', { className: 'bt-pips' });
      const pipLabel = el('span', { className: 'bt-pip-label' });
      const status = el('span', { className: 'bt-status' });
      const img = el('img', { className: 'bt-portrait', attrs: { src: c.portrait, alt: '' } });
      const root = el('div', { className: 'bt-card' }, [
        el('div', { className: 'bt-card-portrait' }, [img]),
        el('div', { className: 'bt-card-body' }, [
          el('div', { className: 'bt-card-head' }, [el('span', { className: 'bt-card-name', text: c.name }), status, el('span', { className: 'bt-card-faith', text: `Faith ${c.faith}` })]),
          el('div', { className: 'bt-hp' }, [el('span', { className: 'bt-hp-bar' }, [lost, fill]), nums]),
          el('div', { className: 'bt-res' }, [pipLabel, pips]),
        ]),
      ]);
      cardRow.append(root);
      this.cards.set(c.key, { root, fill, lost, nums, pips, pipLabel, status, hp: c.hp });
      this.updateCard(c);
    }

    this.floats = el('div', { className: 'bt-floats', attrs: { 'aria-hidden': 'true' } });
    this.resultTitle = el('span', { className: 'bt-result-title' });
    this.resultLine = el('span', { className: 'bt-result-line' });
    this.result = el('div', { className: 'bt-result', attrs: { 'aria-hidden': 'true' } }, [this.resultTitle, this.resultLine, el('span', { className: 'bt-result-hint', text: 'Press Enter' })]);

    this.root.append(this.turnPanel, this.log, this.target, this.floats, this.menu, cardRow, this.banner, this.result);
    parent.append(this.root);
  }

  /** Hide the whole interface (the screenshot check against the reference art). */
  setVisible(on: boolean): void {
    this.root.classList.toggle('is-hidden', !on);
  }

  /** Freeze the interface's animations (a debug pause of the fight). */
  setPaused(on: boolean): void {
    this.root.classList.toggle('is-paused', on);
  }

  /** Cards and the turn bar slide in once the fight is on. */
  setShown(on: boolean): void {
    this.root.classList.toggle('is-shown', on);
  }

  /**
   * Portraits are drawn at a whole-number multiple of their 24×24 pixels:
   * the largest that fits each frame at the current scale.
   */
  setScale(scale: number, dpr: number): void {
    const key = `${scale}|${dpr}`;
    if (key === this.scaleKey) return;
    this.scaleKey = key;
    // Frames (minus borders) in device pixels: 84u, 56u and 78u at 1080p.
    const fit = (frameU: number, borderU: number) => (Math.max(1, Math.floor(((frameU - borderU * 2) / U) * scale / 24)) * 24) / dpr;
    this.root.style.setProperty('--por-cur', `${fit(84, 3)}px`);
    this.root.style.setProperty('--por-next', `${fit(56, 2)}px`);
    this.root.style.setProperty('--por-card', `${fit(78, 2)}px`);
  }

  // ---- Turn order -----------------------------------------------------------

  setTurns(list: readonly TurnEntry[]): void {
    const keys = list.map((t) => t.key);
    const advanced = this.turnKeys.length > 1 && keys[0] === this.turnKeys[1];
    if (keys.join() === this.turnKeys.join()) return;
    this.turnKeys = keys;
    this.turnStrip.replaceChildren(
      ...list.map((t, i) => {
        const frame = el('span', { className: `bt-turn ${i === 0 ? 'is-current' : t.enemy ? 'is-enemy' : 'is-hero'}` }, [el('img', { className: 'bt-portrait', attrs: { src: t.portrait, alt: '' } })]);
        return i === 0 ? [frame, el('span', { className: 'bt-turn-divider' })] : [frame];
      }).flat(),
    );
    if (advanced) {
      // Slide one slot left: start where the old strip was and ease into place.
      this.turnStrip.classList.remove('is-sliding');
      void this.turnStrip.offsetWidth;
      this.turnStrip.classList.add('is-sliding');
    }
  }

  // ---- Log, banner ---------------------------------------------------------

  /** One line; `highlight` (a skill's name) is set in light gold. */
  setLog(text: string, highlight: string | null = null): void {
    const i = highlight ? text.indexOf(highlight) : -1;
    if (i < 0) this.log.replaceChildren(text);
    else this.log.replaceChildren(text.slice(0, i), el('b', { text: highlight! }), text.slice(i + highlight!.length));
  }

  showBanner(text: string, kind: 'skill' | 'enemy', ms: number): void {
    this.bannerText.textContent = text;
    this.banner.className = `bt-banner is-${kind} is-on`;
    window.clearTimeout(this.bannerTimer);
    this.bannerTimer = window.setTimeout(() => this.banner.classList.remove('is-on'), ms);
  }

  // ---- Command menu -----------------------------------------------------------

  /** Menu beside the hero; `right`/`top` in 1080p pixels (right edge, top edge). */
  showMenu(name: string, subtitle: string, rows: readonly MenuRow[], index: number, right: number, top: number): void {
    this.menuName.textContent = name;
    this.menuSub.textContent = subtitle;
    this.rowHelp = rows.map((r) => r.help);
    this.rows = rows.map((r, i) => {
      const b = el('button', { className: 'bt-row', attrs: { type: 'button', role: 'menuitem', tabindex: '-1' } }, [el('span', { className: 'bt-row-mark', text: '▶' }), el('span', { className: 'bt-row-label', text: r.label }), el('span', { className: 'bt-row-note', text: r.note })]);
      b.classList.toggle('is-disabled', r.disabled);
      b.setAttribute('aria-disabled', String(r.disabled));
      b.addEventListener('click', (e) => {
        e.stopPropagation();
        this.onRow(i);
      });
      b.addEventListener('pointerenter', () => this.onHover(i));
      return b;
    });
    this.menuList.replaceChildren(...this.rows);
    const left = Math.max(36, Math.min(1920 - 36 - 400, right - 400));
    this.menu.style.left = u(left);
    this.menu.style.top = u(Math.max(184, top));
    this.menu.classList.add('is-on');
    this.setMenuIndex(index);
  }

  setMenuIndex(i: number): void {
    this.rows.forEach((b, k) => b.classList.toggle('is-selected', k === i));
    this.desc.textContent = this.rowHelp[i] ?? '';
  }

  hideMenu(): void {
    this.menu.classList.remove('is-on');
  }

  // ---- Targeting --------------------------------------------------------------

  showTarget(t: TargetInfo): void {
    const pad = 4;
    this.target.style.left = u(t.x * U - pad);
    this.target.style.top = u(t.y * U - pad);
    this.target.style.width = u(t.w * U + pad * 2);
    this.target.style.height = u(t.h * U + pad * 2);
    this.targetName.textContent = t.name;
    this.targetChips.replaceChildren(...t.chips.map((c) => el('span', { className: `bt-chip ${c.weak ? 'is-weak' : 'is-resist'}`, text: c.text })));
    this.targetFill.style.width = `${(100 * Math.max(0, t.hp)) / t.maxHp}%`;
    this.target.classList.add('is-on');
  }

  hideTarget(): void {
    this.target.classList.remove('is-on');
  }

  // ---- Party cards ----------------------------------------------------------

  updateCard(c: CardInfo): void {
    const e = this.cards.get(c.key)!;
    const pct = (v: number) => `${(100 * Math.max(0, v)) / c.maxHp}%`;
    if (c.hp < e.hp) {
      // The white "lost" segment stays a moment, then drains.
      e.lost.style.transitionDelay = '300ms';
      e.lost.style.width = pct(c.hp);
    } else if (c.hp !== e.hp || !e.lost.style.width) {
      e.lost.style.transitionDelay = '0ms';
      e.lost.style.width = pct(c.hp);
    }
    e.fill.style.width = pct(c.hp);
    e.hp = c.hp;
    e.nums.textContent = `${Math.max(0, c.hp)}/${c.maxHp}`;
    e.root.classList.toggle('is-active', c.active);
    e.root.classList.toggle('is-down', c.down);
    e.root.classList.toggle('is-low', c.hp > 0 && c.hp / c.maxHp <= 0.25);
    e.status.textContent = c.down ? 'Down' : c.line ? 'Line' : c.guarding ? 'Guard' : '';
    e.pipLabel.textContent = c.pips.label;
    e.pips.style.setProperty('--pip', c.pips.color);
    e.pips.classList.toggle('is-narrow', c.pips.narrow);
    if (e.pips.childElementCount !== c.pips.total) e.pips.replaceChildren(...Array.from({ length: c.pips.total }, () => el('span', { className: 'bt-pip' })));
    [...e.pips.children].forEach((p, i) => p.classList.toggle('is-full', i < c.pips.filled));
  }

  // ---- Floating numbers -----------------------------------------------------

  /** A number at a logical point (top-centre of the target box). */
  float(x: number, y: number, text: string, kind: 'hit' | 'weak' | 'resist' | 'heal' | 'crit', tag: string | null): void {
    const n = el('span', { className: `bt-float is-${kind}` }, [tag ? el('span', { className: 'bt-float-tag', text: tag }) : '', el('span', { className: 'bt-float-num', text })]);
    n.style.left = u(x * U);
    n.style.top = u(y * U);
    n.addEventListener('animationend', (e) => {
      if (e.animationName === 'bt-float-rise') n.remove();
    });
    this.floats.append(n);
  }

  showResult(title: string, line: string, kind: 'victory' | 'defeat' | 'fled'): void {
    this.resultTitle.textContent = title;
    this.resultLine.textContent = line;
    this.result.className = `bt-result is-${kind} is-on`;
  }

  destroy(): void {
    window.clearTimeout(this.bannerTimer);
    this.root.remove();
  }
}
