import type { Display } from '../engine/display';
import type { InputService } from '../engine/input';
import type { SceneManager } from '../engine/scene';
import type { GameAssets } from './assets';
import type { AudioService } from './audio/AudioService';
import type { HeroSprite } from './heroes/heroSprites';
import type { HeroId } from './heroes/heroTypes';
import type { SaveService } from './save/SaveService';
import type { SettingsService } from './settings/SettingsService';
import type { TitleBackdrop } from './title/TitleBackdrop';

/** Shared services handed to every scene. */
export interface GameContext {
  readonly display: Display;
  readonly input: InputService;
  readonly scenes: SceneManager;
  readonly assets: GameAssets;
  readonly heroSprites: ReadonlyMap<HeroId, HeroSprite>;
  readonly saves: SaveService;
  /** Sound effects and music (silent when the files don't exist yet). */
  readonly audio: AudioService;
  readonly settings: SettingsService;
  readonly version: string;
  /** Background + heroes + ambient motion shared by the menu scenes. */
  readonly backdrop: TitleBackdrop;
  /** False when the player prefers reduced motion (or `?still` is in the URL). */
  readonly ambientMotion: boolean;
}
