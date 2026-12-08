import type { GameAssets } from '../assets';
import type { HeroSprite } from '../heroes/heroSprites';
import type { HeroId } from '../heroes/heroTypes';
import { AmbientParticles } from './ambient';
import { drawLineup, titleLineup, type HeroPlacement } from './backdrop';

/**
 * The title scene's picture: background, drifting ash/embers, and the four
 * heroes on their shadows. Shared by Title and Options so the motion carries
 * across without a jump.
 */
export class TitleBackdrop {
  private readonly ambient: AmbientParticles | null;
  private readonly lineup: readonly HeroPlacement[] = titleLineup();

  constructor(
    private readonly assets: GameAssets,
    private readonly sprites: ReadonlyMap<HeroId, HeroSprite>,
    ambientMotion: boolean,
  ) {
    this.ambient = ambientMotion ? new AmbientParticles() : null;
  }

  update(dt: number): void {
    this.ambient?.update(dt);
  }

  render(ctx: CanvasRenderingContext2D, { heroes = true }: { heroes?: boolean } = {}): void {
    ctx.drawImage(this.assets.titleBackground, 0, 0);
    // Ash sits behind the heroes so the sprites stay exactly as drawn.
    this.ambient?.render(ctx);
    if (heroes) drawLineup(ctx, this.assets, this.sprites, this.lineup);
  }
}
