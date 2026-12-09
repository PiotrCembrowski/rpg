import { SCENES, sceneKeyForPath } from '../exploration/sceneRegistry';
import { HEROES_MANIFEST } from '../heroes/heroes';
import { HERO_IDS } from '../heroes/heroTypes';
import type { Cutscene } from './cutsceneTypes';
import { checkCutsceneScene, parseCutscene } from './parseCutscene';

/** Every assets/cutscenes/<id>.json, bundled at build time. */
const CUTSCENE_FILES = import.meta.glob<unknown>('../../../assets/cutscenes/*.json', { eager: true, import: 'default' });
/** Each scene folder's stage_marks.json (named feet points for cutscenes). */
const STAGE_MARK_FILES = import.meta.glob<unknown>('../../../assets/scenes/*/stage_marks.json', { eager: true, import: 'default' });

function stageMarksFor(scenePath: string): unknown {
  const folder = /^scenes\/([^/]+)\/scene\.json$/.exec(scenePath)?.[1];
  if (!folder) return undefined;
  const hit = Object.entries(STAGE_MARK_FILES).find(([p]) => p.endsWith(`/scenes/${folder}/stage_marks.json`));
  return hit?.[1];
}

/** Parse and cross-check one cutscene file (throws with the path of the first problem). */
export function loadCutsceneData(raw: unknown, file: string): Cutscene {
  const scenePath = typeof raw === 'object' && raw !== null ? (raw as { scene?: unknown }).scene : undefined;
  const c = parseCutscene(raw, file, {
    heroIds: HERO_IDS,
    spriteSize: HEROES_MANIFEST.spriteSize,
    stageMarks: typeof scenePath === 'string' ? stageMarksFor(scenePath) : undefined,
  });
  const key = sceneKeyForPath(c.scene);
  if (!key) throw new Error(`Invalid cutscene: ${file}: scene: "${c.scene}" is not a bundled scene`);
  const errors = checkCutsceneScene(c, SCENES.get(key)!.data);
  if (errors.length) throw new Error(`Invalid cutscene: ${errors.join('; ')}`);
  return c;
}

/**
 * All cutscenes by id. Parsed when this module loads, so a broken script
 * stops the game at start-up (and fails the tests) instead of mid-scene.
 */
export const CUTSCENES: ReadonlyMap<string, Cutscene> = new Map(
  Object.entries(CUTSCENE_FILES).map(([path, raw]) => {
    const file = path.replace(/^(\.\.\/)+/, '');
    const c = loadCutsceneData(raw, file);
    const expected = /([^/]+)\.json$/.exec(path)![1];
    if (c.id !== expected) throw new Error(`Invalid cutscene: ${file}: id "${c.id}" must match the file name`);
    return [c.id, c];
  }),
);

export function getCutscene(id: string): Cutscene {
  const c = CUTSCENES.get(id);
  if (!c) throw new Error(`Unknown cutscene "${id}"`);
  return c;
}

/** Scene key (folder) a cutscene runs in. */
export function cutsceneSceneKey(c: Cutscene): string {
  return sceneKeyForPath(c.scene)!;
}
