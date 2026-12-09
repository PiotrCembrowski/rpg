import type { InputAction, PadCycle } from './input';

/**
 * A screen of the game. Scenes draw into the 640×360 back buffer in `render`
 * and may mount DOM (text, buttons) into the display overlay in `enter`.
 */
export interface Scene {
  enter(): void;
  exit(): void;
  update(dtSeconds: number): void;
  render(ctx: CanvasRenderingContext2D): void;
  onAction(action: InputAction): void;
  /**
   * Raw key hook, called before the key is mapped to an action. Return true
   * to consume it (e.g. Tab to cycle hotspots, debug keys).
   */
  onKey?(event: KeyboardEvent): boolean;
  /** Gamepad shoulder buttons (LB = -1, RB = +1). */
  onCycle?(dir: PadCycle): void;
}

export class SceneManager {
  private active: Scene | null = null;

  get current(): Scene | null {
    return this.active;
  }

  switchTo(next: Scene): void {
    this.active?.exit();
    this.active = next;
    next.enter();
  }

  dispatchKey(event: KeyboardEvent): boolean {
    return this.active?.onKey?.(event) ?? false;
  }

  dispatchCycle(dir: PadCycle): void {
    this.active?.onCycle?.(dir);
  }

  dispatch(action: InputAction): void {
    this.active?.onAction(action);
  }
}
