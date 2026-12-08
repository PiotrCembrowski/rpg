import {
  FAITH_ANCHORS,
  HERO_CLASSES,
  HERO_IDS,
  STAT_KEYS,
  STAT_MAX,
  STAT_MIN,
  type HeroManifestEntry,
  type HeroStats,
  type HeroesManifest,
  type PixelPoint,
  type PixelRect,
} from './heroTypes';

/**
 * Validate raw heroes.json into a typed manifest. Throws with a path-style
 * message on the first problem so bad data fails loudly at startup.
 */
export function parseHeroesManifest(raw: unknown): HeroesManifest {
  const root = obj(raw, 'heroes.json');
  const spriteSize = obj(root.spriteSize, 'spriteSize');
  const size = { w: posInt(spriteSize.w, 'spriteSize.w'), h: posInt(spriteSize.h, 'spriteSize.h') };
  const feetRow = int(root.feetRow, 'feetRow');
  if (feetRow < 0 || feetRow >= size.h) fail('feetRow', `must be within 0..${size.h - 1}`);

  const heroesRaw = root.heroes;
  if (!Array.isArray(heroesRaw)) fail('heroes', 'must be an array');
  const heroes = heroesRaw.map((h, i) => parseHero(h, `heroes[${i}]`));
  const seen = new Set<string>();
  for (const h of heroes) {
    if (seen.has(h.id)) fail('heroes', `duplicate id "${h.id}"`);
    seen.add(h.id);
  }

  const ts = obj(root.titleScreen, 'titleScreen');
  const logical = obj(ts.logicalSize, 'titleScreen.logicalSize');
  const drawOrderRaw = ts.drawOrder;
  if (!Array.isArray(drawOrderRaw)) fail('titleScreen.drawOrder', 'must be an array');
  const drawOrder = drawOrderRaw.map((id, i) => oneOf(id, HERO_IDS, `titleScreen.drawOrder[${i}]`));
  for (const id of drawOrder) {
    if (!seen.has(id)) fail('titleScreen.drawOrder', `unknown hero "${id}"`);
  }

  return {
    spriteSize: size,
    feetRow,
    sheet: str(root.sheet, 'sheet'),
    heroes,
    titleScreen: {
      logicalSize: { w: posInt(logical.w, 'titleScreen.logicalSize.w'), h: posInt(logical.h, 'titleScreen.logicalSize.h') },
      background: str(ts.background, 'titleScreen.background'),
      drawOrder,
      shadow: str(ts.shadow, 'titleScreen.shadow'),
    },
  };
}

function parseHero(raw: unknown, path: string): HeroManifestEntry {
  const h = obj(raw, path);
  const passives = h.passives;
  if (!Array.isArray(passives)) fail(`${path}.passives`, 'must be an array');
  return {
    id: oneOf(h.id, HERO_IDS, `${path}.id`),
    name: str(h.name, `${path}.name`),
    class: oneOf(h.class, HERO_CLASSES, `${path}.class`),
    stats: parseStats(h.stats, `${path}.stats`),
    faithAnchor: oneOf(h.faithAnchor, FAITH_ANCHORS, `${path}.faithAnchor`),
    passives: passives.map((p, i) => str(p, `${path}.passives[${i}]`)),
    file: str(h.file, `${path}.file`),
    sheetFrame: rect(h.sheetFrame, `${path}.sheetFrame`),
    titleScreen: point(h.titleScreen, `${path}.titleScreen`),
  };
}

function parseStats(raw: unknown, path: string): HeroStats {
  const s = obj(raw, path);
  const allowed = new Set<string>(STAT_KEYS);
  for (const key of Object.keys(s)) {
    if (key.toLowerCase() === 'magic') fail(`${path}.magic`, 'heroes have no Magic attribute — use faith');
    if (!allowed.has(key)) fail(`${path}.${key}`, 'unknown stat');
  }
  const stat = (k: (typeof STAT_KEYS)[number]) => {
    const v = int(s[k], `${path}.${k}`);
    if (v < STAT_MIN || v > STAT_MAX) fail(`${path}.${k}`, `must be ${STAT_MIN}–${STAT_MAX}`);
    return v;
  };
  return {
    hp: stat('hp'),
    strength: stat('strength'),
    defense: stat('defense'),
    speed: stat('speed'),
    faith: stat('faith'),
  };
}

function rect(raw: unknown, path: string): PixelRect {
  const r = obj(raw, path);
  return {
    x: int(r.x, `${path}.x`),
    y: int(r.y, `${path}.y`),
    w: posInt(r.w, `${path}.w`),
    h: posInt(r.h, `${path}.h`),
  };
}

function point(raw: unknown, path: string): PixelPoint {
  const p = obj(raw, path);
  return { x: int(p.x, `${path}.x`), y: int(p.y, `${path}.y`) };
}

function obj(v: unknown, path: string): Record<string, unknown> {
  if (typeof v !== 'object' || v === null || Array.isArray(v)) fail(path, 'must be an object');
  return v as Record<string, unknown>;
}

function str(v: unknown, path: string): string {
  if (typeof v !== 'string' || v.length === 0) fail(path, 'must be a non-empty string');
  return v;
}

function int(v: unknown, path: string): number {
  if (typeof v !== 'number' || !Number.isInteger(v)) fail(path, 'must be a whole number');
  return v;
}

function posInt(v: unknown, path: string): number {
  const n = int(v, path);
  if (n <= 0) fail(path, 'must be positive');
  return n;
}

function oneOf<T extends string>(v: unknown, options: readonly T[], path: string): T {
  if (typeof v !== 'string' || !(options as readonly string[]).includes(v)) {
    fail(path, `must be one of ${options.join(', ')}`);
  }
  return v as T;
}

function fail(path: string, message: string): never {
  throw new Error(`Invalid hero data at ${path}: ${message}`);
}
