import type { InputAction } from './input';

/**
 * A screen of the game. Scenes draw into the 320×180 back buffer in `render`
 * and may mount DOM (text, buttons) into the display overlay in `enter`.
 */
export interface Scene {
  enter(): void;
  exit(): void;
  update(dtSeconds: number): void;
  render(ctx: CanvasRenderingContext2D): void;
  onAction(action: InputAction): void;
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

  dispatch(action: InputAction): void {
    this.active?.onAction(action);
  }
}
