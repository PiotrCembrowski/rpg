import { loadImage } from '../../engine/assets';
import { resolveAssetPath } from '../assetPaths';
import { assetUrl } from '../assets';
import { CutsceneDirector } from '../cutscene/CutsceneDirector';
import { cutsceneSceneKey, getCutscene } from '../cutscene/cutscenes';
import type { Cutscene } from '../cutscene/cutsceneTypes';
import { ExplorationScene, spawnPointFor, type SpawnOverride } from '../exploration/ExplorationScene';
import type { HotspotAction, RoomEffect, RoomHost } from '../exploration/roomHost';
import { SCENES, loadScene, sceneKeyForPath, type LoadedScene } from '../exploration/sceneRegistry';
import { STORY_LOCATIONS, finalStage, npcsAfter, talkLineFor, type StoryLocation } from '../story/story';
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
import { Battle, type Outcome } from '../battle/battle';
import { BattleScreen } from '../battle/BattleScreen';
import { arenaImagePaths, makeArena } from '../battle/arena';
import { battleSprite, demoGroup, type ArtId } from '../battle/battleArt';
import { ENEMIES, heroBattleDef, type EnemyId } from '../battle/combatants';
import { ENCOUNTER_TABLES, EncounterTracker, pickGroup, type EncounterTable } from '../battle/encounters';
import type { HeroId } from '../heroes/heroTypes';
import { DEFEAT_HOTSPOT, DEFEAT_LOCATION, DEFEAT_TEXT, REST_TEXT } from '../story/ashford';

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

/** A house node or a story location (the chapel square). */
export function isLocation(id: string): boolean {
  return MANOR_GRAPH.has(id) || STORY_LOCATIONS.has(id);
}

/** Story locations whose scene has an exit into `node` (so its placeholder offers the way back). */
function storyLocationsInto(node: string): StoryLocation[] {
  return [...STORY_LOCATIONS.values()].filter((l) => {
    const key = sceneKeyForPath(l.scene);
    return key !== null && SCENES.get(key)!.data.exits.some((e) => e.target === node);
  });
}

/** Exits for a placeholder room: one per connection, plus the way back into any finished room that leads here. */
export function placeholderExits(graph: LocationGraph, node: string, into = exitsIntoNodes()): PlaceholderExit[] {
  const targets = graph.neighbours(node);
  for (const from of into.get(node) ?? []) if (graph.has(from) && !targets.includes(from)) targets.push(from);
  const exits = targets.map((to) => {
    const conn = graph.connection(node, to);
    const n = graph.node(to);
    const via = conn?.linkId && /^[A-F]\d*$/.test(conn.linkId) ? ` (${conn.linkId.replace(/\d+$/, '')})` : '';
    return { to, label: `${n.name}${via}` };
  });
  for (const l of storyLocationsInto(node)) exits.push({ to: l.id, label: l.name });
  return exits;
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
  /** While a cutscene plays nothing is saved; it saves once the player has control. */
  private holdSaves = false;
  private director: CutsceneDirector | null = null;
  /** Random encounters in the current scene (null where nothing walks). */
  private encounters: EncounterTracker | null = null;
  private fighting = false;
  private readonly images = new Map<string, Promise<HTMLImageElement>>();
  /** Debug / tests: random source for encounters and fights. */
  rng: () => number = Math.random;

  constructor(
    private readonly game: GameContext,
    readonly state: GameState,
    readonly graph: LocationGraph = MANOR_GRAPH,
  ) {
    state.subscribe(() => {
      if (!this.holdSaves) this.save();
    });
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

  /** The cutscene playing now, if any (for tests / debugging). */
  get cutscene(): CutsceneDirector | null {
    return this.director;
  }

  /** Build `node` and switch to it, spawning at the exit that leads back to `from`. */
  async enter(node: string, from: string | null, spawn?: SpawnOverride): Promise<void> {
    const story = STORY_LOCATIONS.get(node);
    if (story) return this.enterStory(story, from, spawn);
    const n = this.graph.node(node);
    const loaded = await this.buildRoom(n);
    const scene = new ExplorationScene(this.game, loaded.scene, {
      spawn: spawn ?? spawnPointFor(loaded.scene.data, from) ?? undefined,
      host: this.hostFor(n, loaded.scene),
      fadeIn: from !== null,
      placeholder: loaded.placeholder,
    });
    this.switchTo(node, scene);
  }

  private switchTo(node: string, scene: ExplorationScene): void {
    this.encounters = scene.data.encounters.length ? new EncounterTracker(scene.data.encounters, () => this.rng()) : null;
    this.debug?.destroy();
    this.director = null;
    this.holdSaves = false;
    this.current = { node, scene };
    this.game.scenes.switchTo(scene);
    this.state.arrive(node);
    if (this.debug) this.toggleDebug(true);
  }

  // ---- Story locations (the chapel square) --------------------------------

  /**
   * A place outside the house. On a first visit (its cutscene not done, and
   * not arriving through an exit) the cutscene plays; afterwards the cast
   * stays on their marks as NPCs until the party leaves with the hero.
   */
  private async enterStory(loc: StoryLocation, from: string | null, spawn?: SpawnOverride, message?: string): Promise<void> {
    const key = sceneKeyForPath(loc.scene);
    if (!key) throw new Error(`${loc.id}: scene "${loc.scene}" not found`);
    const cutscene = loc.cutscene ? getCutscene(loc.cutscene) : null;
    if (cutscene && cutsceneSceneKey(cutscene) !== key) throw new Error(`${loc.id}: cutscene ${cutscene.id} is for another scene`);
    const loaded = await loadScene(key);
    const playIntro = cutscene !== null && from === null && !spawn && !!loc.doneFlag && !this.state.hasFlag(loc.doneFlag);
    const hero = loaded.data.player.hero;
    const partyHere = cutscene !== null && !playIntro && !(loc.departedFlag && this.state.hasFlag(loc.departedFlag));
    let at = spawn ?? spawnPointFor(loaded.data, from) ?? undefined;
    // Loaded or teleported in after the cutscene: stand where it left the hero.
    if (cutscene && from === null && !spawn && !playIntro) {
      const p = finalStage(cutscene).get(hero);
      if (p?.visible) at = { at: p.pos, facing: p.facing };
    }
    const scene = new ExplorationScene(this.game, loaded, {
      spawn: at,
      host: this.storyHost(loc, cutscene),
      fadeIn: from !== null,
      npcs: partyHere ? npcsAfter(cutscene, hero) : [],
      cutscene: playIntro,
      message,
    });
    this.switchTo(loc.id, scene);
    if (playIntro) this.playCutscene(scene, cutscene);
  }

  private storyHost(loc: StoryLocation, cutscene: Cutscene | null): RoomHost {
    return {
      exitLock: (exit) => this.exitLock(loc.id, exit),
      leave: async (exit) => {
        if (exit.id === loc.departExit && loc.departedFlag) this.state.setFlag(loc.departedFlag);
        this.game.audio.stopLoops();
        await this.leave(loc.id, exit);
      },
      onKey: (e) => this.onKey(e),
      propTalk: (propId) => {
        const person = loc.people?.[propId];
        if (person) return person;
        return cutscene && loc.talkingProps && propId.startsWith(loc.talkingProps.prefix) ? talkLineFor(cutscene, loc.talkingProps.speaker) : null;
      },
      objectiveExit: () => this.state.activeQuests.find((q) => q.marker)?.marker ?? null,
      hotspotActions: (hot) => {
        const label = loc.rest?.[hot.id];
        if (!label) return [];
        const run = (): string => {
          this.state.healParty();
          return REST_TEXT[label] ?? 'The company rests.';
        };
        return [{ label, run }];
      },
      locationNote: () => (loc.rest ? 'Rest point' : null),
      walked: (at, distance) => {
        const table = this.encounters?.walk(at, distance);
        if (table) void this.startBattle(table);
      },
    };
  }

  // ---- Random encounters ----------------------------------------------------

  private image(path: string): Promise<HTMLImageElement> {
    let p = this.images.get(path);
    if (!p) this.images.set(path, (p = loadImage(assetUrl(path))));
    return p;
  }

  /** Hit points per hero for a new fight (missing from the save = full). */
  partyHp(): Partial<Record<HeroId, number>> {
    return Object.fromEntries(this.state.partyHp) as Partial<Record<HeroId, number>>;
  }

  /**
   * A fight starts where the hero stands: the map flashes, the battle screen
   * covers it, and afterwards the hero carries on from the same spot (or
   * wakes in the chapel if the company fell).
   */
  async startBattle(table: EncounterTable, group: readonly EnemyId[] = pickGroup(table, () => this.rng())): Promise<BattleScreen | null> {
    const scene = this.scene;
    if (!scene || this.fighting || scene.hasOverlay || scene.directed || scene.isLeaving) return null;
    this.fighting = true;
    scene.halt();
    try {
      const art: ArtId[] = [...HERO_IDS, 'aldric_strike', ...new Set(group)];
      const [arenaImages, sprites] = await Promise.all([
        Promise.all(arenaImagePaths(table.arena).map((p) => this.image(p))),
        Promise.all(art.map((id) => this.image(battleSprite(id).file))),
      ]);
      if (this.scene !== scene) return null;
      const battle = new Battle(group, this.partyHp(), () => this.rng());
      const screen = new BattleScreen(
        this.game,
        battle,
        {
          arena: makeArena(table.arena, arenaImages, this.game.ambientMotion),
          sprites: new Map(art.map((id, i) => [id, sprites[i]!])),
        },
        scene.snapshot(),
        openingLine(group),
        (outcome, hp) => void this.endBattle(scene, outcome, hp),
      );
      scene.openOverlay(screen);
      return screen;
    } finally {
      if (!scene.hasOverlay) this.fighting = false;
    }
  }

  private async endBattle(scene: ExplorationScene, outcome: Outcome, hp: Record<HeroId, number>): Promise<void> {
    this.fighting = false;
    this.game.audio.stopMusic(0.3);
    if (outcome === 'defeat') {
      this.state.healParty();
      const loc = STORY_LOCATIONS.get(DEFEAT_LOCATION)!;
      const key = sceneKeyForPath(loc.scene);
      const altar = key ? SCENES.get(key)?.data.hotspots.find((h) => h.id === DEFEAT_HOTSPOT) : undefined;
      await this.enterStory(loc, null, altar ? { at: altar.interactPoint, facing: 'N' } : undefined, DEFEAT_TEXT);
      return;
    }
    const max = Object.fromEntries(HERO_IDS.map((id) => [id, heroBattleDef(id).maxHp]));
    this.state.setPartyHp(hp, max);
    this.encounters?.calm();
    if (this.scene === scene) scene.closeOverlay();
  }

  /** Run a cutscene over the scene; at `control` the player takes over and the game saves. */
  private playCutscene(scene: ExplorationScene, c: Cutscene): void {
    this.holdSaves = true;
    const director = new CutsceneDirector(this.game, scene, c, {
      setFlag: (flag, value) => this.state.setFlag(flag, value),
      addQuest: (q) => this.state.addQuest(q),
      sfx: (id, o) => this.game.audio.sfx(id, o),
      music: (id, fade) => this.game.audio.playMusic(id, fade),
      control: () => {
        scene.release((id) => talkLineFor(c, id));
        if (this.director === director) this.director = null;
        this.holdSaves = false;
        this.save();
      },
    });
    this.director = director;
    scene.setDirector(director);
  }

  /** Debug: play the prologue again from the start (the choice can be made again). */
  async replayPrologue(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      for (const l of STORY_LOCATIONS.values()) {
        if (l.doneFlag) this.state.setFlag(l.doneFlag, false);
        if (l.departedFlag) this.state.setFlag(l.departedFlag, false);
      }
      await this.enter([...STORY_LOCATIONS.keys()][0]!, null);
    } finally {
      this.busy = false;
    }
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
    const lock = checkMove(this.graph, this.state, from, exit.target, exit.locked).text;
    if (lock) return lock;
    return isLocation(exit.target) ? null : 'This way is not built yet.';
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
    if (e.code === 'KeyM' && this.graph.has(this.state.node) && !this.director) {
      void this.openMap();
      return true;
    }
    if (e.code === DEBUG_PANEL_KEY) {
      this.toggleDebug(!this.debug);
      return true;
    }
    if (e.code === DEMO_BATTLE_KEY && import.meta.env.DEV) {
      void this.demoBattle();
      return true;
    }
    return false;
  }

  /** Debug: the handoff's demo fight in the graveyard (wraith, skeleton, ghoul, skeleton). */
  demoBattle(): Promise<BattleScreen | null> {
    return this.startBattle(ENCOUNTER_TABLES.graveyard!, demoGroup());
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
      replayPrologue: () => void this.replayPrologue(),
      reconsecrate: () => this.reconsecrate(),
      refresh: () => void this.refresh(),
    }, () => this.toggleDebug(false));
  }

  /** Debug: jump to any node (arrive at its first exit). */
  async teleport(node: string): Promise<void> {
    if (this.busy || !isLocation(node)) return;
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

  /** The fight on screen now, if any (tests / debugging). */
  get battleScreen(): BattleScreen | null {
    return this.fighting ? (this.scene?.currentOverlay as BattleScreen | null) : null;
  }

  save(): void {
    this.game.saves.save({ sceneId: this.state.node, party: HERO_IDS, world: this.state.toJSON() });
  }
}

/** Dev builds: start the demo fight wherever the hero stands. */
export const DEMO_BATTLE_KEY = 'F6';

/** "A Wraith drifts out of the dark!" / "The dead close in: two Skeletons and a Wraith!" */
export function openingLine(group: readonly EnemyId[]): string {
  if (group.length === 1) {
    const e = ENEMIES[group[0]!];
    return `A ${e.name} ${e.appears}!`;
  }
  const counts = new Map<EnemyId, number>();
  for (const id of group) counts.set(id, (counts.get(id) ?? 0) + 1);
  const words = ['', 'a', 'two', 'three', 'four'];
  const parts = [...counts].map(([id, n]) => (n === 1 ? `a ${ENEMIES[id].name}` : `${words[n] ?? n} ${ENEMIES[id].plural}`));
  const list = parts.length > 1 ? `${parts.slice(0, -1).join(', ')} and ${parts[parts.length - 1]}` : parts[0];
  return `The dead close in: ${list}!`;
}
