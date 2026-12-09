export interface MenuItem<Id extends string = string> {
  readonly id: Id;
  readonly label: string;
  readonly disabled?: boolean;
}

/**
 * Selection state for a vertical menu. Keyboard/gamepad navigation wraps at
 * the ends and skips disabled items; pointer hover can only land on enabled
 * items. Pure logic, no DOM.
 */
export class MenuModel<Id extends string = string> {
  private list: MenuItem<Id>[];
  private index: number;

  constructor(items: readonly MenuItem<Id>[], initialId?: Id) {
    this.list = [...items];
    const wanted = initialId === undefined ? 0 : this.list.findIndex((i) => i.id === initialId);
    this.index = -1;
    this.index = this.nearestEnabled(Math.max(0, wanted));
  }

  get items(): readonly MenuItem<Id>[] {
    return this.list;
  }

  /** -1 when every item is disabled. */
  get selectedIndex(): number {
    return this.index;
  }

  get selected(): MenuItem<Id> | null {
    return this.list[this.index] ?? null;
  }

  /** Move by `delta` (±1) to the next enabled item, wrapping. Returns true if it moved. */
  move(delta: number): boolean {
    const n = this.list.length;
    if (n === 0 || delta === 0) return false;
    const dir = Math.sign(delta);
    const start = this.index < 0 ? (dir > 0 ? -1 : 0) : this.index;
    for (let step = 1; step <= n; step++) {
      const i = (((start + dir * step) % n) + n) % n;
      if (!this.list[i]?.disabled) {
        const changed = i !== this.index;
        this.index = i;
        return changed;
      }
    }
    return false;
  }

  /** Select a specific item (pointer hover / focus). Ignored for disabled items. */
  select(index: number): boolean {
    const item = this.list[index];
    if (!item || item.disabled || index === this.index) return false;
    this.index = index;
    return true;
  }

  selectId(id: Id): boolean {
    return this.select(this.list.findIndex((i) => i.id === id));
  }

  /** Enable/disable an item; if the selection becomes disabled it moves on. */
  setDisabled(id: Id, disabled: boolean): void {
    this.list = this.list.map((i) => (i.id === id ? { ...i, disabled } : i));
    if (this.index < 0 || this.list[this.index]?.disabled) {
      this.index = this.nearestEnabled(Math.max(0, this.index));
    }
  }

  private nearestEnabled(from: number): number {
    const n = this.list.length;
    for (let step = 0; step < n; step++) {
      const i = (from + step) % n;
      if (!this.list[i]?.disabled) return i;
    }
    return -1;
  }
}
