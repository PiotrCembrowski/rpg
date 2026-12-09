import { describe, expect, it } from 'vitest';
import sceneJson from '../../../assets/scenes/undercroft/scene.json';
import { parseSceneData } from './parseScene';

const clone = () => JSON.parse(JSON.stringify(sceneJson)) as Record<string, unknown>;

describe('parseSceneData', () => {
  const scene = parseSceneData(sceneJson);

  it('reads the Undercroft', () => {
    expect(scene.id).toBe('undercroft');
    expect(scene.logicalSize).toEqual({ w: 640, h: 360 });
    expect(scene.player).toEqual({ hero: 'aldric', start: { x: 430, y: 292 }, facing: 'S' });
    expect(scene.props.map((p) => [p.id, p.baseY])).toEqual([['statue', 292], ['altar', 188]]);
    expect(scene.lights.candles).toHaveLength(5);
    expect(scene.exits).toEqual([]);
  });

  it('keeps the examine texts exactly', () => {
    expect(Object.fromEntries(scene.hotspots.map((h) => [h.id, h.examine]))).toEqual({
      statue: 'A bronze saint, wound tight in old silk. Someone has scratched its face away, and the marks are still bright.',
      altar: 'Candles, freshly lit. Someone still comes down here, to pray or to leave offerings.',
      cocoons: 'Something the size of a man hangs in the silk. It is not moving.',
      chasm: 'The light finds no bottom. Cold air breathes up from below.',
    });
  });

  it('converts [x, y] pairs to points', () => {
    expect(scene.hotspots[0]!.interactPoint).toEqual({ x: 276, y: 306 });
    expect(scene.hotspots[0]!.polygon[0]).toEqual({ x: 200, y: 147 });
  });

  it('accepts exits for future scenes', () => {
    const raw = clone();
    raw.exits = [{ id: 'stairs', polygon: [[0, 0], [10, 0], [10, 10]], target: 'ashford', spawn: [5, 5], facing: 'N' }];
    expect(parseSceneData(raw).exits[0]).toMatchObject({ target: 'ashford', spawn: { x: 5, y: 5 }, facing: 'N' });
  });

  it('rejects bad data with a path', () => {
    const a = clone();
    (a.player as Record<string, unknown>).hero = 'merlin';
    expect(() => parseSceneData(a)).toThrow(/player\.hero/);
    const b = clone();
    (b.hotspots as Array<Record<string, unknown>>)[1]!.polygon = [[0, 0], [1, 1]];
    expect(() => parseSceneData(b)).toThrow(/hotspots\[1\]\.polygon/);
    const c = clone();
    (c.ui as { moveMarker: Record<string, unknown> }).moveMarker.color = 'gold';
    expect(() => parseSceneData(c)).toThrow(/colour/);
  });
});
