import { DIRECTIONS_8, type Direction8 } from '../heroes/heroSprites';
import { HERO_IDS, type HeroId } from '../heroes/heroTypes';
import type { Point, Polygon, SceneData, SceneEncounterZone, SceneExit, SceneGlow, SceneHotspot, SceneIso, SceneLights, SceneProp } from './sceneTypes';

/** Selection circle and move marker used when a scene.json has no `ui` block. */
export const DEFAULT_SCENE_UI: SceneData['ui'] = {
  selectionCircle: { w: 36, h: 13, outer: '#C9A961', inner: '#786439' },
  moveMarker: { color: '#C9A961', ring: '#786439' },
};

/** Validate a raw scene.json. Throws with a path to the first problem. */
export function parseSceneData(raw: unknown, file = 'scene.json'): SceneData {
  const r = obj(raw, file);
  const at = (p: string) => `${file}: ${p}`;
  const size = obj(r.logicalSize, at('logicalSize'));
  const layers = obj(r.layers, at('layers'));
  // `player` and `ui` are optional: manor rooms are entered through exits and
  // share the default selection circle and marker.
  const player = r.player === undefined ? {} : obj(r.player, at('player'));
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
      hero: oneOf<HeroId>(player.hero ?? 'aldric', HERO_IDS, at('player.hero')),
      start: player.start === undefined ? null : point(player.start, at('player.start')),
      facing: oneOf<Direction8>(player.facing ?? 'S', DIRECTIONS_8, at('player.facing')),
    },
    hotspots: arr(r.hotspots ?? [], at('hotspots')).map((h, i) => parseHotspot(h, at(`hotspots[${i}]`))),
    lights: parseLights(r.lights, at('lights')),
    exits: arr(r.exits ?? [], at('exits')).map((e, i) => parseExit(e, at(`exits[${i}]`))),
    iso: r.iso === undefined ? null : parseIso(r.iso, at('iso')),
    encounters: arr(r.encounters ?? [], at('encounters')).map((z, i) => parseZone(z, at(`encounters[${i}]`))),
    ui: r.ui === undefined ? DEFAULT_SCENE_UI : parseUi(r.ui, at('ui')),
  };
}

function parseUi(raw: unknown, path: string): SceneData['ui'] {
  const ui = obj(raw, path);
  const sel = obj(ui.selectionCircle, `${path}.selectionCircle`);
  const marker = obj(ui.moveMarker, `${path}.moveMarker`);
  return {
    selectionCircle: {
      w: num(sel.w, `${path}.selectionCircle.w`),
      h: num(sel.h, `${path}.selectionCircle.h`),
      outer: color(sel.outer, `${path}.selectionCircle.outer`),
      inner: color(sel.inner, `${path}.selectionCircle.inner`),
    },
    moveMarker: {
      color: color(marker.color, `${path}.moveMarker.color`),
      ring: color(marker.ring, `${path}.moveMarker.ring`),
    },
  };
}

function parseIso(raw: unknown, path: string): SceneIso {
  const o = obj(raw, path);
  const n = (k: string) => num(o[k], `${path}.${k}`);
  return {
    tileW: n('tileW'),
    tileH: n('tileH'),
    originX: n('originX'),
    originY: n('originY'),
    tilesX: n('tilesX'),
    tilesY: n('tilesY'),
    wallHeight: n('wallHeight'),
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
    foreground: p.foreground === undefined ? false : bool(p.foreground, `${path}.foreground`),
    floor: p.floor === undefined ? false : bool(p.floor, `${path}.floor`),
  };
}

function parseZone(raw: unknown, path: string): SceneEncounterZone {
  const z = obj(raw, path);
  return {
    id: str(z.id, `${path}.id`),
    table: optStr(z.table, `${path}.table`),
    polygon: polygon(z.polygon, `${path}.polygon`),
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

/** Accepts the manor format (`to`, `spawnPoint`, `label`, `locked`) and the older `target`/`spawn`. */
function parseExit(raw: unknown, path: string): SceneExit {
  const e = obj(raw, path);
  const toKey = e.to !== undefined ? 'to' : 'target';
  const spawnKey = e.spawnPoint !== undefined ? 'spawnPoint' : 'spawn';
  return {
    id: str(e.id, `${path}.id`),
    polygon: polygon(e.polygon, `${path}.polygon`),
    target: str(e[toKey], `${path}.${toKey}`),
    spawn: e[spawnKey] === undefined ? undefined : point(e[spawnKey], `${path}.${spawnKey}`),
    facing: e.facing === undefined ? undefined : oneOf<Direction8>(e.facing, DIRECTIONS_8, `${path}.facing`),
    label: optStr(e.label, `${path}.label`),
    locked: optStr(e.locked, `${path}.locked`),
  };
}

function parseLights(raw: unknown, path: string): SceneLights {
  if (raw === undefined) return { candles: [], embers: [], glows: [], moonbeam: null };
  const l = obj(raw, path);
  const beam = l.moonbeam === undefined ? null : obj(l.moonbeam, `${path}.moonbeam`);
  const glows = arr(l.glows ?? [], `${path}.glows`).map((g, i) => parseGlow(g, `${path}.glows[${i}]`));
  if (l.candleGlow !== undefined) glows.unshift(parseGlow(l.candleGlow, `${path}.candleGlow`));
  return {
    candles: arr(l.candles ?? [], `${path}.candles`).map((c, i) => point(c, `${path}.candles[${i}]`)),
    embers: arr(l.embers ?? [], `${path}.embers`).map((c, i) => point(c, `${path}.embers[${i}]`)),
    glows,
    moonbeam: beam && {
      polygon: polygon(beam.polygon, `${path}.moonbeam.polygon`),
      color: color(beam.color, `${path}.moonbeam.color`),
    },
  };
}

function parseGlow(raw: unknown, path: string): SceneGlow {
  const g = obj(raw, path);
  return {
    x: num(g.x, `${path}.x`),
    y: num(g.y, `${path}.y`),
    radius: num(g.radius, `${path}.radius`),
    color: color(g.color, `${path}.color`),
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
function bool(v: unknown, path: string): boolean {
  if (typeof v !== 'boolean') fail(path, 'must be true or false');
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
