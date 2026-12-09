import { HEROES_MANIFEST } from '../heroes/heroes';
import { drawHero, drawHeroShadow, feetFromTopLeft, type HeroSprite } from '../heroes/heroSprites';
import type { HeroId, PixelPoint } from '../heroes/heroTypes';
import type { GameAssets } from '../assets';

export interface HeroPlacement {
  readonly id: HeroId;
  /** Frame top-left, logical pixels. */
  readonly topLeft: PixelPoint;
}

/** Title-screen line-up from heroes.json, back-to-front. */
export function titleLineup(): HeroPlacement[] {
  return HEROES_MANIFEST.titleScreen.drawOrder.map((id) => {
    const hero = HEROES_MANIFEST.heroes.find((h) => h.id === id);
    if (!hero) throw new Error(`drawOrder names unknown hero ${id}`);
    return { id, topLeft: hero.titleScreen };
  });
}

/** Draw heroes with their ground shadows, in the given (back-to-front) order. */
export function drawLineup(
  ctx: CanvasRenderingContext2D,
  assets: GameAssets,
  sprites: ReadonlyMap<HeroId, HeroSprite>,
  lineup: readonly HeroPlacement[],
): void {
  for (const { id, topLeft } of lineup) {
    const sprite = sprites.get(id);
    if (!sprite) continue;
    drawHeroShadow(ctx, topLeft);
    drawHero(ctx, assets.heroSheet, sprite, feetFromTopLeft(sprite, topLeft));
  }
}
