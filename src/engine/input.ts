/** Abstract menu/game actions, independent of the device that produced them. */
export type InputAction = 'up' | 'down' | 'left' | 'right' | 'confirm' | 'back';

/** Keyboard mapping by physical key (`KeyboardEvent.code`), so WASD works on any layout. */
const KEY_ACTIONS: Readonly<Record<string, InputAction>> = {
  ArrowUp: 'up',
  KeyW: 'up',
  ArrowDown: 'down',
  KeyS: 'down',
  ArrowLeft: 'left',
  KeyA: 'left',
  ArrowRight: 'right',
  KeyD: 'right',
  Enter: 'confirm',
  NumpadEnter: 'confirm',
  Space: 'confirm',
  Escape: 'back',
  Backspace: 'back',
};

export function keyToAction(code: string): InputAction | null {
  return KEY_ACTIONS[code] ?? null;
}

/** Standard-mapping gamepad buttons: A, B, d-pad. */
const PAD_ACTIONS: ReadonlyArray<readonly [number, InputAction]> = [
  [0, 'confirm'],
  [1, 'back'],
  [12, 'up'],
  [13, 'down'],
  [14, 'left'],
  [15, 'right'],
];

export type ActionHandler = (action: InputAction) => void;

/**
 * Turns keyboard and gamepad input into `InputAction`s. Mouse/touch is handled
 * by the DOM overlay itself (real buttons), so it is not routed through here.
 */
export class InputService {
  private handler: ActionHandler | null = null;
  private readonly padPressed = new Map<string, boolean>();
  /** Set once the player touches the screen; used to hide keyboard hints. */
  usedTouch = false;
  private touchListeners: Array<() => void> = [];

  attach(target: Window = window): void {
    target.addEventListener('keydown', (e) => {
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      const action = keyToAction(e.code);
      if (!action) return;
      // We own these keys: stop page scroll and the native button activation
      // (which would otherwise fire a second "confirm" as a click).
      e.preventDefault();
      this.handler?.(action);
    });
    target.addEventListener('keyup', (e) => {
      if (keyToAction(e.code)) e.preventDefault();
    });
    target.addEventListener(
      'touchstart',
      () => {
        if (this.usedTouch) return;
        this.usedTouch = true;
        for (const fn of this.touchListeners) fn();
      },
      { passive: true },
    );
  }

  setHandler(handler: ActionHandler | null): void {
    this.handler = handler;
  }

  onFirstTouch(fn: () => void): () => void {
    this.touchListeners.push(fn);
    return () => {
      this.touchListeners = this.touchListeners.filter((f) => f !== fn);
    };
  }

  /** Call once per frame: edge-triggers gamepad buttons into actions. */
  pollGamepads(): void {
    if (typeof navigator.getGamepads !== 'function') return;
    for (const pad of navigator.getGamepads()) {
      if (!pad || pad.mapping !== 'standard') continue;
      for (const [index, action] of PAD_ACTIONS) {
        const key = `${pad.index}:${index}`;
        const down = pad.buttons[index]?.pressed ?? false;
        const was = this.padPressed.get(key) ?? false;
        this.padPressed.set(key, down);
        if (down && !was) this.handler?.(action);
      }
    }
  }
}
