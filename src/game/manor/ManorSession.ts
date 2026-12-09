import { loadImage } from '../../engine/assets';
import { resolveAssetPath } from '../assetPaths';
import { assetUrl } from '../assets';
import { ExplorationScene, spawnPointFor, type SpawnOverride } from '../exploration/ExplorationScene';
import type { HotspotAction, RoomEffect, RoomHost } from '../exploration/roomHost';
import { SCENES, loadScene, sceneKeyForPath, type LoadedScene } from '../exploration/sceneRegistry';
import type { SceneExit, SceneHotspot } from '../exploration/sceneTypes';
import type { GameContext } from '../GameContext';
import { HERO_IDS } from '../heroes/heroTypes';
import { DEBUG_PANEL_KEY, DebugPanel } from './DebugPanel';
import { GameState, type GameStateData } from './GameState';
import type { LocationGraph } from './LocationGraph';
import { FLAGS, KEY_ITEMS, type KeyItemDef } from './lockConfig';
import { applyMove, checkMove, isRestPoint } from './locks';
import { MANOR, MANOR_DIR, MANOR_GRAPH, START_NODE } from './manor';
import type { Floor, ManorNode } from './manorTypes';
import { MapScreen } from './MapScreen';
import { buildPlaceholderScene, type PlaceholderExit } from './placeholderRoom';
import { ROOM_BEHAVIOURS, ballroomDancers, libraryGreenLight, warmChapel } from './roomEffects';

/** Finished scenes' exits that lead into each node (so placeholders can offer the way back). */
function exitsIntoNodes(): Map<string, Set<string>> {
  const into = new Map<string, Set<string>>();
  for (const { data } of SCENES.values()) {
    for (const e of data.exits) {
      const set = into.get(e.target) ?? new Set<string>();
      set.add(data.id);
      into.set(e.target, set);
    }
  }
  return into;
}

/** Exits for a placeholder room: one per connection, plus the way back into any finished room that leads here. */
export function placeholderExits(graph: LocationGraph, node: string, into = exitsIntoNodes()): PlaceholderExit[] {
  const targets = graph.neighbours(node);
  for (const from of into.get(node) ?? []) if (graph.has(from) && !targets.includes(from)) targets.push(from);
  return targets.map((to) => {
    const conn = graph.connection(node, to);
    const n = graph.node(to);
    const via = conn?.linkId && /^[A-F]\d*$/.test(conn.linkId) ? ` (${conn.linkId.replace(/\d+$/, '')})` : '';
    return { to, label: `${n.name}${via}` };
  });
}

/** Key items lying in a node that the player doesn't have yet. */
export function itemsHere(node: string, state: GameState, hotspot?: string): KeyItemDef[] {
  return KEY_ITEMS.filter((i) => i.node === node && !state.hasItem(i.id) && (hotspot === undefined || i.hotspot === hotspot));
}

/** Description plus any key items, for a placeholder's plinth. */
export function placeholderExamine(node: ManorNode, state: GameState): string | null {
  if (!node.description) return null;
  const items = itemsHere(node.id, state).filter((i) => !i.hotspot);
  return items.length ? `${node.description} Here: ${items.map((i) => i.name).join(', ')}.` : node.description;
}

/**
 * Runs Morlaine House: builds each room (finished scene or placeholder),
 * moves between them through exits, applies locks, keeps GameState and
 * autosaves it. One session per game started or loaded.
 */
export class ManorSession {
  /** The session being played (for the debug handle). */
  static active: ManorSession | null = null;

  private current: { node: string; scene: ExplorationScene } | null = null;
  private debug: DebugPanel | null = null;
  private maps: Promise<Map<Floor, HTMLImageElement>> | null = null;
  private busy = false;

  constructor(
    private readonly game: GameContext,
    readonly state: GameState,
    readonly graph: LocationGraph = MANOR_GRAPH,
  ) {
    state.subscribe(() => this.save());
    ManorSession.active = this;
  }

  static newGame(game: GameContext, node = START_NODE): ManorSession {
    return new ManorSession(game, new GameState({ node }));
  }

  static fromSave(game: GameContext, world: GameStateData): ManorSession {
    return new ManorSession(game, new GameState(world));
  }

  get scene(): ExplorationScene | null {
    return this.current?.scene ?? null;
  }

  /** Start (or resume) at the state's current node. */
  start(): Promise<void> {
    return this.enter(this.state.node, null);
  }

  /** Build `node` and switch to it, spawning at the exit that leads back to `from`. */
  async enter(node: string, from: string | null, spawn?: SpawnOverride): Promise<void> {
    const n = this.graph.node(node);
    const loaded = await this.buildRoom(n);
    const scene = new ExplorationScene(this.game, loaded.scene, {
      spawn: spawn ?? spawnPointFor(loaded.scene.data, from) ?? undefined,
      host: this.hostFor(n, loaded.scene),
      fadeIn: from !== null,
      placeholder: loaded.placeholder,
    });
    this.debug?.destroy();
    this.current = { node, scene };
    this.game.scenes.switchTo(scene);
    this.state.arrive(node);
    if (this.debug) this.toggleDebug(true);
  }

  private async buildRoom(n: ManorNode): Promise<{ scene: LoadedScene; placeholder: boolean }> {
    const key = n.scene ? sceneKeyForPath(n.scene) : null;
    if (n.scene && !key) console.warn(`${n.id}: scene "${n.scene}" not found; using a placeholder`);
    if (!key) {
      return { scene: buildPlaceholderScene(n, placeholderExits(this.graph, n.id), placeholderExamine(n, this.state)), placeholder: true };
    }
    let scene = await loadScene(key);
    if (n.id === ROOM_BEHAVIOURS.chapel.node && this.state.hasFlag(FLAGS.chapelReconsecrated)) scene = warmChapel(scene);
    return { scene, placeholder: false };
  }

  private effectsFor(n: ManorNode, scene: LoadedScene): RoomEffect[] {
    const motion = this.game.ambientMotion;
    if (n.id === ROOM_BEHAVIOURS.ballroom.node) return [ballroomDancers(this.state, motion)];
    if (n.id === ROOM_BEHAVIOURS.library.node) return [libraryGreenLight(scene, this.state, motion)];
    return [];
  }

  private hostFor(n: ManorNode, scene: LoadedScene): RoomHost {
    return {
      effects: this.effectsFor(n, scene),
      exitLock: (exit) => this.exitLock(n.id, exit),
      leave: (exit) => this.leave(n.id, exit),
      hotspotActions: (hot) => this.hotspotActions(n.id, hot),
      onKey: (e) => this.onKey(e),
      openMap: () => void this.openMap(),
      locationNote: () => (isRestPoint(n.id, this.state) ? 'Rest point' : null),
    };
  }

  exitLock(from: string, exit: SceneExit): string | null {
    if (!this.graph.has(exit.target)) return 'This way is not built yet.';
    return checkMove(this.graph, this.state, from, exit.target, exit.locked).text;
  }

  private async leave(from: string, exit: SceneExit): Promise<void> {
    applyMove(this.graph, this.state, from, exit.target, exit.locked);
    await this.enter(exit.target, from);
  }

  private hotspotActions(node: string, hot: SceneHotspot): HotspotAction[] {
    // Finished rooms: items tied to a hotspot. Placeholders: everything on the plinth.
    const items = hot.id === 'description' ? itemsHere(node, this.state).filter((i) => !i.hotspot) : itemsHere(node, this.state, hot.id);
    return items.map((item) => ({
      label: `Take ${item.name}`,
      run: () => {
        this.state.setItem(item.id);
        return `You take the ${item.name}.`;
      },
    }));
  }

  private onKey(e: KeyboardEvent): boolean {
    if (e.code === 'KeyM') {
      void this.openMap();
      return true;
    }
    if (e.code === DEBUG_PANEL_KEY) {
      this.toggleDebug(!this.debug);
      return true;
    }
    return false;
  }

  private loadMaps(): Promise<Map<Floor, HTMLImageElement>> {
    this.maps ??= Promise.all(
      (Object.entries(MANOR.maps) as Array<[Floor, string]>).map(
        async ([floor, path]) => [floor, await loadImage(assetUrl(resolveAssetPath(MANOR_DIR, path)))] as const,
      ),
    ).then((pairs) => new Map(pairs));
    return this.maps;
  }

  async openMap(): Promise<MapScreen | null> {
    const scene = this.scene;
    if (!scene || scene.hasOverlay) return null;
    const images = await this.loadMaps();
    if (this.scene !== scene) return null;
    const map = new MapScreen(this.game.display, this.graph, this.state, images, () => scene.closeOverlay());
    scene.openOverlay(map);
    return map;
  }

  toggleDebug(open: boolean): void {
    this.debug?.destroy();
    this.debug = null;
    const root = this.game.display.ui.querySelector<HTMLElement>('.exploration-scene');
    if (!open || !root) return;
    this.debug = new DebugPanel(root, this.graph, this.state, {
      teleport: (node) => void this.teleport(node),
      reconsecrate: () => this.reconsecrate(),
      refresh: () => void this.refresh(),
    }, () => this.toggleDebug(false));
  }

  /** Debug: jump to any node (arrive at its first exit). */
  async teleport(node: string): Promise<void> {
    if (this.busy || !this.graph.has(node)) return;
    this.busy = true;
    try {
      await this.enter(node, null);
    } finally {
      this.busy = false;
    }
  }

  /** Debug stand-in for Father Malachai's rite. */
  reconsecrate(): void {
    this.state.setFlag(FLAGS.chapelReconsecrated);
    if (this.current?.node === ROOM_BEHAVIOURS.chapel.node) void this.refresh();
  }

  /** Rebuild the current room where the hero stands. */
  async refresh(): Promise<void> {
    const cur = this.current;
    if (!cur) return;
    await this.enter(cur.node, null, { at: { ...cur.scene.heroPosition } });
  }

  save(): void {
    this.game.saves.save({ sceneId: this.state.node, party: HERO_IDS, world: this.state.toJSON() });
  }
}
