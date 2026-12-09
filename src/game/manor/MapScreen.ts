import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from '../../engine/constants';
import type { Display } from '../../engine/display';
import type { InputAction, PadCycle } from '../../engine/input';
import type { Overlay } from '../exploration/roomHost';
import { el } from '../ui/dom';
import type { GameState } from './GameState';
import type { LocationGraph } from './LocationGraph';
import { MAP_FLOORS, MAP_TAB_LABELS, mapLinkMarks, mapRooms, visitedRoomAt, type MapRoom } from './mapModel';
import type { Floor } from './manorTypes';

/** Dark veil over rooms not yet visited. */
export const UNVISITED_COLOR = '#0B0A0D';
export const UNVISITED_ALPHA = 0.7;
const GOLD = '#C9A961';
const GOLD_DARK = '#786439';

/** 3×5 letters for the link marks. */
const LETTERS: Readonly<Record<string, readonly string[]>> = {
  A: ['.#.', '#.#', '###', '#.#', '#.#'],
  B: ['##.', '#.#', '##.', '#.#', '##.'],
  C: ['.##', '#..', '#..', '#..', '.##'],
  D: ['##.', '#.#', '#.#', '#.#', '##.'],
  E: ['###', '#..', '##.', '#..', '###'],
  F: ['###', '#..', '##.', '#..', '#..'],
};

/** 5×5 position marker. */
const MARKER = ['..#..', '.###.', '##.##', '.###.', '..#..'];

/**
 * The map: estate and three floor plans on tabs. Visited rooms show as
 * drawn; the rest sit under a 70 % veil. The current room pulses gold.
 */
export class MapScreen implements Overlay {
  private floor: Floor;
  private time = 0;
  private veil: HTMLCanvasElement;
  private rooms: MapRoom[] = [];
  private readonly root: HTMLElement;
  private readonly tabs = new Map<Floor, HTMLButtonElement>();
  private readonly hoverBox: HTMLElement;

  constructor(
    private readonly display: Display,
    private readonly graph: LocationGraph,
    private readonly state: GameState,
    private readonly images: ReadonlyMap<Floor, HTMLImageElement>,
    private readonly onClose: () => void,
  ) {
    this.floor = graph.has(state.node) ? graph.node(state.node).floor : 'estate';
    this.veil = document.createElement('canvas');
    this.veil.width = LOGICAL_WIDTH;
    this.veil.height = LOGICAL_HEIGHT;

    this.root = el('div', { className: 'scene map-screen', attrs: { role: 'dialog', 'aria-label': 'Map of Morlaine House' } });
    const bar = el('div', { className: 'map-tabs', attrs: { role: 'tablist' } });
    for (const f of MAP_FLOORS) {
      const b = el('button', { className: 'map-tab', text: MAP_TAB_LABELS[f], attrs: { type: 'button', role: 'tab' } });
      b.addEventListener('click', () => this.show(f));
      this.tabs.set(f, b);
      bar.append(b);
    }
    const close = el('button', { className: 'map-tab map-close', text: 'Close', attrs: { type: 'button', 'aria-keyshortcuts': 'M Escape' } });
    close.addEventListener('click', () => this.onClose());
    bar.append(close);
    this.hoverBox = el('div', { className: 'game-box examine-box map-hover' }, [el('p')]);
    this.root.append(bar, this.hoverBox, el('p', { className: 'sr-only', attrs: { 'aria-live': 'polite' } }));
    this.root.addEventListener('pointermove', (e) => this.onPointerMove(e));
    this.root.addEventListener('pointerleave', () => this.hover(null));
    this.root.addEventListener('contextmenu', (e) => e.preventDefault());
    display.ui.append(this.root);
    this.show(this.floor);
  }

  get currentFloor(): Floor {
    return this.floor;
  }

  show(floor: Floor): void {
    this.floor = floor;
    this.rooms = mapRooms(this.graph, this.state, floor);
    for (const [f, b] of this.tabs) {
      b.setAttribute('aria-selected', String(f === floor));
      b.classList.toggle('is-selected', f === floor);
    }
    const visited = this.rooms.filter((r) => r.visited).map((r) => r.name);
    const live = this.root.querySelector('[aria-live]');
    if (live) live.textContent = `${MAP_TAB_LABELS[floor]} map. Visited: ${visited.join(', ') || 'none'}.`;
    // Veil: largest rooms first, so a visited room inside an unvisited one (or
    // the other way round) shows correctly.
    const v = this.veil.getContext('2d')!;
    v.clearRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    v.fillStyle = UNVISITED_COLOR;
    for (const r of this.rooms) {
      const { x0, y0, x1, y1 } = r.rect;
      if (r.visited) v.clearRect(x0, y0, x1 - x0 + 1, y1 - y0 + 1);
      else v.fillRect(x0, y0, x1 - x0 + 1, y1 - y0 + 1);
    }
    this.hover(null);
  }

  private step(dir: number): void {
    const i = MAP_FLOORS.indexOf(this.floor);
    this.show(MAP_FLOORS[(i + dir + MAP_FLOORS.length) % MAP_FLOORS.length]!);
  }

  update(dt: number): void {
    this.time += dt;
  }

  render(ctx: CanvasRenderingContext2D): void {
    ctx.save();
    ctx.imageSmoothingEnabled = false;
    ctx.fillStyle = '#050505';
    ctx.fillRect(0, 0, LOGICAL_WIDTH, LOGICAL_HEIGHT);
    const img = this.images.get(this.floor);
    if (img) ctx.drawImage(img, 0, 0);
    ctx.globalAlpha = UNVISITED_ALPHA;
    ctx.drawImage(this.veil, 0, 0);
    ctx.globalAlpha = 1;

    for (const m of mapLinkMarks(this.graph, this.state, this.floor)) {
      ctx.fillStyle = '#0B0A0D';
      ctx.fillRect(m.at.x - 1, m.at.y - 1, 5, 7);
      drawRows(ctx, LETTERS[m.letter]!, m.at.x, m.at.y, GOLD);
    }

    const cur = this.rooms.find((r) => r.current);
    if (cur) {
      // Pulse: bright gold for 0.5 s, dark gold for 0.5 s.
      const color = Math.floor(this.time * 2) % 2 === 0 ? GOLD : GOLD_DARK;
      const { x0, y0, x1, y1 } = cur.rect;
      ctx.fillStyle = color;
      ctx.fillRect(x0 - 1, y0 - 1, x1 - x0 + 3, 1);
      ctx.fillRect(x0 - 1, y1 + 1, x1 - x0 + 3, 1);
      ctx.fillRect(x0 - 1, y0, 1, y1 - y0 + 1);
      ctx.fillRect(x1 + 1, y0, 1, y1 - y0 + 1);
      if (cur.center) {
        drawRows(ctx, MARKER, cur.center.x - 2, cur.center.y - 2, '#0B0A0D', 1);
        drawRows(ctx, MARKER, cur.center.x - 2, cur.center.y - 2, GOLD);
      }
    }
    ctx.restore();
  }

  onAction(action: InputAction): void {
    if (action === 'left') this.step(-1);
    else if (action === 'right') this.step(1);
    else if (action === 'back' || action === 'confirm') this.onClose();
  }

  onKey(e: KeyboardEvent): boolean {
    if (e.code === 'KeyM' || e.code === 'Escape') {
      this.onClose();
      return true;
    }
    if (e.code === 'Tab') {
      this.step(e.shiftKey ? -1 : 1);
      return true;
    }
    const n = ['Digit1', 'Digit2', 'Digit3', 'Digit4'].indexOf(e.code);
    if (n >= 0) {
      this.show(MAP_FLOORS[n]!);
      return true;
    }
    return false;
  }

  onCycle(dir: PadCycle): void {
    this.step(dir);
  }

  private onPointerMove(e: PointerEvent): void {
    if ((e.target as HTMLElement).closest('.map-tabs')) return this.hover(null);
    const l = this.display.clientToLogical(e.clientX, e.clientY);
    this.hover(visitedRoomAt(this.rooms, { x: Math.floor(l.x), y: Math.floor(l.y) }));
  }

  /** Hovering a visited room shows its name in the examine-box style. */
  private hover(room: MapRoom | null): void {
    if (!room) {
      this.hoverBox.classList.remove('is-placed');
      return;
    }
    this.hoverBox.querySelector('p')!.textContent = room.name;
    const x = Math.max(4, Math.min(LOGICAL_WIDTH - 120, Math.round((room.rect.x0 + room.rect.x1) / 2) - 30));
    const y = room.rect.y0 > 40 ? room.rect.y0 - 18 : room.rect.y1 + 4;
    this.hoverBox.style.setProperty('--x', String(x));
    this.hoverBox.style.setProperty('--y', String(y));
    this.hoverBox.classList.add('is-placed');
  }

  destroy(): void {
    this.root.remove();
  }
}

function drawRows(ctx: CanvasRenderingContext2D, rows: readonly string[], x: number, y: number, color: string, grow = 0): void {
  ctx.fillStyle = color;
  rows.forEach((row, j) => {
    for (let i = 0; i < row.length; i++) {
      if (row[i] === '#') ctx.fillRect(x + i - grow, y + j - grow, 1 + grow * 2, 1 + grow * 2);
    }
  });
}
