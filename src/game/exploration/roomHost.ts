import type { InputAction, PadCycle } from '../../engine/input';
import type { TalkLine } from './actors';
import type { Point, SceneExit, SceneHotspot } from './sceneTypes';

/** A button under an examine text, e.g. "Take Gate key". */
export interface HotspotAction {
  readonly label: string;
  /** Do it; returns the text to show afterwards (or null to close the box). */
  run(): string | null;
}

/** Scene-specific visual behaviour (ballroom bob, library pulse…). */
export interface RoomEffect {
  update?(dt: number): void;
  /** Extra offset for a prop this frame (e.g. a dancer bobbing). */
  propOffset?(propId: string): Point | null;
  /** Drawn straight after the background, under props and the hero. */
  renderBackground?(ctx: CanvasRenderingContext2D): void;
  /** Multiplier for the light level at a point (hero tint). */
  lightScale?(x: number, y: number): number;
}

/** A full-screen layer over a scene (the map). The scene pauses beneath it. */
export interface Overlay {
  update(dt: number): void;
  render(ctx: CanvasRenderingContext2D): void;
  onAction(action: InputAction): void;
  onKey?(e: KeyboardEvent): boolean;
  onCycle?(dir: PadCycle): void;
  destroy(): void;
}

/**
 * Drives a scene from outside (a cutscene): while one is set, the player has
 * no control, the director moves the actors, and draws over the world.
 */
export interface Director {
  /** Called once the scene's DOM exists, with the scene's root element. */
  mount(root: HTMLElement): void;
  update(dt: number): void;
  /** Drawn over the world, in screen space, before the exit fade. */
  render(ctx: CanvasRenderingContext2D): void;
  onAction(action: InputAction): void;
  onKey?(e: KeyboardEvent): boolean;
  /** Left button pressed / released anywhere over the scene. */
  onPointer?(down: boolean): void;
  destroy(): void;
}

/**
 * What an exploration scene asks of the game around it. The manor session
 * implements it; a scene without a host (the Undercroft) just switches to the
 * exit's target scene.
 */
export interface RoomHost {
  /** Lock text when the exit can't be used now, else null. */
  exitLock(exit: SceneExit): string | null;
  /** Called after the fade-out: load the next room and switch to it. Rejects on failure. */
  leave(exit: SceneExit): Promise<void>;
  /** Extra buttons for a hotspot's examine box. */
  hotspotActions?(hotspot: SceneHotspot): HotspotAction[];
  readonly effects?: readonly RoomEffect[];
  /** Raw key hook (map, debug panel). */
  onKey?(e: KeyboardEvent): boolean;
  /** Open the map (the Map button and the M key). */
  openMap?(): void;
  /** Extra line for the location card, e.g. "Rest point". */
  locationNote?(): string | null;
  /** What a prop says when clicked (the chapel square's townsfolk), or null if it isn't talkable. */
  propTalk?(propId: string): TalkLine | null;
  /** Exit that carries the current quest's objective marker. */
  objectiveExit?(): string | null;
  /** The hero walked `distance` px and stands at `at` (random encounters roll here). */
  walked?(at: Point, distance: number): void;
}
