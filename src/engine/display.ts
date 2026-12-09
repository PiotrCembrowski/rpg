import { LETTERBOX_COLOR, LOGICAL_HEIGHT, LOGICAL_WIDTH } from './constants';
import { computeViewport, resolveScale, type PixelScaleSetting, type Viewport } from './scale';

/**
 * Owns the pixel-perfect output:
 *  - a 640×360 back buffer that scenes draw into (whole logical pixels only),
 *  - a visible canvas sized to an integer multiple of it in *device* pixels,
 *  - a DOM overlay (`ui`) laid exactly over the visible canvas for text and
 *    accessible controls. Overlay CSS uses `--gpx` = one logical pixel in CSS
 *    px (scenes authored at 320×180 use `--px` = 2 × `--gpx`, see styles.css).
 */
export class Display {
  readonly buffer: HTMLCanvasElement;
  readonly ctx: CanvasRenderingContext2D;
  readonly ui: HTMLElement;
  private readonly screen: HTMLCanvasElement;
  private readonly screenCtx: CanvasRenderingContext2D;
  private scaleSetting: PixelScaleSetting = 'auto';
  private current: Viewport = computeViewport(LOGICAL_WIDTH, LOGICAL_HEIGHT, 1);

  constructor(private readonly root: HTMLElement) {
    root.style.background = LETTERBOX_COLOR;

    this.buffer = document.createElement('canvas');
    this.buffer.width = LOGICAL_WIDTH;
    this.buffer.height = LOGICAL_HEIGHT;
    this.ctx = get2d(this.buffer);

    this.screen = document.createElement('canvas');
    this.screen.className = 'screen';
    this.screen.setAttribute('aria-hidden', 'true');
    this.screenCtx = get2d(this.screen);

    this.ui = document.createElement('div');
    this.ui.className = 'ui';

    root.append(this.screen, this.ui);
    window.addEventListener('resize', () => this.resize());
    // DPR changes (moving the window between monitors, browser zoom).
    this.watchDevicePixelRatio();
    this.resize();
  }

  get viewport(): Viewport {
    return this.current;
  }

  /** Convert a pointer position (client CSS px) to logical pixels, unrounded. */
  clientToLogical(clientX: number, clientY: number): { x: number; y: number } {
    const r = this.ui.getBoundingClientRect();
    return {
      x: ((clientX - r.left) / r.width) * LOGICAL_WIDTH,
      y: ((clientY - r.top) / r.height) * LOGICAL_HEIGHT,
    };
  }

  setScaleSetting(setting: PixelScaleSetting): void {
    this.scaleSetting = setting;
    this.resize();
  }

  resize(): void {
    const dpr = window.devicePixelRatio || 1;
    const availW = Math.round(this.root.clientWidth * dpr);
    const availH = Math.round(this.root.clientHeight * dpr);
    const scale = resolveScale(this.scaleSetting, availW, availH);
    const vp = computeViewport(availW, availH, scale);
    this.current = vp;

    // Backing store in device pixels; CSS size is the same in CSS pixels.
    this.screen.width = vp.width;
    this.screen.height = vp.height;
    for (const el of [this.screen, this.ui]) {
      el.style.left = `${vp.x / dpr}px`;
      el.style.top = `${vp.y / dpr}px`;
      el.style.width = `${vp.width / dpr}px`;
      el.style.height = `${vp.height / dpr}px`;
    }
    this.ui.style.setProperty('--gpx', `${scale / dpr}px`);
    this.present();
  }

  /** Blit the back buffer to the screen with nearest-neighbour at an integer scale. */
  present(): void {
    const c = this.screenCtx;
    c.imageSmoothingEnabled = false;
    c.drawImage(this.buffer, 0, 0, this.current.width, this.current.height);
  }

  private watchDevicePixelRatio(): void {
    const listen = () => {
      const mq = window.matchMedia(`(resolution: ${window.devicePixelRatio}dppx)`);
      mq.addEventListener(
        'change',
        () => {
          this.resize();
          listen();
        },
        { once: true },
      );
    };
    listen();
  }
}

function get2d(canvas: HTMLCanvasElement): CanvasRenderingContext2D {
  const ctx = canvas.getContext('2d', { alpha: false });
  if (!ctx) throw new Error('Canvas 2D is not available');
  ctx.imageSmoothingEnabled = false;
  return ctx;
}
