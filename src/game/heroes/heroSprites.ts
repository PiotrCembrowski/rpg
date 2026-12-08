import type { HeroId, HeroesManifest, PixelPoint, PixelRect } from './heroTypes';

/**
 * Animation names a hero sprite may have. Only `idle` exists in the art now;
 * the others will come as extra rows of heroes_sheet.png. Callers always ask
 * for an animation by name and fall back to idle, so adding rows later does
 * not change any call site.
 */
export type HeroAnimationName = 'idle' | 'walk' | 'attack';

export interface HeroAnimation {
  readonly frames: readonly PixelRect[];
  /** Seconds per frame (ignored for single-frame animations). */
  readonly frameDuration: number;
  readonly loop: boolean;
}

export interface HeroSprite {
  readonly heroId: HeroId;
  /** Point inside a frame that sits on the ground: bottom-centre, on `feetRow`. */
  readonly anchor: PixelPoint;
  readonly animations: { readonly idle: HeroAnimation } & Partial<
    Readonly<Record<Exclude<HeroAnimationName, 'idle'>, HeroAnimation>>
  >;
}

/** Build sprite definitions (frames + anchor) from the manifest. Pure data. */
export function buildHeroSprites(manifest: HeroesManifest): ReadonlyMap<HeroId, HeroSprite> {
  const anchor = { x: Math.floor(manifest.spriteSize.w / 2), y: manifest.feetRow };
  const map = new Map<HeroId, HeroSprite>();
  for (const hero of manifest.heroes) {
    map.set(hero.id, {
      heroId: hero.id,
      anchor,
      animations: {
        idle: { frames: [hero.sheetFrame], frameDuration: 0, loop: true },
      },
    });
  }
  return map;
}

export function getAnimation(sprite: HeroSprite, name: HeroAnimationName): HeroAnimation {
  return sprite.animations[name] ?? sprite.animations.idle;
}

/** Frame to show `time` seconds into an animation. */
export function frameAt(animation: HeroAnimation, time: number): PixelRect {
  const { frames, frameDuration, loop } = animation;
  const first = frames[0];
  if (!first) throw new Error('Animation has no frames');
  if (frames.length === 1 || frameDuration <= 0) return first;
  const step = Math.floor(Math.max(0, time) / frameDuration);
  const index = loop ? step % frames.length : Math.min(step, frames.length - 1);
  return frames[index] ?? first;
}

/** Top-left (whole pixels) at which to draw a sprite whose feet are at `feet`. */
export function topLeftFromFeet(sprite: HeroSprite, feet: PixelPoint): PixelPoint {
  return { x: Math.round(feet.x) - sprite.anchor.x, y: Math.round(feet.y) - sprite.anchor.y };
}

/** Feet position of a sprite drawn with its frame's top-left at `topLeft`. */
export function feetFromTopLeft(sprite: HeroSprite, topLeft: PixelPoint): PixelPoint {
  return { x: topLeft.x + sprite.anchor.x, y: topLeft.y + sprite.anchor.y };
}

/**
 * Draw a hero standing at `feet` (logical pixels). Always 1:1, never scaled
 * or rotated; the whole buffer is scaled up later by an integer factor.
 */
export function drawHero(
  ctx: CanvasRenderingContext2D,
  sheet: CanvasImageSource,
  sprite: HeroSprite,
  feet: PixelPoint,
  animation: HeroAnimationName = 'idle',
  time = 0,
): void {
  const frame = frameAt(getAnimation(sprite, animation), time);
  const at = topLeftFromFeet(sprite, feet);
  ctx.drawImage(sheet, frame.x, frame.y, frame.w, frame.h, at.x, at.y, frame.w, frame.h);
}

export const HERO_SHADOW_COLOR = '#080706';

/**
 * Two dark ground rows under a hero, relative to the frame's top-left:
 * 24×2 at (+8,+61) and 30×1 at (+5,+62).
 */
export function drawHeroShadow(ctx: CanvasRenderingContext2D, topLeft: PixelPoint): void {
  ctx.fillStyle = HERO_SHADOW_COLOR;
  ctx.fillRect(topLeft.x + 8, topLeft.y + 61, 24, 2);
  ctx.fillRect(topLeft.x + 5, topLeft.y + 62, 30, 1);
}
