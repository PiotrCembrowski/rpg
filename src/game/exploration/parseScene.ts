import { DIRECTIONS_8, type Direction8 } from '../heroes/heroSprites';
import { HERO_IDS, type HeroId } from '../heroes/heroTypes';
import type { Point, Polygon, SceneData, SceneExit, SceneHotspot, SceneLights, SceneProp } from './sceneTypes';

/** Validate a raw scene.json. Throws with a path to the first problem. */
export function parseSceneData(raw: unknown, file = 'scene.json'): SceneData {
  const r = obj(raw, file);
  const at = (p: string) => `${file}: ${p}`;
  const size = obj(r.logicalSize, at('logicalSize'));
  const layers = obj(r.layers, at('layers'));
  const player = obj(r.player, at('player'));
  const ui = obj(r.ui, at('ui'));
  const sel = obj(ui.selectionCircle, at('ui.selectionCircle'));
  const marker = obj(ui.moveMarker, at('ui.moveMarker'));
  return {
    id: str(r.id, at('id')),
    name: str(r.name, at('name')),
    subtitle: typeof r.subtitle === 'string' ? r.subtitle : '',
    logicalSize: { w: num(size.w, at('logicalSize.w')), h: num(size.h, at('logicalSize.h')) },
    layers: {
      background: str(layers.background, at('layers.background')),
      foreground: optStr(layers.foreground, at('layers.foreground')),
      walkMask: str(layers.walkMask, at('layers.walkMask')),
      lightMap: optStr(layers.lightMap, at('layers.lightMap')),
    },
    props: arr(r.props ?? [], at('props')).map((p, i) => parseProp(p, at(`props[${i}]`))),
    player: {
      hero: oneOf<HeroId>(player.hero, HERO_IDS, at('player.hero')),
      start: point(player.start, at('player.start')),
      facing: oneOf<Direction8>(player.facing ?? 'S', DIRECTIONS_8, at('player.facing')),
    },
    hotspots: arr(r.hotspots ?? [], at('hotspots')).map((h, i) => parseHotspot(h, at(`hotspots[${i}]`))),
    lights: parseLights(r.lights, at('lights')),
    exits: arr(r.exits ?? [], at('exits')).map((e, i) => parseExit(e, at(`exits[${i}]`))),
    ui: {
      selectionCircle: {
        w: num(sel.w, at('ui.selectionCircle.w')),
        h: num(sel.h, at('ui.selectionCircle.h')),
        outer: color(sel.outer, at('ui.selectionCircle.outer')),
        inner: color(sel.inner, at('ui.selectionCircle.inner')),
      },
      moveMarker: {
        color: color(marker.color, at('ui.moveMarker.color')),
        ring: color(marker.ring, at('ui.moveMarker.ring')),
      },
    },
  };
}

function parseProp(raw: unknown, path: string): SceneProp {
  const p = obj(raw, path);
  return {
    id: str(p.id, `${path}.id`),
    sprite: str(p.sprite, `${path}.sprite`),
    x: num(p.x, `${path}.x`),
    y: num(p.y, `${path}.y`),
    baseY: num(p.baseY, `${path}.baseY`),
  };
}

function parseHotspot(raw: unknown, path: string): SceneHotspot {
  const h = obj(raw, path);
  return {
    id: str(h.id, `${path}.id`),
    polygon: polygon(h.polygon, `${path}.polygon`),
    interactPoint: point(h.interactPoint, `${path}.interactPoint`),
    examine: str(h.examine, `${path}.examine`),
  };
}

function parseExit(raw: unknown, path: string): SceneExit {
  const e = obj(raw, path);
  return {
    id: str(e.id, `${path}.id`),
    polygon: polygon(e.polygon, `${path}.polygon`),
    target: str(e.target, `${path}.target`),
    spawn: e.spawn === undefined ? undefined : point(e.spawn, `${path}.spawn`),
    facing: e.facing === undefined ? undefined : oneOf<Direction8>(e.facing, DIRECTIONS_8, `${path}.facing`),
  };
}

function parseLights(raw: unknown, path: string): SceneLights {
  if (raw === undefined) return { candles: [], candleGlow: null, moonbeam: null };
  const l = obj(raw, path);
  const glow = l.candleGlow === undefined ? null : obj(l.candleGlow, `${path}.candleGlow`);
  const beam = l.moonbeam === undefined ? null : obj(l.moonbeam, `${path}.moonbeam`);
  return {
    candles: arr(l.candles ?? [], `${path}.candles`).map((c, i) => point(c, `${path}.candles[${i}]`)),
    candleGlow: glow && {
      x: num(glow.x, `${path}.candleGlow.x`),
      y: num(glow.y, `${path}.candleGlow.y`),
      radius: num(glow.radius, `${path}.candleGlow.radius`),
      color: color(glow.color, `${path}.candleGlow.color`),
    },
    moonbeam: beam && {
      polygon: polygon(beam.polygon, `${path}.moonbeam.polygon`),
      color: color(beam.color, `${path}.moonbeam.color`),
    },
  };
}

/** Accepts `{x, y}` or `[x, y]`. */
function point(v: unknown, path: string): Point {
  if (Array.isArray(v) && v.length === 2) return { x: num(v[0], `${path}[0]`), y: num(v[1], `${path}[1]`) };
  const o = obj(v, path);
  return { x: num(o.x, `${path}.x`), y: num(o.y, `${path}.y`) };
}

function polygon(v: unknown, path: string): Polygon {
  const pts = arr(v, path).map((p, i) => point(p, `${path}[${i}]`));
  if (pts.length < 3) fail(path, 'needs at least 3 points');
  return pts;
}

function obj(v: unknown, path: string): Record<string, unknown> {
  if (typeof v !== 'object' || v === null || Array.isArray(v)) fail(path, 'must be an object');
  return v as Record<string, unknown>;
}
function arr(v: unknown, path: string): unknown[] {
  if (!Array.isArray(v)) fail(path, 'must be an array');
  return v;
}
function str(v: unknown, path: string): string {
  if (typeof v !== 'string' || v.length === 0) fail(path, 'must be a non-empty string');
  return v;
}
function optStr(v: unknown, path: string): string | null {
  return v === undefined || v === null ? null : str(v, path);
}
function num(v: unknown, path: string): number {
  if (typeof v !== 'number' || !Number.isFinite(v)) fail(path, 'must be a number');
  return v;
}
function color(v: unknown, path: string): string {
  const s = str(v, path);
  if (!/^#[0-9a-f]{6}$/i.test(s)) fail(path, 'must be a #RRGGBB colour');
  return s;
}
function oneOf<T extends string>(v: unknown, options: readonly T[], path: string): T {
  if (typeof v !== 'string' || !(options as readonly string[]).includes(v)) fail(path, `must be one of ${options.join(', ')}`);
  return v as T;
}
function fail(path: string, message: string): never {
  throw new Error(`Invalid scene data at ${path}: ${message}`);
}
