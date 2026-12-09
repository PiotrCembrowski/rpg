import { loadImage } from '../../engine/assets';
import { resolveAssetPath } from '../assetPaths';
import { assetUrl } from '../assets';
import { parseSceneData } from './parseScene';
import type { SceneData } from './sceneTypes';
import { WalkMask } from './walkMask';

/** Every assets/scenes/<id>/scene.json, bundled at build time. */
const SCENE_FILES = import.meta.glob<unknown>('../../../assets/scenes/*/scene.json', {
  eager: true,
  import: 'default',
});

export interface SceneEntry {
  readonly data: SceneData;
  /** Folder inside assets/ that the scene's file names are relative to. */
  readonly dir: string;
}

export const SCENES: ReadonlyMap<string, SceneEntry> = new Map(
  Object.entries(SCENE_FILES).map(([path, raw]) => {
    const dir = path.replace(/^(\.\.\/)+assets\//, '').replace(/\/scene\.json$/, '');
    const data = parseSceneData(raw, `assets/${dir}/scene.json`);
    const folder = dir.split('/').pop();
    if (data.id !== folder) throw new Error(`Scene id "${data.id}" must match its folder "${folder}"`);
    return [data.id, { data, dir }];
  }),
);

/** Where New Game starts (placeholder until the real opening exists). */
export const FIRST_SCENE_ID = 'undercroft';

export interface LightMapData {
  readonly width: number;
  readonly height: number;
  /** One byte (0–255) per pixel. */
  readonly data: Uint8Array;
}

export interface LoadedScene {
  readonly entry: SceneEntry;
  readonly background: HTMLImageElement;
  readonly foreground: HTMLImageElement | null;
  readonly walkMask: WalkMask;
  readonly lightMap: LightMapData | null;
  readonly props: ReadonlyMap<string, HTMLImageElement>;
}

export function getScene(id: string): SceneEntry {
  const entry = SCENES.get(id);
  if (!entry) throw new Error(`Unknown scene "${id}"`);
  return entry;
}

/** Load all images of a scene and decode its walk mask and light map. */
export async function loadScene(id: string): Promise<LoadedScene> {
  const entry = getScene(id);
  const { data, dir } = entry;
  const img = (file: string) => loadImage(assetUrl(resolveAssetPath(dir, file)));
  const [background, foreground, maskImg, lightImg, ...propImgs] = await Promise.all([
    img(data.layers.background),
    data.layers.foreground ? img(data.layers.foreground) : Promise.resolve(null),
    img(data.layers.walkMask),
    data.layers.lightMap ? img(data.layers.lightMap) : Promise.resolve(null),
    ...data.props.map((p) => img(p.sprite)),
  ]);
  const { w, h } = data.logicalSize;
  for (const [name, im] of [['background', background], ['walkMask', maskImg], ['foreground', foreground], ['lightMap', lightImg]] as const) {
    if (im && (im.width !== w || im.height !== h)) {
      throw new Error(`${dir}: ${name} is ${im.width}×${im.height}, expected ${w}×${h}`);
    }
  }
  const maskPx = pixels(maskImg);
  const walkMask = WalkMask.fromRgba(maskImg.width, maskImg.height, maskPx);
  let lightMap: LightMapData | null = null;
  if (lightImg) {
    const px = pixels(lightImg);
    const out = new Uint8Array(lightImg.width * lightImg.height);
    for (let i = 0; i < out.length; i++) out[i] = px[i * 4]!;
    lightMap = { width: lightImg.width, height: lightImg.height, data: out };
  }
  const props = new Map(data.props.map((p, i) => [p.id, propImgs[i]!]));
  return { entry, background, foreground, walkMask, lightMap, props };
}

function pixels(image: HTMLImageElement): Uint8ClampedArray {
  const c = document.createElement('canvas');
  c.width = image.width;
  c.height = image.height;
  const ctx = c.getContext('2d', { willReadFrequently: true })!;
  ctx.drawImage(image, 0, 0);
  return ctx.getImageData(0, 0, c.width, c.height).data;
}
