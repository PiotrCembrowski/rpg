import { resolveAssetPath } from '../assetPaths';
import { assetUrl } from '../assets';
import type { BakedSceneData } from './bakedTypes';
import { decodeDepthRg, type DepthMap, type Pixels } from './depthMask';
import { parseBakedScene } from './parseBaked';
import { WalkGrid } from './world';

/** Folder inside assets/ holding the baked scenes; NPC sprite paths are relative to it. */
export const BAKED_DIR = 'scenes3d';
/** The player's sprite (relative to BAKED_DIR). */
export const PLAYER_SPRITE = 'sprites/player_aldric_idle.png';
/** Background chunk size: the town (4290 px wide) is cut so no texture exceeds this. */
export const CHUNK = 512;

const FILES = import.meta.glob<unknown>('../../../assets/scenes3d/*/scene.json', { eager: true, import: 'default' });

/** Every baked scene, keyed by its id (= its folder name). */
export const BAKED_SCENES: ReadonlyMap<string, BakedSceneData> = new Map(
  Object.entries(FILES).map(([path, raw]) => {
    const folder = /scenes3d\/([^/]+)\/scene\.json$/.exec(path)![1]!;
    const data = parseBakedScene(raw, `assets/${BAKED_DIR}/${folder}/scene.json`);
    if (data.id !== folder) throw new Error(`assets/${BAKED_DIR}/${folder}/scene.json: id "${data.id}" should match its folder`);
    return [data.id, data];
  }),
);

export function bakedScene(id: string): BakedSceneData {
  const d = BAKED_SCENES.get(id);
  if (!d) throw new Error(`Unknown baked scene "${id}"`);
  return d;
}

/** A piece of the background at (x, y) in image pixels. */
export interface Chunk {
  readonly x: number;
  readonly y: number;
  readonly image: HTMLCanvasElement;
}

/** A sprite's pixels plus a canvas the masked copy is written to each frame. */
export interface SpriteSource extends Pixels {
  readonly path: string;
}

export interface LoadedBaked {
  readonly data: BakedSceneData;
  readonly chunks: readonly Chunk[];
  /** Chunk columns / rows (chunks are row-major). */
  readonly chunkCols: number;
  readonly chunkRows: number;
  readonly depth: DepthMap;
  readonly grid: WalkGrid;
  /** NPC sprites and the player's, keyed by path relative to BAKED_DIR. */
  readonly sprites: ReadonlyMap<string, SpriteSource>;
}

const cache = new Map<string, Promise<LoadedBaked>>();

/** Load (once) everything a baked scene needs to play. */
export function loadBaked(id: string): Promise<LoadedBaked> {
  let p = cache.get(id);
  if (!p) {
    p = load(bakedScene(id));
    cache.set(id, p);
    p.catch(() => cache.delete(id));
  }
  return p;
}

function url(data: BakedSceneData, file: string): string {
  return assetUrl(resolveAssetPath(`${BAKED_DIR}/${data.id}`, file));
}

/** Decode a PNG as stored: no colour-space conversion, no premultiplication. */
async function bitmap(src: string): Promise<ImageBitmap> {
  const res = await fetch(src);
  if (!res.ok) throw new Error(`${src}: HTTP ${res.status}`);
  return createImageBitmap(await res.blob(), { colorSpaceConversion: 'none', premultiplyAlpha: 'none' });
}

function canvas(w: number, h: number): HTMLCanvasElement {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  return c;
}

function readPixels(src: CanvasImageSource, sx: number, sy: number, w: number, h: number): Uint8ClampedArray {
  const c = canvas(w, h);
  const ctx = c.getContext('2d', { willReadFrequently: true })!;
  ctx.drawImage(src, sx, sy, w, h, 0, 0, w, h);
  return ctx.getImageData(0, 0, w, h).data;
}

async function load(data: BakedSceneData): Promise<LoadedBaked> {
  const spritePaths = [...new Set([...data.npcs.map((n) => n.sprite), PLAYER_SPRITE])];
  const [bg, depthImg, walkImg, floorImg, ...spriteImgs] = await Promise.all([
    bitmap(url(data, data.image)),
    bitmap(url(data, data.depthImage)),
    bitmap(url(data, data.walk.image)),
    bitmap(url(data, data.floorImage)),
    ...spritePaths.map((p) => bitmap(assetUrl(resolveAssetPath(BAKED_DIR, p)))),
  ]);
  const { w, h } = data.size;
  for (const [name, im] of [['background', bg], ['depth', depthImg]] as const) {
    if (im.width !== w || im.height !== h) throw new Error(`${data.id}: ${name} is ${im.width}×${im.height}, expected ${w}×${h}`);
  }

  // Background: whole-pixel copies into chunks, never scaled or filtered.
  const chunkCols = Math.ceil(w / CHUNK);
  const chunkRows = Math.ceil(h / CHUNK);
  const chunks: Chunk[] = [];
  for (let cy = 0; cy < chunkRows; cy++) {
    for (let cx = 0; cx < chunkCols; cx++) {
      const x = cx * CHUNK;
      const y = cy * CHUNK;
      const cw = Math.min(CHUNK, w - x);
      const ch = Math.min(CHUNK, h - y);
      const c = canvas(cw, ch);
      const ctx = c.getContext('2d')!;
      ctx.imageSmoothingEnabled = false;
      ctx.drawImage(bg, x, y, cw, ch, 0, 0, cw, ch);
      chunks.push({ x, y, image: c });
    }
  }
  bg.close();

  // Depth: decoded once, a strip at a time to keep the temporary small.
  const depth = new Uint16Array(w * h);
  for (let y = 0; y < h; y += CHUNK) {
    const sh = Math.min(CHUNK, h - y);
    decodeDepthRg(readPixels(depthImg, 0, y, w, sh), depth, y * w);
  }
  depthImg.close();

  const cols = walkImg.width;
  const rows = walkImg.height;
  if (floorImg.width !== cols || floorImg.height !== rows) throw new Error(`${data.id}: floor.png should be ${cols}×${rows}`);
  const red = (px: Uint8ClampedArray) => Uint8Array.from({ length: px.length / 4 }, (_, i) => px[i * 4]!);
  const grid = WalkGrid.fromBytes(cols, rows, data.walk.cell, red(readPixels(walkImg, 0, 0, cols, rows)), red(readPixels(floorImg, 0, 0, cols, rows)));

  const sprites = new Map(
    spritePaths.map((path, i) => {
      const im = spriteImgs[i]!;
      return [path, { path, width: im.width, height: im.height, data: readPixels(im, 0, 0, im.width, im.height) }] as const;
    }),
  );
  return { data, chunks, chunkCols, chunkRows, depth: { width: w, height: h, data: depth }, grid, sprites };
}
