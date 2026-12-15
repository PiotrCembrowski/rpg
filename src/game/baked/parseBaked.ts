import type { SceneEncounterZone } from '../exploration/sceneTypes';
import type { BakedExit, BakedLight, BakedNpc, BakedSceneData, Vec3 } from './bakedTypes';

type Obj = Record<string, unknown>;

/** Validate a scenes3d scene.json; throws one error listing every problem. */
export function parseBakedScene(raw: unknown, file: string): BakedSceneData {
  const errors: string[] = [];
  const fail = <T>(path: string, msg: string, fallback: T): T => {
    errors.push(`${path}: ${msg}`);
    return fallback;
  };
  const obj = (v: unknown, path: string): Obj => (typeof v === 'object' && v !== null && !Array.isArray(v) ? (v as Obj) : fail(path, 'expected an object', {}));
  const num = (v: unknown, path: string): number => (typeof v === 'number' && Number.isFinite(v) ? v : fail(path, 'expected a number', 0));
  const str = (v: unknown, path: string): string => (typeof v === 'string' && v.length > 0 ? v : fail(path, 'expected a string', ''));
  const arr = (v: unknown, path: string): unknown[] => (Array.isArray(v) ? v : fail(path, 'expected an array', []));
  const nums = (v: unknown, n: number, path: string): number[] => {
    const a = arr(v, path);
    if (a.length !== n) fail(path, `expected ${n} numbers`, null);
    return Array.from({ length: n }, (_, i) => num(a[i], `${path}[${i}]`));
  };
  const rgb = (v: unknown, path: string) => nums(v, 3, path) as unknown as readonly [number, number, number];

  const o = obj(raw, 'scene');
  const kind = o.kind === 'exterior' || o.kind === 'interior' ? o.kind : fail('kind', 'expected "exterior" or "interior"', 'interior' as const);
  const [w, h] = nums(o.size, 2, 'size');
  const proj = obj(o.projection, 'projection');
  const [ww, wh] = nums(o.world, 2, 'world');
  const depth = obj(o.depth, 'depth');
  const walk = obj(o.walk, 'walk');
  const floor = obj(o.floor, 'floor');

  const lights: BakedLight[] = arr(o.lights, 'lights').map((l, i) => {
    const p = `lights[${i}]`;
    const lo = obj(l, p);
    return { x: num(lo.x, `${p}.x`), y: num(lo.y, `${p}.y`), z: num(lo.z, `${p}.z`), color: rgb(lo.color, `${p}.color`), radius: num(lo.radius, `${p}.radius`) };
  });
  const npcs: BakedNpc[] = arr(o.npcs ?? [], 'npcs').map((n, i) => {
    const p = `npcs[${i}]`;
    const no = obj(n, p);
    return { sprite: str(no.sprite, `${p}.sprite`), preset: str(no.preset, `${p}.preset`), x: num(no.x, `${p}.x`), y: num(no.y, `${p}.y`), z: num(no.z, `${p}.z`) };
  });
  const spawn = new Map<string, Vec3>(
    Object.entries(obj(o.spawn, 'spawn')).map(([k, v]) => {
      const [x, y, z] = nums(v, 3, `spawn.${k}`);
      return [k, { x: x!, y: y!, z: z! }];
    }),
  );
  const exits: BakedExit[] = arr(o.exits ?? [], 'exits').map((e, i) => {
    const p = `exits[${i}]`;
    const eo = obj(e, p);
    const [x0, y0, x1, y1] = nums(eo.rect, 4, `${p}.rect`);
    if (x0! >= x1! || y0! >= y1!) fail(`${p}.rect`, 'expected x0 < x1 and y0 < y1', null);
    return {
      id: str(eo.id, `${p}.id`),
      rect: [x0!, y0!, x1!, y1!] as const,
      to: str(eo.to, `${p}.to`),
      spawn: eo.spawn === undefined || eo.spawn === null ? null : str(eo.spawn, `${p}.spawn`),
      prompt: str(eo.prompt, `${p}.prompt`),
      edge: eo.edge === true,
      locked: eo.locked === undefined || eo.locked === null ? null : str(eo.locked, `${p}.locked`),
    };
  });
  const ids = new Set<string>();
  for (const e of exits) {
    if (ids.has(e.id)) fail(`exits.${e.id}`, 'duplicate id', null);
    ids.add(e.id);
  }
  const encounters: SceneEncounterZone[] = arr(o.encounters ?? [], 'encounters').map((z, i) => {
    const p = `encounters[${i}]`;
    const zo = obj(z, p);
    const polygon = arr(zo.polygon, `${p}.polygon`).map((pt, j) => {
      const [x, y] = nums(pt, 2, `${p}.polygon[${j}]`);
      return { x: x!, y: y! };
    });
    if (polygon.length < 3) fail(`${p}.polygon`, 'needs at least 3 points', null);
    return { id: str(zo.id, `${p}.id`), table: zo.table === null ? null : str(zo.table, `${p}.table`), polygon };
  });

  const data: BakedSceneData = {
    id: str(o.id, 'id'),
    title: str(o.title, 'title'),
    kind,
    image: str(o.image, 'image'),
    size: { w: w!, h: h! },
    projection: { ox: num(proj.ox, 'projection.ox'), oy: num(proj.oy, 'projection.oy') },
    unitsPerMetre: num(o.unitsPerMetre, 'unitsPerMetre'),
    world: { w: ww!, h: wh! },
    groundZ: num(o.groundZ, 'groundZ'),
    depthImage: str(depth.png_rg, 'depth.png_rg'),
    walk: { image: str(walk.image, 'walk.image'), cell: num(walk.cell, 'walk.cell') },
    floorImage: str(floor.image, 'floor.image'),
    lights,
    ambient: rgb(o.ambient, 'ambient'),
    npcs,
    spawn,
    exits,
    encounters,
  };
  if (data.walk.cell <= 0) fail('walk.cell', 'must be positive', null);
  if (!spawn.has('start') && !spawn.has('door')) fail('spawn', 'needs a "start" or "door" spawn', null);
  if (errors.length) throw new Error(`${file}:\n  ${errors.join('\n  ')}`);
  return data;
}

/** Where a scene starts when nothing else says: `start` (the town) or `door` (rooms). */
export function defaultSpawn(data: BakedSceneData): Vec3 {
  return data.spawn.get('start') ?? data.spawn.get('door')!;
}
