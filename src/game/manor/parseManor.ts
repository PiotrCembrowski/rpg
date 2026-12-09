import { FLOORS, NODE_KINDS, type Floor, type ManorData, type ManorNode, type MapRect, type NodeKind } from './manorTypes';

/** Validate manor.json. Throws with the path of the first problem. */
export function parseManorData(raw: unknown, file = 'manor.json'): ManorData {
  const r = obj(raw, file);
  const at = (p: string) => `${file}: ${p}`;
  const maps = obj(r.maps, at('maps'));
  const nodes = arr(r.nodes, at('nodes')).map((n, i) => parseNode(n, at(`nodes[${i}]`)));
  const ids = new Set<string>();
  for (const n of nodes) {
    if (ids.has(n.id)) fail(at('nodes'), `duplicate id "${n.id}"`);
    ids.add(n.id);
  }
  const endpoint = (v: unknown, path: string) => {
    const id = str(v, path);
    if (!ids.has(id)) fail(path, `unknown node "${id}"`);
    return id;
  };
  const edges = arr(r.edges, at('edges')).map((e, i) => {
    const o = obj(e, at(`edges[${i}]`));
    const p = at(`edges[${i}]`);
    return { a: endpoint(o.a, `${p}.a`), b: endpoint(o.b, `${p}.b`), kind: str(o.kind, `${p}.kind`), locked: optStr(o.locked, `${p}.locked`) };
  });
  const links = arr(r.links, at('links')).map((l, i) => {
    const o = obj(l, at(`links[${i}]`));
    const p = at(`links[${i}]`);
    return {
      id: str(o.id, `${p}.id`),
      a: endpoint(o.a, `${p}.a`),
      b: endpoint(o.b, `${p}.b`),
      kind: str(o.kind, `${p}.kind`),
      locked: optStr(o.locked, `${p}.locked`),
    };
  });
  const keyItems = arr(r.keyItems ?? [], at('keyItems')).map((k, i) => {
    const o = obj(k, at(`keyItems[${i}]`));
    const p = at(`keyItems[${i}]`);
    return {
      item: str(o.item, `${p}.item`),
      foundIn: str(o.foundIn, `${p}.foundIn`).split(',').map((s) => s.trim()),
      opens: str(o.opens, `${p}.opens`),
    };
  });
  return {
    id: str(r.id, at('id')),
    name: str(r.name, at('name')),
    rules: arr(r.rules ?? [], at('rules')).map((s, i) => str(s, at(`rules[${i}]`))),
    maps: Object.fromEntries(FLOORS.map((f) => [f, str(maps[f], at(`maps.${f}`))])) as Record<Floor, string>,
    nodes,
    edges,
    links,
    keyItems,
  };
}

function parseNode(raw: unknown, path: string): ManorNode {
  const n = obj(raw, path);
  return {
    id: str(n.id, `${path}.id`),
    name: str(n.name, `${path}.name`),
    floor: oneOf<Floor>(n.floor, FLOORS, `${path}.floor`),
    kind: oneOf<NodeKind>(n.kind, NODE_KINDS, `${path}.kind`),
    description: optStr(n.description, `${path}.description`),
    mapRect: n.mapRect === undefined ? null : rect(n.mapRect, `${path}.mapRect`),
    mapCenter: n.mapCenter === undefined ? null : pair(n.mapCenter, `${path}.mapCenter`),
    scene: optStr(n.scene, `${path}.scene`),
  };
}

function rect(v: unknown, path: string): MapRect {
  const a = arr(v, path);
  if (a.length !== 4) fail(path, 'must be [x0, y0, x1, y1]');
  const [x0, y0, x1, y1] = a.map((n, i) => num(n, `${path}[${i}]`)) as [number, number, number, number];
  if (x1 < x0 || y1 < y0) fail(path, 'x1/y1 must not be less than x0/y0');
  return { x0, y0, x1, y1 };
}

function pair(v: unknown, path: string): { x: number; y: number } {
  const a = arr(v, path);
  if (a.length !== 2) fail(path, 'must be [x, y]');
  return { x: num(a[0], `${path}[0]`), y: num(a[1], `${path}[1]`) };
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
function oneOf<T extends string>(v: unknown, options: readonly T[], path: string): T {
  if (typeof v !== 'string' || !(options as readonly string[]).includes(v)) fail(path, `must be one of ${options.join(', ')}`);
  return v as T;
}
function fail(path: string, message: string): never {
  throw new Error(`Invalid manor data at ${path}: ${message}`);
}
