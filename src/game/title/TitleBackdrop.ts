import { TITLE_HEIGHT, TITLE_SCALE, TITLE_WIDTH } from '../../engine/constants';
import type { GameAssets } from '../assets';
import type { HeroSprite } from '../heroes/heroSprites';
import type { HeroId } from '../heroes/heroTypes';
import { AmbientParticles } from './ambient';
import { drawLineup, titleLineup, type HeroPlacement } from './backdrop';

/**
 * The title scene's picture: background, drifting ash/embers, and the four
 * heroes on their shadows. Shared by Title and Options so the motion carries
 * across without a jump. It is authored at 320×180 and drawn into its own
 * buffer, which is then copied at exactly 2× (nearest-neighbour) into the
 * 640×360 frame — so it looks the same as when it was the whole game.
 */
export class TitleBackdrop {
  private readonly ambient: AmbientParticles | null;
  private readonly lineup: readonly HeroPlacement[] = titleLineup();
  private readonly buffer: HTMLCanvasElement;
  private readonly ctx: CanvasRenderingContext2D;

  constructor(
    private readonly assets: GameAssets,
    private readonly sprites: ReadonlyMap<HeroId, HeroSprite>,
    ambientMotion: boolean,
  ) {
    this.ambient = ambientMotion ? new AmbientParticles() : null;
    this.buffer = document.createElement('canvas');
    this.buffer.width = TITLE_WIDTH;
    this.buffer.height = TITLE_HEIGHT;
    const ctx = this.buffer.getContext('2d', { alpha: false });
    if (!ctx) throw new Error('Canvas 2D is not available');
    this.ctx = ctx;
  }

  update(dt: number): void {
    this.ambient?.update(dt);
  }

  render(target: CanvasRenderingContext2D, { heroes = true }: { heroes?: boolean } = {}): void {
    const ctx = this.ctx;
    ctx.imageSmoothingEnabled = false;
    ctx.drawImage(this.assets.titleBackground, 0, 0);
    // Ash sits behind the heroes so the sprites stay exactly as drawn.
    this.ambient?.render(ctx);
    if (heroes) drawLineup(ctx, this.assets, this.sprites, this.lineup);
    target.imageSmoothingEnabled = false;
    target.drawImage(this.buffer, 0, 0, TITLE_WIDTH * TITLE_SCALE, TITLE_HEIGHT * TITLE_SCALE);
  }
}
