import type { ManorData, ManorLink, ManorNode } from './manorTypes';

/** One way of getting from `from` to `to`, from an edge or a link. */
export interface Connection {
  readonly from: string;
  readonly to: string;
  /** door, path, stairs, secret, trapdoor, tunnel, one-way… */
  readonly kind: string;
  /** Link id (A, B1, C, front_door…) or null for an ordinary edge. */
  readonly linkId: string | null;
  /** Lock text from manor.json, or null. */
  readonly locked: string | null;
}

/** Link kinds that can only be taken from `a` to `b`. */
const ONE_WAY_KINDS = new Set(['one-way']);

/**
 * The house as a graph: neighbours, routes between rooms, and the
 * connections that locks hang on. Lock state and visits live in GameState.
 */
export class LocationGraph {
  private readonly byId: ReadonlyMap<string, ManorNode>;
  private readonly out = new Map<string, Connection[]>();

  constructor(readonly data: ManorData) {
    this.byId = new Map(data.nodes.map((n) => [n.id, n]));
    for (const n of data.nodes) this.out.set(n.id, []);
    const add = (c: Connection) => {
      const list = this.out.get(c.from)!;
      if (!list.some((x) => x.to === c.to && x.linkId === c.linkId)) list.push(c);
    };
    for (const e of data.edges) {
      add({ from: e.a, to: e.b, kind: e.kind, linkId: null, locked: e.locked });
      add({ from: e.b, to: e.a, kind: e.kind, linkId: null, locked: e.locked });
    }
    for (const l of data.links) {
      add({ from: l.a, to: l.b, kind: l.kind, linkId: l.id, locked: l.locked });
      if (!ONE_WAY_KINDS.has(l.kind)) add({ from: l.b, to: l.a, kind: l.kind, linkId: l.id, locked: l.locked });
    }
  }

  get nodes(): readonly ManorNode[] {
    return this.data.nodes;
  }

  get links(): readonly ManorLink[] {
    return this.data.links;
  }

  has(id: string): boolean {
    return this.byId.has(id);
  }

  node(id: string): ManorNode {
    const n = this.byId.get(id);
    if (!n) throw new Error(`Unknown location "${id}"`);
    return n;
  }

  /** Connections leaving `id` (one-way links only from their start). */
  connectionsFrom(id: string): readonly Connection[] {
    return this.out.get(id) ?? [];
  }

  /** Nodes you can go to from `id`, without duplicates, in data order. */
  neighbours(id: string): string[] {
    return [...new Set(this.connectionsFrom(id).map((c) => c.to))];
  }

  /** The connection from `from` to `to` (an edge if there is one, else a link). */
  connection(from: string, to: string): Connection | null {
    const all = this.connectionsFrom(from).filter((c) => c.to === to);
    return all.find((c) => c.linkId === null) ?? all[0] ?? null;
  }

  /**
   * Shortest route (fewest moves) as a list of node ids from `from` to `to`
   * inclusive, or null. `passable` can rule out locked connections.
   */
  findRoute(from: string, to: string, passable: (c: Connection) => boolean = () => true): string[] | null {
    if (!this.has(from) || !this.has(to)) return null;
    const prev = new Map<string, string | null>([[from, null]]);
    const queue = [from];
    while (queue.length) {
      const cur = queue.shift()!;
      if (cur === to) break;
      for (const c of this.connectionsFrom(cur)) {
        if (prev.has(c.to) || !passable(c)) continue;
        prev.set(c.to, cur);
        queue.push(c.to);
      }
    }
    if (!prev.has(to)) return null;
    const route: string[] = [];
    for (let n: string | null = to; n !== null; n = prev.get(n) ?? null) route.unshift(n);
    return route;
  }

  /** Every node reachable from `from`. */
  reachableFrom(from: string, passable?: (c: Connection) => boolean): Set<string> {
    const seen = new Set([from]);
    const queue = [from];
    while (queue.length) {
      for (const c of this.connectionsFrom(queue.shift()!)) {
        if (seen.has(c.to) || (passable && !passable(c))) continue;
        seen.add(c.to);
        queue.push(c.to);
      }
    }
    return seen;
  }
}
