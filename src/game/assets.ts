import { loadImage } from '../engine/assets';
import { resolveAssetPath } from './assetPaths';
import { HEROES_MANIFEST } from './heroes/heroes';

/** Every PNG under assets/, as bundler URLs keyed by path relative to assets/. */
const PNG_URLS: Record<string, string> = Object.fromEntries(
  Object.entries(
    // The old 2D Ashford (scenes/ashford_*) is kept in the repo but no longer used or bundled.
    import.meta.glob<string>(['../../assets/**/*.png', '!../../assets/scenes/ashford_*/**'], { eager: true, query: '?url', import: 'default' }),
  ).map(([path, url]) => [path.replace(/^(\.\.\/)+assets\//, ''), url]),
);

/** Folder (inside assets/) that heroes.json lives in; its paths are relative to it. */
const HEROES_DIR = 'sprites/heroes';

export function assetUrl(pathInAssets: string): string {
  const url = PNG_URLS[pathInAssets];
  if (!url) throw new Error(`Missing asset: assets/${pathInAssets}`);
  return url;
}

export interface GameAssets {
  readonly heroSheet: HTMLImageElement;
  readonly titleBackground: HTMLImageElement;
}

/** Load the images the menus need, using the paths named in heroes.json. */
export async function loadGameAssets(): Promise<GameAssets> {
  const [heroSheet, titleBackground] = await Promise.all([
    loadImage(assetUrl(resolveAssetPath(HEROES_DIR, HEROES_MANIFEST.sheet))),
    loadImage(assetUrl(resolveAssetPath(HEROES_DIR, HEROES_MANIFEST.titleScreen.background))),
  ]);
  return { heroSheet, titleBackground };
}
