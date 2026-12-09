import type { GameState } from './GameState';
import type { LocationGraph } from './LocationGraph';
import { FLOORS, type Floor, type MapRect } from './manorTypes';
import type { Point } from '../exploration/sceneTypes';

export const MAP_TAB_LABELS: Readonly<Record<Floor, string>> = {
  estate: 'Estate',
  ground: 'Ground',
  upper: 'Upper',
  basement: 'Basement',
};

export interface MapRoom {
  readonly id: string;
  readonly name: string;
  readonly rect: MapRect;
  readonly center: Point | null;
  readonly visited: boolean;
  readonly current: boolean;
}

/** Rooms drawn on one floor's map, largest first (so nested rooms are drawn after their surroundings). */
export function mapRooms(graph: LocationGraph, state: GameState, floor: Floor): MapRoom[] {
  return graph.nodes
    .filter((n) => n.floor === floor && n.mapRect)
    .map((n) => ({
      id: n.id,
      name: n.name,
      rect: n.mapRect!,
      center: n.mapCenter,
      visited: state.visited.has(n.id),
      current: state.node === n.id,
    }))
    .sort((a, b) => area(b.rect) - area(a.rect));
}

function area(r: MapRect): number {
  return (r.x1 - r.x0 + 1) * (r.y1 - r.y0 + 1);
}

export function rectContains(r: MapRect, p: Point): boolean {
  return p.x >= r.x0 && p.x <= r.x1 && p.y >= r.y0 && p.y <= r.y1;
}

/** The visited room under a point (the smallest, if rooms nest), or null. */
export function visitedRoomAt(rooms: readonly MapRoom[], p: Point): MapRoom | null {
  for (let i = rooms.length - 1; i >= 0; i--) {
    const r = rooms[i]!;
    if (rectContains(r.rect, p)) return r.visited ? r : null;
  }
  return null;
}

/** Map letter for a link (A, B1/B2 → B, … F); null for links that have none. */
export function linkLetter(id: string): string | null {
  const m = /^([A-F])\d*$/.exec(id);
  return m ? m[1]! : null;
}

export interface MapLinkMark {
  readonly id: string;
  readonly letter: string;
  readonly at: Point;
}

/**
 * Letters for links A–F on a floor, at the top-right corner inside each end's
 * room. A link is discovered once used; ordinary stairs and doors also once
 * either end has been visited (secret passages only when used).
 */
export function mapLinkMarks(graph: LocationGraph, state: GameState, floor: Floor): MapLinkMark[] {
  const perRoom = new Map<string, Array<{ id: string; letter: string }>>();
  for (const link of graph.links) {
    const letter = linkLetter(link.id);
    if (!letter) continue;
    const discovered = state.usedLinks.has(link.id) || (link.kind !== 'secret' && (state.visited.has(link.a) || state.visited.has(link.b)));
    if (!discovered) continue;
    for (const end of [link.a, link.b]) {
      const n = graph.node(end);
      if (n.floor !== floor || !n.mapRect) continue;
      const list = perRoom.get(end) ?? [];
      if (!list.some((l) => l.letter === letter)) list.push({ id: link.id, letter });
      perRoom.set(end, list);
    }
  }
  const marks: MapLinkMark[] = [];
  for (const [room, list] of perRoom) {
    const r = graph.node(room).mapRect!;
    list.forEach((l, i) => marks.push({ ...l, at: { x: r.x1 - 5 - i * 6, y: r.y0 + 2 } }));
  }
  return marks;
}

export const MAP_FLOORS = FLOORS;
