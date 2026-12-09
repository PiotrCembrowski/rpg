import { describe, expect, it } from 'vitest';
import { SCENES, sceneKeyForPath } from '../exploration/sceneRegistry';
import { MemoryStorage } from '../storage';
import { SaveService } from '../save/SaveService';
import { GameState, parseGameState, timeAtLeast } from './GameState';
import { LocationGraph } from './LocationGraph';
import { FLAGS, ITEM_LOCKS, KEY_ITEMS, LOCK_TEXTS, REST_POINTS } from './lockConfig';
import { applyMove, checkMove, conditionForText, isRestPoint, locksOnMove, unmappedLockTexts } from './locks';
import { MANOR, MANOR_GRAPH, START_NODE } from './manor';
import { parseManorData } from './parseManor';

const graph = MANOR_GRAPH;
const fresh = (node = START_NODE) => new GameState({ node });

describe('manor.json → LocationGraph', () => {
  it('loads all 59 locations on four floors', () => {
    expect(MANOR.nodes).toHaveLength(59);
    expect(new Set(MANOR.nodes.map((n) => n.floor))).toEqual(new Set(['estate', 'ground', 'upper', 'basement']));
    expect(graph.has(START_NODE)).toBe(true);
    expect(graph.node(START_NODE).floor).toBe('estate');
  });

  it('every node can be reached from the start (locks aside)', () => {
    expect(graph.reachableFrom(START_NODE).size).toBe(59);
  });

  it('edges and links are two-way, except the one-way drop', () => {
    expect(graph.neighbours('G1')).toEqual(expect.arrayContaining(['hall', 'E3', 'U_landing']));
    expect(graph.neighbours('U_landing')).toContain('G1');
    expect(graph.neighbours('U1')).toContain('G5');
    expect(graph.neighbours('G5')).not.toContain('U1');
    expect(graph.connection('U1', 'G5')).toMatchObject({ linkId: 'minstrels_drop', kind: 'one-way' });
    expect(graph.connection('G5', 'U1')).toBeNull();
  });

  it('links carry their id and lock text; connection() prefers plain edges', () => {
    expect(graph.connection('G7', 'B7')).toMatchObject({ linkId: 'C', kind: 'secret', locked: 'Play the maze score on the Music Room organ' });
    expect(graph.connection('B7', 'G7')).toMatchObject({ linkId: 'C' });
    expect(graph.connection('E3', 'G1')).toMatchObject({ linkId: 'front_door', locked: 'Opens only after dusk' });
    for (const n of graph.nodes) for (const c of graph.connectionsFrom(n.id)) expect(graph.has(c.to)).toBe(true);
  });

  it('finds shortest routes and respects a passable filter', () => {
    const route = graph.findRoute('E1', 'G18')!;
    expect(route[0]).toBe('E1');
    expect(route.at(-1)).toBe('G18');
    for (let i = 1; i < route.length; i++) expect(graph.neighbours(route[i - 1]!)).toContain(route[i]);
    expect(graph.findRoute('G5', 'G5')).toEqual(['G5']);
    expect(graph.findRoute('E1', 'nowhere')).toBeNull();
    // With secret passages ruled out, B7 is still reachable the long way round.
    const noSecrets = graph.findRoute('G7', 'B7', (c) => c.kind !== 'secret')!;
    expect(noSecrets.length).toBeGreaterThan(2);
  });

  it('rejects bad data', () => {
    const node = { id: 'X', name: 'X', floor: 'ground', kind: 'room' };
    const maps = { estate: 'e.png', ground: 'g.png', upper: 'u.png', basement: 'b.png' };
    const mk = (nodes: unknown[], edges: unknown[] = []) => parseManorData({ id: 'test', name: 'Test', maps, nodes, edges, links: [], keyItems: [] });
    expect(() => mk([node, node])).toThrow(/duplicate id "X"/);
    expect(() => mk([node], [{ a: 'X', b: 'Y', kind: 'door' }])).toThrow(/unknown node "Y"/);
    expect(new LocationGraph(mk([node])).neighbours('X')).toEqual([]);
  });

  it('every node with a scene points at a bundled scene whose id is the node id', () => {
    const finished = MANOR.nodes.filter((n) => n.scene);
    expect(finished.map((n) => n.id).sort()).toEqual(['G1', 'G11', 'G18', 'G5', 'G7', 'U2']);
    for (const n of finished) {
      const key = sceneKeyForPath(n.scene!);
      expect(key, n.id).not.toBeNull();
      const data = SCENES.get(key!)!.data;
      expect(data.id).toBe(n.id);
      for (const e of data.exits) expect(graph.has(e.target), `${n.id} → ${e.target}`).toBe(true);
    }
  });

  it('map coordinates exist for every node', () => {
    for (const n of MANOR.nodes) {
      expect(n.mapRect, n.id).not.toBeNull();
      expect(n.mapCenter, n.id).not.toBeNull();
    }
  });
});

describe('lock evaluation', () => {
  it('maps every lock text in manor.json and the scene files to a condition', () => {
    const texts = [
      ...MANOR.edges.map((e) => e.locked),
      ...MANOR.links.map((l) => l.locked),
      ...[...SCENES.values()].flatMap((s) => s.data.exits.map((e) => e.locked)),
    ].filter((t): t is string => !!t);
    expect(texts.length).toBeGreaterThan(5);
    expect(unmappedLockTexts(texts)).toEqual([]);
    expect(conditionForText('Some new lock')).toBeNull();
    expect(unmappedLockTexts(['Some new lock'])).toEqual(['Some new lock']);
    expect(Object.keys(LOCK_TEXTS)).toContain('Reconsecrate the chapel (Father Malachai)');
  });

  it('the front door opens after dusk', () => {
    const s = fresh('E3');
    expect(checkMove(graph, s, 'E3', 'G1')).toEqual({ open: false, text: 'Opens only after dusk' });
    s.setTime('dusk');
    expect(checkMove(graph, s, 'E3', 'G1').open).toBe(true);
    s.setTime('midnight');
    expect(checkMove(graph, s, 'E3', 'G1').open).toBe(true);
    expect(timeAtLeast('night', 'dusk')).toBe(true);
    expect(timeAtLeast('day', 'dusk')).toBe(false);
  });

  it('flag locks: library secret stair, chapel crypt, act 2', () => {
    const s = fresh('G7');
    expect(checkMove(graph, s, 'G7', 'B7')).toEqual({ open: false, text: 'Play the maze score on the Music Room organ' });
    s.setFlag(FLAGS.organSolved);
    expect(checkMove(graph, s, 'G7', 'B7').open).toBe(true);

    expect(checkMove(graph, s, 'G18', 'B9', 'Reconsecrate the chapel (Father Malachai)')).toEqual({
      open: false,
      text: 'Reconsecrate the chapel (Father Malachai)',
    });
    // Exit text and graph text map to the same condition: one lock, not two.
    expect(locksOnMove(graph, 'G18', 'B9', 'Reconsecrate the chapel (Father Malachai)')).toHaveLength(1);
    s.setFlag(FLAGS.chapelReconsecrated);
    expect(checkMove(graph, s, 'G18', 'B9').open).toBe(true);

    expect(checkMove(graph, s, 'G16', 'B_corridor').text).toBe('Barred until act 2');
  });

  it('"opened from one side" locks open from that side and then stay open', () => {
    const s = fresh('G15');
    expect(checkMove(graph, s, 'G15', 'B2')).toEqual({ open: false, text: 'Bolted from below' });
    expect(checkMove(graph, s, 'B2', 'G15').open).toBe(true);
    applyMove(graph, s, 'B2', 'G15');
    expect(s.hasFlag(FLAGS.trapdoorUnbolted)).toBe(true);
    expect(s.usedLinks.has('E')).toBe(true);
    expect(checkMove(graph, s, 'G15', 'B2').open).toBe(true);

    expect(checkMove(graph, s, 'E5', 'B9').open).toBe(false);
    applyMove(graph, s, 'B9', 'E5');
    expect(checkMove(graph, s, 'E5', 'B9').open).toBe(true);
  });

  it('the minstrels drop works only downwards', () => {
    const s = fresh('U1');
    expect(checkMove(graph, s, 'U1', 'G5').open).toBe(true);
  });

  it('key-item locks need the item (all three pieces for the Sanctum)', () => {
    const s = fresh();
    expect(checkMove(graph, s, 'E1', 'E2').open).toBe(false);
    expect(checkMove(graph, s, 'E2', 'E1').open).toBe(false);
    s.setItem('gate_key');
    expect(checkMove(graph, s, 'E1', 'E2').open).toBe(true);

    expect(checkMove(graph, s, 'hall', 'G3').open).toBe(false);
    s.setItem('brass_key');
    expect(checkMove(graph, s, 'hall', 'G3').open).toBe(true);

    const into = graph.neighbours('B10')[0]!;
    s.setItem('sanctum_piece_locket');
    s.setItem('sanctum_piece_nursery');
    expect(checkMove(graph, s, into, 'B10').open).toBe(false);
    s.setItem('sanctum_piece_crypt');
    expect(checkMove(graph, s, into, 'B10').open).toBe(true);
  });

  it('config tables point at real nodes', () => {
    for (const l of ITEM_LOCKS) for (const id of 'node' in l ? [l.node] : [l.a, l.b]) expect(graph.has(id), id).toBe(true);
    for (const k of KEY_ITEMS) expect(graph.has(k.node), k.id).toBe(true);
    for (const r of REST_POINTS) expect(graph.has(r.node)).toBe(true);
  });

  it('rest points: servants hall always, chapel once reconsecrated', () => {
    const s = fresh();
    expect(isRestPoint('G16', s)).toBe(true);
    expect(isRestPoint('G18', s)).toBe(false);
    s.setFlag(FLAGS.chapelReconsecrated);
    expect(isRestPoint('G18', s)).toBe(true);
    expect(isRestPoint('G1', s)).toBe(false);
  });
});

describe('GameState persistence', () => {
  it('records visits, notifies listeners and round-trips through JSON', () => {
    const s = fresh();
    let changes = 0;
    s.subscribe(() => changes++);
    s.arrive('E2');
    s.arrive('E3');
    s.setFlag('organ_solved');
    s.setFlag('organ_solved'); // no change
    s.setItem('gate_key');
    s.setTime('night');
    s.useLink('A');
    expect(changes).toBe(6);
    const json = JSON.parse(JSON.stringify(s.toJSON())) as unknown;
    const back = new GameState(parseGameState(json)!);
    expect(back.toJSON()).toEqual(s.toJSON());
    expect([...back.visited].sort()).toEqual(['E2', 'E3']);
    expect(back.node).toBe('E3');
    expect(back.timeOfDay).toBe('night');
  });

  it('rejects malformed saved state', () => {
    expect(parseGameState(null)).toBeNull();
    expect(parseGameState({ node: 'E1', timeOfDay: 'teatime' })).toBeNull();
    expect(parseGameState({ node: '', timeOfDay: 'day' })).toBeNull();
  });

  it('survives the save system (visited rooms, flags, items, time)', () => {
    const storage = new MemoryStorage();
    const s = fresh();
    for (const n of ['E1', 'E2', 'E3', 'G1', 'hall', 'G18']) s.arrive(n);
    s.setFlag(FLAGS.chapelReconsecrated);
    s.setItem('brass_key');
    new SaveService(storage).save({ sceneId: s.node, party: ['aldric'], world: s.toJSON() });
    const loaded = new SaveService(storage).load()!;
    expect(loaded.world).toEqual(s.toJSON());
    expect(new GameState(loaded.world!).visited.size).toBe(6);

    // A save with a broken world is treated as corrupt, not half-loaded.
    storage.setItem('ashenVow.save.v1', JSON.stringify({ ...JSON.parse(storage.getItem('ashenVow.save.v1')!), world: { node: 3 } }));
    expect(new SaveService(storage).hasSave()).toBe(false);
  });
});
