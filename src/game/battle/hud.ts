import { drawText, textWidth, type TextStyle } from './fx/pixelFont';

/**
 * The battle HUD, drawn on the 640×360 grid over the 2× stage: party cards
 * along the bottom, the command menu over the hero whose turn it is, the
 * turn order, target brackets and banners. Plain drawing functions over
 * small view models; BattleScreen owns the state.
 */

export const INK = '#06050a';
export const TEXT = '#ece4d0';
export const DIM = '#8a8296';
export const GOLD = '#e8c870';
export const GOLD_TOP = '#fff2b8';

export const SHADOW: TextStyle = { color: TEXT, shadow: INK };

/** Tiny icons: `#` ink, `+` highlight, `-` shade; anything else is clear. */
const ICONS = {
  sword: ['......+', '.....+#', '....+#.', '.#.+#..', '..##...', '.-#-...', '#..#...'],
  star: ['...+...', '...#...', '.+###+.', '#######', '.-###-.', '.#.-.#.', '#.....#'],
  shield: ['+#####+', '#+###-#', '#+###-#', '#+###-#', '.#+#-#.', '..#-#..', '...#...'],
  boot: ['..+##..', '..+#-..', '..+#-..', '..+#-..', '.+##-..', '+####--', '#######'],
  heart: ['.##.##.', '#+####-', '#+####-', '.#####.', '..###..', '...#...', '.......'],
  line: ['+.....+', '#.+#+.#', '#.###.#', '#.###.#', '.#.#.#.', '..#-#..', '...#...'],
  cursor: ['#....', '##...', '#+#..', '#++#.', '#+#..', '##...', '#....'],
  down: ['#####', '.###.', '..#..'],
} as const;
export type IconName = keyof typeof ICONS;

export function drawIcon(ctx: CanvasRenderingContext2D, name: IconName, x: number, y: number, color: string, light = '#ffffff', shade = INK, scale = 1): void {
  const rows = ICONS[name];
  rows.forEach((r, j) => {
    for (let i = 0; i < r.length; i++) {
      const c = r[i];
      if (c === '#') ctx.fillStyle = color;
      else if (c === '+') ctx.fillStyle = light;
      else if (c === '-') ctx.fillStyle = shade;
      else continue;
      ctx.fillRect(x + i * scale, y + j * scale, scale, scale);
    }
  });
}

/** A dark glass panel with a bevelled one-pixel frame. */
export function drawPanel(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, accent: string | null = null, alpha = 0.9): void {
  x = Math.round(x);
  y = Math.round(y);
  ctx.globalAlpha = alpha;
  ctx.fillStyle = '#0b0a11';
  ctx.fillRect(x + 1, y + 1, w - 2, h - 2);
  ctx.globalAlpha = 1;
  // Faint inner gradient: a lighter band along the top.
  ctx.fillStyle = 'rgba(120, 110, 160, 0.08)';
  ctx.fillRect(x + 2, y + 2, w - 4, Math.min(8, h - 4));
  ctx.fillStyle = accent ?? '#34303f';
  ctx.fillRect(x + 1, y, w - 2, 1);
  ctx.fillRect(x + 1, y + h - 1, w - 2, 1);
  ctx.fillRect(x, y + 1, 1, h - 2);
  ctx.fillRect(x + w - 1, y + 1, 1, h - 2);
  ctx.fillStyle = accent ? 'rgba(255, 240, 200, 0.35)' : '#4a4458';
  ctx.fillRect(x + 2, y + 1, w - 4, 1);
  ctx.fillStyle = INK;
  ctx.fillRect(x + 2, y + h - 2, w - 4, 1);
}

export function hpColors(frac: number): [string, string] {
  if (frac <= 0.25) return ['#e0503c', '#ff8c6a'];
  if (frac <= 0.5) return ['#d8b440', '#f8e27a'];
  return ['#58b860', '#98e890'];
}

/** A bar with a white trail where HP was just lost (`trail` ≥ `value`). */
export function drawBar(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, value: number, trail: number, max: number, colors?: [string, string]): void {
  ctx.fillStyle = INK;
  ctx.fillRect(x - 1, y - 1, w + 2, h + 2);
  ctx.fillStyle = '#211c2a';
  ctx.fillRect(x, y, w, h);
  const fw = max > 0 ? Math.round((w * Math.max(0, value)) / max) : 0;
  const tw = max > 0 ? Math.round((w * Math.max(0, trail)) / max) : 0;
  if (tw > fw) {
    ctx.fillStyle = '#f4ead6';
    ctx.fillRect(x + fw, y, tw - fw, h);
  }
  const [base, top] = colors ?? hpColors(value / Math.max(1, max));
  ctx.fillStyle = base;
  ctx.fillRect(x, y, fw, h);
  ctx.fillStyle = top;
  ctx.fillRect(x, y, fw, 1);
  if (h > 3) {
    ctx.fillStyle = 'rgba(0, 0, 0, 0.25)';
    ctx.fillRect(x, y + h - 1, fw, 1);
  }
}

export interface Portrait {
  readonly image: CanvasImageSource;
  readonly sx: number;
  readonly sy: number;
  readonly w: number;
  readonly h: number;
}

export interface CardView {
  readonly name: string;
  readonly accent: string;
  readonly portrait: Portrait;
  readonly hp: number;
  readonly trail: number;
  readonly maxHp: number;
  readonly active: boolean;
  readonly down: boolean;
  readonly guarding: boolean;
  readonly line: boolean;
  readonly skill: string;
  readonly cooldown: number;
  /** 0..1: raised when it is this hero's turn. */
  readonly lift: number;
  /** 0..1: flashes when hurt or healed. */
  readonly flash: number;
  readonly flashColor: string;
}

export const CARD_W = 150;
export const CARD_H = 46;
export const CARD_Y = 308;

export function cardX(i: number): number {
  return 8 + i * (CARD_W + 6);
}

export function drawCard(ctx: CanvasRenderingContext2D, i: number, c: CardView, t: number): void {
  const x = cardX(i);
  const y = CARD_Y - Math.round(c.lift * 5);
  drawPanel(ctx, x, y, CARD_W, CARD_H, c.active ? c.accent : null);
  if (c.active) {
    ctx.fillStyle = c.accent;
    ctx.fillRect(x + 1, y + 1, 2, CARD_H - 2);
  }
  // Portrait in a frame.
  ctx.fillStyle = INK;
  ctx.fillRect(x + 6, y + 8, 28, 32);
  ctx.fillStyle = c.down ? '#2a2630' : '#1c1a28';
  ctx.fillRect(x + 7, y + 9, 26, 30);
  ctx.fillStyle = c.accent;
  ctx.globalAlpha = 0.25;
  ctx.fillRect(x + 7, y + 25, 26, 14);
  ctx.globalAlpha = 1;
  const p = c.portrait;
  ctx.drawImage(p.image, p.sx, p.sy, p.w, p.h, x + 8, y + 10, p.w, p.h);
  ctx.fillStyle = c.active ? c.accent : '#3a3448';
  ctx.fillRect(x + 6, y + 8, 28, 1);
  ctx.fillRect(x + 6, y + 39, 28, 1);
  ctx.fillRect(x + 6, y + 8, 1, 32);
  ctx.fillRect(x + 33, y + 8, 1, 32);

  drawText(ctx, c.name.toUpperCase(), x + 40, y + 6, { color: c.down ? DIM : c.active ? GOLD : TEXT, shadow: INK, top: c.active ? GOLD_TOP : undefined });
  // Status icons at the top right.
  let ix = x + CARD_W - 12;
  if (c.guarding && !c.down) {
    drawIcon(ctx, 'shield', ix, y + 5, '#9ab0d8', '#e8f0ff', '#4a5a80');
    ix -= 10;
  }
  if (c.line && !c.down) drawIcon(ctx, 'line', ix, y + 5, '#c8a060', '#fff0c0', '#6a5030');

  drawText(ctx, 'HP', x + 40, y + 19, { color: DIM, shadow: INK });
  drawBar(ctx, x + 52, y + 21, CARD_W - 60, 4, c.hp, c.trail, c.maxHp);
  const nums = `${Math.max(0, Math.round(c.hp))}/${c.maxHp}`;
  drawText(ctx, nums, x + CARD_W - 8, y + 29, { color: c.hp / c.maxHp <= 0.25 ? '#ff9a7a' : TEXT, shadow: INK }, 'right');

  // Skill readiness: a lit gem, or the turns left.
  const ready = c.cooldown === 0 && !c.down;
  const gx = x + 40;
  const gy = y + 32;
  const pulse = ready && Math.sin(t * 4) > 0;
  ctx.fillStyle = INK;
  ctx.fillRect(gx, gy + 1, 5, 3);
  ctx.fillRect(gx + 1, gy, 3, 5);
  ctx.fillStyle = ready ? (pulse ? '#fff2b8' : c.accent) : '#3a3448';
  ctx.fillRect(gx + 1, gy + 1, 3, 3);
  ctx.fillRect(gx + 2, gy, 1, 5);
  drawText(ctx, ready || c.down ? c.skill : `${c.skill} ${c.cooldown}`, gx + 8, gy - 1, { color: ready ? '#cfc6b4' : '#5e586a', shadow: INK });

  if (c.flash > 0) {
    ctx.globalAlpha = c.flash * 0.5;
    ctx.fillStyle = c.flashColor;
    ctx.fillRect(x + 1, y + 1, CARD_W - 2, CARD_H - 2);
    ctx.globalAlpha = 1;
  }
  if (c.down) {
    ctx.globalAlpha = 0.45;
    ctx.fillStyle = INK;
    ctx.fillRect(x + 1, y + 1, CARD_W - 2, CARD_H - 2);
    ctx.globalAlpha = 1;
    drawText(ctx, 'DOWN', x + CARD_W - 8, y + 6, { color: '#e05a48', shadow: INK }, 'right');
  }
}

export interface MenuItem {
  readonly label: string;
  readonly icon: IconName;
  readonly disabled: boolean;
  readonly note: string;
}

export const MENU_W = 112;
const MENU_ROW = 15;

export interface Rect {
  readonly x: number;
  readonly y: number;
  readonly w: number;
  readonly h: number;
}

/** Menu above a hero's head (anchor = the point above the head, 640 grid). Returns the item rectangles. */
export function drawMenu(ctx: CanvasRenderingContext2D, ax: number, ay: number, title: string, accent: string, items: readonly MenuItem[], index: number, t: number, appear: number): Rect[] {
  const h = 16 + items.length * MENU_ROW + 4;
  const x = Math.round(Math.max(6, Math.min(640 - MENU_W - 6, ax - MENU_W / 2)));
  const y = Math.round(ay - h - 8 + (1 - appear) * 6);
  ctx.globalAlpha = Math.min(1, appear * 1.5);
  drawPanel(ctx, x, y, MENU_W, h, accent);
  // Tail pointing at the hero.
  const tx = Math.round(Math.max(x + 8, Math.min(x + MENU_W - 8, ax)));
  ctx.fillStyle = accent;
  ctx.fillRect(tx - 4, y + h - 1, 9, 1);
  ctx.fillStyle = '#0b0a11';
  ctx.fillRect(tx - 3, y + h - 1, 7, 1);
  ctx.fillRect(tx - 2, y + h, 5, 1);
  ctx.fillRect(tx - 1, y + h + 1, 3, 1);
  ctx.fillStyle = accent;
  ctx.fillRect(tx - 4, y + h - 1, 1, 1);
  ctx.fillRect(tx + 4, y + h - 1, 1, 1);
  ctx.fillRect(tx - 3, y + h, 1, 1);
  ctx.fillRect(tx + 3, y + h, 1, 1);
  ctx.fillRect(tx - 2, y + h + 1, 1, 1);
  ctx.fillRect(tx + 2, y + h + 1, 1, 1);
  ctx.fillRect(tx - 1, y + h + 2, 3, 1);

  drawText(ctx, title.toUpperCase(), x + 8, y + 5, { color: accent, shadow: INK });
  ctx.fillStyle = '#2a2634';
  ctx.fillRect(x + 6, y + 15, MENU_W - 12, 1);
  const rects: Rect[] = [];
  items.forEach((it, i) => {
    const ry = y + 18 + i * MENU_ROW;
    rects.push({ x, y: ry - 1, w: MENU_W, h: MENU_ROW });
    const sel = i === index;
    if (sel) {
      ctx.fillStyle = 'rgba(232, 200, 112, 0.16)';
      ctx.fillRect(x + 3, ry - 1, MENU_W - 6, MENU_ROW - 2);
      ctx.fillStyle = 'rgba(232, 200, 112, 0.5)';
      ctx.fillRect(x + 3, ry + MENU_ROW - 3, MENU_W - 6, 1);
      const bob = Math.round(Math.sin(t * 10) * 1.2);
      drawIcon(ctx, 'cursor', x - 3 + bob, ry + 2, GOLD, GOLD_TOP, '#8a6a30');
    }
    const col = it.disabled ? '#5a5466' : sel ? '#fff6dc' : TEXT;
    drawIcon(ctx, it.icon, x + 8, ry + 2, it.disabled ? '#4a4456' : sel ? GOLD : '#b8ac94', it.disabled ? '#5a5466' : '#fff8e0', INK);
    drawText(ctx, it.label, x + 20, ry + 2, { color: col, shadow: INK });
    if (it.note) drawText(ctx, it.note, x + MENU_W - 7, ry + 2, { color: it.disabled ? '#8a5a50' : DIM, shadow: INK }, 'right');
  });
  ctx.globalAlpha = 1;
  return rects;
}

/** Pulsing corner brackets around a box. */
export function drawBrackets(ctx: CanvasRenderingContext2D, r: Rect, t: number, color = GOLD): void {
  const g = Math.round(Math.sin(t * 8) * 1.5 + 1.5);
  const x0 = Math.round(r.x - g);
  const y0 = Math.round(r.y - g);
  const x1 = Math.round(r.x + r.w + g);
  const y1 = Math.round(r.y + r.h + g);
  const L = 7;
  const corner = (x: number, y: number, sx: number, sy: number) => {
    ctx.fillStyle = INK;
    ctx.fillRect(x - (sx < 0 ? L : 0) - 1, y - 1, L + 2, 4);
    ctx.fillRect(x - 1, y - (sy < 0 ? L : 0) - 1, 4, L + 2);
    ctx.fillStyle = color;
    ctx.fillRect(x - (sx < 0 ? L - 1 : 0), y, L, 2);
    ctx.fillRect(x, y - (sy < 0 ? L - 1 : 0), 2, L);
  };
  corner(x0, y0, 1, 1);
  corner(x1 - 2, y0, -1, 1);
  corner(x0, y1 - 2, 1, -1);
  corner(x1 - 2, y1 - 2, -1, -1);
}

export interface TurnIcon {
  readonly portrait: Portrait;
  readonly enemy: boolean;
}

/** Who acts next, left to right from the top-left corner; the first is acting now. */
export function drawTurnOrder(ctx: CanvasRenderingContext2D, icons: readonly TurnIcon[], t: number): void {
  if (!icons.length) return;
  let x = 10;
  const y = 10;
  drawText(ctx, 'TURN', x, y + 6, { color: DIM, shadow: INK });
  x += 26;
  icons.forEach((ic, i) => {
    const big = i === 0;
    const s = big ? 20 : 16;
    const yy = y + (big ? 0 : 2);
    ctx.fillStyle = INK;
    ctx.fillRect(x - 1, yy - 1, s + 2, s + 2);
    ctx.fillStyle = big ? (Math.sin(t * 5) > 0 ? GOLD_TOP : GOLD) : ic.enemy ? '#a8443c' : '#4a6aa8';
    ctx.fillRect(x, yy, s, s);
    ctx.fillStyle = ic.enemy ? '#2a1214' : '#121a2c';
    ctx.fillRect(x + 1, yy + 1, s - 2, s - 2);
    const p = ic.portrait;
    const cw = Math.min(p.w, s - 2);
    const ch = Math.min(p.h, s - 2);
    ctx.drawImage(p.image, p.sx + Math.floor((p.w - cw) / 2), p.sy, cw, ch, x + 1, yy + 1, cw, ch);
    x += s + 3;
    if (i === 0) {
      ctx.fillStyle = DIM;
      ctx.fillRect(x - 1, y + 9, 1, 3);
      x += 3;
    }
  });
}

export type BannerKind = 'skill' | 'line' | 'enemy' | 'title';

/** A ribbon across the top: a skill's name (large), a line of narration, or the outcome (largest). */
export function drawBanner(ctx: CanvasRenderingContext2D, text: string, kind: BannerKind, appear: number): void {
  const scale = kind === 'line' ? 1 : kind === 'title' ? 3 : 2;
  const tw = textWidth(text) * scale;
  const w = Math.max(160, tw + 48);
  const h = kind === 'line' ? 20 : kind === 'title' ? 36 : 26;
  const cx = 320;
  const y = 26;
  const a = Math.min(1, appear);
  const ww = Math.round(w * (0.6 + 0.4 * a));
  const x = Math.round(cx - ww / 2);
  ctx.globalAlpha = a * 0.92;
  ctx.fillStyle = INK;
  ctx.fillRect(x, y, ww, h);
  // Tapered ends.
  for (let i = 0; i < 12; i++) {
    ctx.globalAlpha = a * 0.92 * (1 - i / 12);
    ctx.fillRect(x - i - 1, y + Math.floor(i / 3), 1, h - Math.floor(i / 3) * 2);
    ctx.fillRect(x + ww + i, y + Math.floor(i / 3), 1, h - Math.floor(i / 3) * 2);
  }
  ctx.globalAlpha = a;
  const edge = kind === 'enemy' ? '#b04a3c' : kind === 'skill' ? GOLD : '#5a5470';
  ctx.fillStyle = edge;
  ctx.fillRect(x, y, ww, 1);
  ctx.fillRect(x, y + h - 1, ww, 1);
  if (a > 0.6) {
    const style: TextStyle =
      kind === 'line'
        ? { color: TEXT, shadow: INK }
        : kind === 'enemy'
          ? { color: '#ff9a84', top: '#ffd8c8', shadow: '#3a0c08', scale }
          : { color: GOLD, top: GOLD_TOP, shadow: '#3a2408', scale };
    drawText(ctx, text, cx, y + Math.round((h - 8 * scale) / 2), style, 'center');
  }
  ctx.globalAlpha = 1;
}
