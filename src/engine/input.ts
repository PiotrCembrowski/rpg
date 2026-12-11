/** Abstract menu/game actions, independent of the device that produced them. */
export type InputAction = 'up' | 'down' | 'left' | 'right' | 'confirm' | 'back';

export type Direction = 'up' | 'down' | 'left' | 'right';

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

/** Shoulder buttons (LB / RB) — used to cycle through things, like Tab. */
export type PadCycle = -1 | 1;
const PAD_CYCLE: ReadonlyArray<readonly [number, PadCycle]> = [
  [4, -1],
  [5, 1],
];

const STICK_DEADZONE = 0.3;

export type ActionHandler = (action: InputAction) => void;
export type KeyHandler = (event: KeyboardEvent) => boolean;

/**
 * Turns keyboard and gamepad input into `InputAction`s, and also tracks held
 * directions for direct movement. Mouse/touch is handled by the scenes' DOM.
 */
export class InputService {
  private handler: ActionHandler | null = null;
  private keyHandler: KeyHandler | null = null;
  private cycleHandler: ((dir: PadCycle) => void) | null = null;
  private readonly padPressed = new Map<string, boolean>();
  private readonly heldKeys = new Set<string>();
  private padVector = { x: 0, y: 0 };
  /** Shift (keyboard) or X / Square (pad): run. */
  private shiftHeld = false;
  private padRun = false;
  /** Set once the player touches the screen; used to hide keyboard hints. */
  usedTouch = false;
  private touchListeners: Array<() => void> = [];

  attach(target: Window = window): void {
    target.addEventListener('keydown', (e) => {
      this.shiftHeld = e.shiftKey;
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      if (this.keyHandler?.(e)) {
        e.preventDefault();
        return;
      }
      const action = keyToAction(e.code);
      if (!action) return;
      this.heldKeys.add(e.code);
      // We own these keys: stop page scroll and the native button activation
      // (which would otherwise fire a second "confirm" as a click).
      e.preventDefault();
      // Holding Enter / Space is "hold to fast-forward", not repeated presses.
      if (e.repeat && action === 'confirm') return;
      this.handler?.(action);
    });
    target.addEventListener('keyup', (e) => {
      this.shiftHeld = e.shiftKey;
      this.heldKeys.delete(e.code);
      if (keyToAction(e.code)) e.preventDefault();
    });
    // Don't keep walking when the window loses focus with a key held.
    target.addEventListener('blur', () => {
      this.heldKeys.clear();
      this.shiftHeld = false;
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

  setKeyHandler(handler: KeyHandler | null): void {
    this.keyHandler = handler;
  }

  setCycleHandler(handler: ((dir: PadCycle) => void) | null): void {
    this.cycleHandler = handler;
  }

  onFirstTouch(fn: () => void): () => void {
    this.touchListeners.push(fn);
    return () => {
      this.touchListeners = this.touchListeners.filter((f) => f !== fn);
    };
  }

  /**
   * Held movement as a vector with components in -1..1 (keyboard: -1/0/1;
   * stick: analogue). Not normalised; callers decide how to treat diagonals.
   */
  moveVector(): { x: number; y: number } {
    let x = 0;
    let y = 0;
    for (const code of this.heldKeys) {
      const a = KEY_ACTIONS[code];
      if (a === 'left') x -= 1;
      else if (a === 'right') x += 1;
      else if (a === 'up') y -= 1;
      else if (a === 'down') y += 1;
    }
    x = Math.max(-1, Math.min(1, x + this.padVector.x));
    y = Math.max(-1, Math.min(1, y + this.padVector.y));
    return { x, y };
  }

  /** Run modifier held (Shift, or the pad's X / Square button). */
  isRunHeld(): boolean {
    return this.shiftHeld || this.padRun;
  }

  /** Is a key or gamepad button for this action held down right now? */
  isActionHeld(action: InputAction): boolean {
    for (const code of this.heldKeys) if (KEY_ACTIONS[code] === action) return true;
    for (const [index, a] of PAD_ACTIONS) {
      if (a !== action) continue;
      for (const [key, down] of this.padPressed) if (down && key.endsWith(`:${index}`)) return true;
    }
    return false;
  }

  /** Call once per frame: edge-triggers gamepad buttons and reads the stick / d-pad. */
  pollGamepads(): void {
    this.padVector = { x: 0, y: 0 };
    this.padRun = false;
    if (typeof navigator.getGamepads !== 'function') return;
    for (const pad of navigator.getGamepads()) {
      if (!pad || pad.mapping !== 'standard') continue;
      for (const [index, action] of PAD_ACTIONS) {
        if (this.edge(pad, index)) this.handler?.(action);
      }
      for (const [index, dir] of PAD_CYCLE) {
        if (this.edge(pad, index)) this.cycleHandler?.(dir);
      }
      const held = (i: number) => (pad.buttons[i]?.pressed ? 1 : 0);
      if (held(2)) this.padRun = true;
      const ax = pad.axes[0] ?? 0;
      const ay = pad.axes[1] ?? 0;
      this.padVector.x += (Math.abs(ax) > STICK_DEADZONE ? ax : 0) + held(15) - held(14);
      this.padVector.y += (Math.abs(ay) > STICK_DEADZONE ? ay : 0) + held(13) - held(12);
    }
  }

  private edge(pad: Gamepad, index: number): boolean {
    const key = `${pad.index}:${index}`;
    const down = pad.buttons[index]?.pressed ?? false;
    const was = this.padPressed.get(key) ?? false;
    this.padPressed.set(key, down);
    return down && !was;
  }
}
