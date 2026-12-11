/**
 * Stand-in scenes for locations that have no art yet, built at runtime so the
 * whole house can be walked today: a dark floor of flat isometric tiles, one
 * exit per connection spread around the edges, and the location's description
 * on a plinth in the middle. Replace room by room by setting `scene` on the
 * node in manor.json.
 */
import { LOGICAL_HEIGHT, LOGICAL_WIDTH } from '../../engine/constants';
import { DEFAULT_SCENE_UI } from '../exploration/parseScene';
import type { LoadedScene } from '../exploration/sceneRegistry';
import type { Point, SceneData, SceneExit, SceneHotspot } from '../exploration/sceneTypes';
import { WalkMask } from '../exploration/walkMask';
import type { Floor, ManorNode } from './manorTypes';

export interface PlaceholderExit {
  readonly to: string;
  readonly label: string;
}

export type FloorStyle = 'marble' | 'wood' | 'stone' | 'grass';

const WOOD_ROOMS = new Set(['G2', 'G6', 'G7', 'G8', 'G9', 'G10', 'G19', 'G20']);
const STONE_ROOMS = new Set(['G13', 'G14', 'G15', 'G16', 'G17', 'G18']);

/** Floor material for a node: estate grass, basement stone, upstairs wood, ground floor by room. */
export function floorStyleFor(node: Pick<ManorNode, 'id' | 'floor'>): FloorStyle {
  const byFloor: Record<Floor, FloorStyle> = { estate: 'grass', basement: 'stone', upper: 'wood', ground: 'marble' };
  if (node.floor === 'ground') {
    if (WOOD_ROOMS.has(node.id)) return 'wood';
    if (STONE_ROOMS.has(node.id)) return 'stone';
  }
  return byFloor[node.floor];
}

const PALETTES: Record<FloorStyle, { a: string; b: string; seam: string; wall: string }> = {
  marble: { a: '#3E3B37', b: '#26231F', seam: '#1A1815', wall: '#221A1E' },
  wood: { a: '#3A2819', b: '#33231A', seam: '#1E140D', wall: '#1E1A17' },
  stone: { a: '#34322E', b: '#2C2A27', seam: '#191816', wall: '#1E1D1B' },
  grass: { a: '#1F281A', b: '#1C2418', seam: '#1F281A', wall: '#000000' },
};

/** Room geometry on the 32×16 isometric grid (same formula as the interior kit). */
export interface PlaceholderLayout {
  readonly nx: number;
  readonly ny: number;
  readonly ox: number;
  readonly oy: number;
  readonly wallHeight: number;
}

export function placeholderLayout(node: Pick<ManorNode, 'kind'>, exitCount: number): PlaceholderLayout {
  let nx = 10;
  let ny = 8;
  if (node.kind === 'corridor') {
    nx = exitCount > 8 ? 20 : 12;
    ny = 4;
  } else if (node.kind === 'outdoor') {
    nx = 12;
    ny = 10;
  }
  const wallHeight = node.kind === 'outdoor' ? 0 : 40;
  const floorH = (nx + ny) * 8;
  const ox = LOGICAL_WIDTH / 2 + 8 * (ny - nx);
  const oy = Math.round((LOGICAL_HEIGHT - floorH + wallHeight) / 2);
  return { nx, ny, ox, oy, wallHeight };
}

/** Grid → screen (z up). */
export function isoPoint(l: PlaceholderLayout, gx: number, gy: number, z = 0): Point {
  return { x: l.ox + (gx - gy) * 16, y: l.oy + (gx + gy) * 8 - z };
}

/** Screen → grid. */
function toGrid(l: PlaceholderLayout, x: number, y: number): { gx: number; gy: number } {
  const u = (x - l.ox) / 16;
  const v = (y - l.oy) / 8;
  return { gx: (u + v) / 2, gy: (v - u) / 2 };
}

interface EdgeSpot {
  /** Polygon corners in grid units. */
  readonly corners: ReadonlyArray<readonly [number, number]>;
  readonly spawn: readonly [number, number];
  /** Back walls get a doorway; front edges a threshold on the floor. */
  readonly wall: 'A' | 'B' | null;
  readonly u0: number;
  readonly u1: number;
}

const EXIT_DEPTH = 0.7;
const SPAWN_DEPTH = 1.4;

/**
 * Spread `count` exits evenly around the floor's four edges (clockwise from
 * the back-right wall), each `width` tiles wide and kept within one edge.
 */
export function exitSpots(l: PlaceholderLayout, count: number): EdgeSpot[] {
  const { nx, ny } = l;
  const lengths = [nx, ny, nx, ny];
  const total = 2 * (nx + ny);
  const width = Math.min(1.6, (0.8 * total) / Math.max(1, count));
  const spots: EdgeSpot[] = [];
  for (let k = 0; k < count; k++) {
    let s = ((k + 0.5) * total) / count;
    let edge = 0;
    while (edge < 3 && s >= lengths[edge]!) s -= lengths[edge++]!;
    const len = lengths[edge]!;
    const c = Math.max(width / 2 + 0.3, Math.min(len - width / 2 - 0.3, s));
    const a = c - width / 2;
    const b = c + width / 2;
    const d = EXIT_DEPTH;
    const sd = SPAWN_DEPTH;
    switch (edge) {
      case 0: // back-right wall (gy = 0), gx 0 → nx
        spots.push({ corners: [[a, 0], [b, 0], [b, d], [a, d]], spawn: [c, sd], wall: 'A', u0: a, u1: b });
        break;
      case 1: // front-right edge (gx = nx), gy 0 → ny
        spots.push({ corners: [[nx, a], [nx, b], [nx - d, b], [nx - d, a]], spawn: [nx - sd, c], wall: null, u0: a, u1: b });
        break;
      case 2: // front-left edge (gy = ny), gx nx → 0
        spots.push({ corners: [[nx - a, ny], [nx - b, ny], [nx - b, ny - d], [nx - a, ny - d]], spawn: [nx - c, ny - sd], wall: null, u0: a, u1: b });
        break;
      default: // back-left wall (gx = 0), gy ny → 0
        spots.push({ corners: [[0, ny - a], [0, ny - b], [d, ny - b], [d, ny - a]], spawn: [sd, ny - c], wall: 'B', u0: ny - b, u1: ny - a });
    }
  }
  return spots;
}

const PLINTH = 1;
const PLINTH_H = 14;

export interface PlaceholderPlan {
  readonly data: SceneData;
  readonly layout: PlaceholderLayout;
  readonly walkMask: WalkMask;
  readonly spots: readonly EdgeSpot[];
  readonly hasPlinth: boolean;
  readonly style: FloorStyle;
}

/** Everything but the pixels: scene data and walk mask (pure, testable). */
export function planPlaceholder(node: ManorNode, exits: readonly PlaceholderExit[], examine: string | null): PlaceholderPlan {
  const l = placeholderLayout(node, exits.length);
  const spots = exitSpots(l, exits.length);
  const pt = (gx: number, gy: number, z = 0) => {
    const p = isoPoint(l, gx, gy, z);
    return { x: Math.round(p.x), y: Math.round(p.y) };
  };
  const sceneExits: SceneExit[] = exits.map((e, i) => {
    const s = spots[i]!;
    return {
      id: `to_${e.to}`,
      target: e.to,
      polygon: s.corners.map(([gx, gy]) => pt(gx, gy)),
      spawn: pt(s.spawn[0], s.spawn[1]),
      label: e.label,
      locked: null,
    };
  });
  const cx = l.nx / 2;
  const cy = l.ny / 2;
  const p0 = { x: cx - PLINTH / 2, y: cy - PLINTH / 2 };
  const hotspots: SceneHotspot[] = examine
    ? [
        {
          id: 'description',
          polygon: [pt(p0.x, p0.y, PLINTH_H), pt(p0.x + PLINTH, p0.y, PLINTH_H), pt(p0.x + PLINTH, p0.y, 0), pt(p0.x + PLINTH, p0.y + PLINTH, 0), pt(p0.x, p0.y + PLINTH, 0), pt(p0.x, p0.y + PLINTH, PLINTH_H)],
          interactPoint: pt(cx + 0.2, cy + 1.2),
          examine,
        },
      ]
    : [];

  const walk = new Uint8Array(LOGICAL_WIDTH * LOGICAL_HEIGHT);
  const m = 0.25;
  for (let y = 0; y < LOGICAL_HEIGHT; y++) {
    for (let x = 0; x < LOGICAL_WIDTH; x++) {
      const { gx, gy } = toGrid(l, x + 0.5, y + 0.5);
      let ok = gx >= m && gy >= m && gx <= l.nx - m && gy <= l.ny - m;
      if (ok && examine) {
        const pad = 0.15;
        if (gx >= p0.x - pad && gx <= p0.x + PLINTH + pad && gy >= p0.y - pad && gy <= p0.y + PLINTH + pad) ok = false;
      }
      walk[y * LOGICAL_WIDTH + x] = ok ? 1 : 0;
    }
  }

  const data: SceneData = {
    id: node.id,
    name: node.name,
    subtitle: 'Morlaine House · No art yet',
    logicalSize: { w: LOGICAL_WIDTH, h: LOGICAL_HEIGHT },
    layers: { background: '(generated)', foreground: null, walkMask: '(generated)', lightMap: null },
    props: [],
    player: { hero: 'aldric', start: pt(cx, l.ny - SPAWN_DEPTH), facing: 'N' },
    hotspots,
    lights: { candles: [], embers: [], glows: [], moonbeam: null },
    exits: sceneExits,
    iso: { tileW: 32, tileH: 16, originX: l.ox, originY: l.oy, tilesX: l.nx, tilesY: l.ny, wallHeight: l.wallHeight },
    encounters: [],
    ui: DEFAULT_SCENE_UI,
  };
  return { data, layout: l, walkMask: new WalkMask(LOGICAL_WIDTH, LOGICAL_HEIGHT, walk), spots, hasPlinth: examine !== null, style: floorStyleFor(node) };
}

/** Uniform dim light for the hero tint in placeholder rooms. */
const PLACEHOLDER_LIGHT = 140;

/** Build the playable scene (paints the background on a canvas). */
export function buildPlaceholderScene(node: ManorNode, exits: readonly PlaceholderExit[], examine: string | null): LoadedScene {
  const plan = planPlaceholder(node, exits, examine);
  const light = new Uint8Array(LOGICAL_WIDTH * LOGICAL_HEIGHT).fill(PLACEHOLDER_LIGHT);
  return {
    data: plan.data,
    background: paintPlaceholder(plan),
    foreground: null,
    walkMask: plan.walkMask,
    lightMap: { width: LOGICAL_WIDTH, height: LOGICAL_HEIGHT, data: light },
    props: new Map(),
  };
}

function rgb(hex: string): [number, number, number] {
  return [parseInt(hex.slice(1, 3), 16), parseInt(hex.slice(3, 5), 16), parseInt(hex.slice(5, 7), 16)];
}

function paintPlaceholder(plan: PlaceholderPlan): HTMLCanvasElement {
  const l = plan.layout;
  const pal = PALETTES[plan.style];
  const [a, b, seam, wall] = [rgb(pal.a), rgb(pal.b), rgb(pal.seam), rgb(pal.wall)];
  const canvas = document.createElement('canvas');
  canvas.width = LOGICAL_WIDTH;
  canvas.height = LOGICAL_HEIGHT;
  const ctx = canvas.getContext('2d')!;
  const img = ctx.createImageData(LOGICAL_WIDTH, LOGICAL_HEIGHT);
  const px = img.data;
  const doorA = plan.spots.filter((s) => s.wall === 'A');
  const doorB = plan.spots.filter((s) => s.wall === 'B');
  const cx = l.nx / 2;
  const cy = l.ny / 2;
  const maxD = Math.hypot(cx, cy);
  for (let y = 0; y < LOGICAL_HEIGHT; y++) {
    for (let x = 0; x < LOGICAL_WIDTH; x++) {
      const i = (y * LOGICAL_WIDTH + x) * 4;
      let c: [number, number, number] = [5, 5, 5];
      const { gx, gy } = toGrid(l, x + 0.5, y + 0.5);
      if (gx >= 0 && gy >= 0 && gx < l.nx && gy < l.ny) {
        const odd = (Math.floor(gx) + Math.floor(gy)) % 2 === 1;
        const onSeam = plan.style !== 'grass' && (gx % 1 < 0.06 || gy % 1 < 0.06);
        c = onSeam ? seam : odd ? b : a;
        if (plan.style === 'grass' && ((x * 7 + y * 13) % 11 === 0)) c = seam.map((v) => v + 8) as [number, number, number];
        // Dark room: fade toward the edges in four dithered steps.
        const d = Math.hypot(gx - cx, gy - cy) / maxD;
        const bayer = BAYER4[(y % 4) * 4 + (x % 4)]! / 16;
        const k = 1 - Math.floor(Math.min(1, d * 0.9) * 4 + bayer) * 0.12;
        c = c.map((v) => Math.round(v * k)) as [number, number, number];
      } else if (l.wallHeight > 0) {
        for (const [wallId, f, doors, len] of [['A', 0.82, doorA, l.nx], ['B', 1, doorB, l.ny]] as const) {
          const u = wallId === 'A' ? (x + 0.5 - l.ox) / 16 : -(x + 0.5 - l.ox) / 16;
          const z = l.oy + u * 8 - (y + 0.5);
          if (u < 0 || u > len || z < 0 || z > l.wallHeight) continue;
          const door = doors.some((s) => u >= s.u0 && u <= s.u1 && z < 30);
          const frame = doors.some((s) => u >= s.u0 - 0.12 && u <= s.u1 + 0.12 && z < 32);
          const base = door ? [12, 10, 9] : frame ? [58, 46, 30] : wall;
          const trim = z > l.wallHeight - 3 || z < 2;
          c = base.map((v) => Math.round(v * f * (trim && !door ? 0.7 : 1))) as [number, number, number];
        }
      }
      px[i] = c[0];
      px[i + 1] = c[1];
      px[i + 2] = c[2];
      px[i + 3] = 255;
    }
  }
  ctx.putImageData(img, 0, 0);

  // Thresholds for exits on the open edges: a lighter strip on the floor.
  ctx.fillStyle = plan.style === 'grass' ? '#3A3024' : '#4A4032';
  for (const s of plan.spots) {
    if (s.wall) continue;
    const pts = s.corners.map(([gx, gy]) => isoPoint(l, gx, gy));
    ctx.beginPath();
    pts.forEach((p, i) => (i ? ctx.lineTo(Math.round(p.x), Math.round(p.y)) : ctx.moveTo(Math.round(p.x), Math.round(p.y))));
    ctx.closePath();
    ctx.fill();
  }

  if (plan.hasPlinth) {
    // A plain stone plinth: top, left and right faces.
    const x0 = cx - PLINTH / 2;
    const y0 = cy - PLINTH / 2;
    const P = (gx: number, gy: number, z: number) => isoPoint(l, gx, gy, z);
    const face = (pts: Point[], color: string) => {
      ctx.fillStyle = color;
      ctx.beginPath();
      pts.forEach((p, i) => (i ? ctx.lineTo(Math.round(p.x), Math.round(p.y)) : ctx.moveTo(Math.round(p.x), Math.round(p.y))));
      ctx.closePath();
      ctx.fill();
    };
    const x1 = x0 + PLINTH;
    const y1 = y0 + PLINTH;
    face([P(x0, y1, 0), P(x1, y1, 0), P(x1, y1, PLINTH_H), P(x0, y1, PLINTH_H)], '#4A463F');
    face([P(x1, y0, 0), P(x1, y1, 0), P(x1, y1, PLINTH_H), P(x1, y0, PLINTH_H)], '#34312C');
    face([P(x0, y0, PLINTH_H), P(x1, y0, PLINTH_H), P(x1, y1, PLINTH_H), P(x0, y1, PLINTH_H)], '#66615A');
    const top = P(cx, cy, PLINTH_H);
    ctx.fillStyle = '#C9A961';
    ctx.fillRect(Math.round(top.x), Math.round(top.y) - 1, 1, 1);
  }
  return canvas;
}

const BAYER4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
