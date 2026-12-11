import { el } from '../ui/dom';
import { TIMES_OF_DAY, type GameState, type TimeOfDay } from './GameState';
import type { LocationGraph } from './LocationGraph';
import { FLAGS, KEY_ITEMS } from './lockConfig';
import { MAP_FLOORS, MAP_TAB_LABELS } from './mapModel';

export const DEBUG_PANEL_KEY = 'F7';

export interface DebugActions {
  teleport(node: string): void;
  reconsecrate(): void;
  /** Play the prologue cutscene again. */
  replayPrologue(): void;
  /** Rebuild the current room (after a change that affects its look). */
  refresh(): void;
}

/**
 * F7: set flags, key items and the time of day, teleport anywhere, and
 * reconsecrate the chapel. Stands in for the puzzles that don't exist yet.
 */
export class DebugPanel {
  readonly root: HTMLElement;
  private readonly unsubscribe: () => void;
  private readonly route: HTMLElement;
  private readonly select: HTMLSelectElement;

  constructor(
    parent: HTMLElement,
    private readonly graph: LocationGraph,
    private readonly state: GameState,
    actions: DebugActions,
    private readonly onClose: () => void,
    /** Places off the house map (Ashford and its buildings), listed first. */
    places: ReadonlyArray<{ readonly id: string; readonly name: string }> = [],
  ) {
    this.root = el('div', { className: 'debug-panel', attrs: { role: 'dialog', 'aria-label': 'Debug' } });
    // Keys typed here are for the form, not the game.
    this.root.addEventListener('keydown', (e) => {
      e.stopPropagation();
      if (e.code === DEBUG_PANEL_KEY || e.code === 'Escape') {
        e.preventDefault();
        this.onClose();
      }
    });
    this.root.addEventListener('pointerdown', (e) => e.stopPropagation());

    this.select = el('select', { attrs: { 'aria-label': 'Teleport to' } });
    if (places.length) {
      const group = el('optgroup', { attrs: { label: 'Ashford' } });
      for (const p of places) group.append(el('option', { text: `${p.id} · ${p.name}`, attrs: { value: p.id } }));
      this.select.append(group);
    }
    for (const floor of MAP_FLOORS) {
      const group = el('optgroup', { attrs: { label: MAP_TAB_LABELS[floor] } });
      for (const n of graph.nodes.filter((x) => x.floor === floor)) {
        group.append(el('option', { text: `${n.id} · ${n.name}`, attrs: { value: n.id } }));
      }
      this.select.append(group);
    }
    this.route = el('p', { className: 'debug-route' });
    this.select.addEventListener('change', () => this.showRoute());
    const go = this.button('Teleport', () => actions.teleport(this.select.value));

    const time = el('select', { attrs: { 'aria-label': 'Time of day' } });
    for (const t of TIMES_OF_DAY) time.append(el('option', { text: t, attrs: { value: t } }));
    time.value = state.timeOfDay;
    time.addEventListener('change', () => state.setTime(time.value as TimeOfDay));

    const flags = el('fieldset', {}, [el('legend', { text: 'Flags' })]);
    for (const flag of Object.values(FLAGS)) flags.append(this.checkbox(flag, () => state.hasFlag(flag), (on) => state.setFlag(flag, on)));
    const items = el('fieldset', {}, [el('legend', { text: 'Key items' })]);
    for (const item of KEY_ITEMS) items.append(this.checkbox(item.name, () => state.hasItem(item.id), (on) => state.setItem(item.id, on)));

    this.root.append(
      el('p', { className: 'debug-title', text: 'Debug (F7)' }),
      el('div', { className: 'debug-row' }, [this.select, go]),
      this.route,
      el('div', { className: 'debug-row' }, [el('span', { text: 'Time' }), time]),
      el('div', { className: 'debug-row' }, [
        this.button('Replay prologue', () => actions.replayPrologue()),
        this.button('Reconsecrate', () => actions.reconsecrate()),
        this.button('Reload room', () => actions.refresh()),
        this.button('Visit all', () => {
          for (const n of graph.nodes) state.visited.add(n.id);
          state.arrive(state.node);
        }),
        this.button('Close', () => this.onClose()),
      ]),
      flags,
      items,
    );
    this.select.value = state.node;
    this.showRoute();
    this.unsubscribe = state.subscribe(() => {
      time.value = state.timeOfDay;
      for (const box of this.root.querySelectorAll<HTMLInputElement>('input[type=checkbox]')) box.dispatchEvent(new Event('sync'));
      this.showRoute();
    });
    parent.append(this.root);
    this.select.focus();
  }

  private showRoute(): void {
    if (!this.graph.has(this.select.value) || !this.graph.has(this.state.node)) {
      this.route.textContent = '';
      return;
    }
    const r = this.graph.findRoute(this.state.node, this.select.value);
    this.route.textContent = r ? `Route: ${r.join(' → ')}` : 'No route';
  }

  private button(text: string, fn: () => void): HTMLButtonElement {
    const b = el('button', { text, attrs: { type: 'button' } });
    b.addEventListener('click', fn);
    return b;
  }

  private checkbox(label: string, get: () => boolean, set: (on: boolean) => void): HTMLElement {
    const box = el('input', { attrs: { type: 'checkbox' } });
    box.checked = get();
    box.addEventListener('change', () => set(box.checked));
    box.addEventListener('sync', () => (box.checked = get()));
    return el('label', { className: 'debug-check' }, [box, el('span', { text: label })]);
  }

  destroy(): void {
    this.unsubscribe();
    this.root.remove();
  }
}
