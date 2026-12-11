import '@fontsource/jacquard-24/400.css';
import '@fontsource/pixelify-sans/400.css';
import '@fontsource/pixelify-sans/700.css';
import './styles.css';

import { Display } from './engine/display';
import { isFullscreen, setFullscreen } from './engine/fullscreen';
import { InputService } from './engine/input';
import { startLoop } from './engine/loop';
import { SceneManager } from './engine/scene';
import { loadGameAssets } from './game/assets';
import { AudioService } from './game/audio/AudioService';
import type { GameContext } from './game/GameContext';
import { HEROES_MANIFEST } from './game/heroes/heroes';
import { buildHeroSprites } from './game/heroes/heroSprites';
import { SaveService } from './game/save/SaveService';
import { ExplorationScene } from './game/exploration/ExplorationScene';
import { SCENES } from './game/exploration/sceneRegistry';
import { ManorSession, isLocation } from './game/manor/ManorSession';
import { TitleScene } from './game/scenes/TitleScene';
import { SettingsService } from './game/settings/SettingsService';
import { TitleBackdrop } from './game/title/TitleBackdrop';

async function boot(): Promise<void> {
  const stage = document.getElementById('stage');
  if (!stage) throw new Error('#stage missing');

  const settings = new SettingsService();
  const display = new Display(stage);
  display.setScaleSetting(settings.get().pixelScale);

  const input = new InputService();
  input.attach();
  const scenes = new SceneManager();
  input.setHandler((a) => scenes.dispatch(a));
  input.setKeyHandler((e) => scenes.dispatchKey(e));
  input.setCycleHandler((d) => scenes.dispatchCycle(d));

  const params = new URLSearchParams(location.search);
  const ambientMotion =
    !params.has('still') && !window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  const [assets] = await Promise.all([
    loadGameAssets(),
    // Don't flash fallback fonts on the title (give up after 2 s).
    Promise.race([document.fonts.ready, new Promise((r) => setTimeout(r, 2000))]),
  ]);
  const heroSprites = buildHeroSprites(HEROES_MANIFEST);

  const game: GameContext = {
    display,
    input,
    scenes,
    assets,
    heroSprites,
    saves: new SaveService(),
    audio: new AudioService(),
    settings,
    version: __APP_VERSION__,
    ambientMotion,
    backdrop: new TitleBackdrop(assets, heroSprites, ambientMotion),
  };

  wireSettings(game);

  // `?node=<id>` starts a new game in that location (a house node, or
  // chapel_square, which plays the prologue); `?scene=<key>` opens a scene
  // on its own (e.g. undercroft). Handy for art checks.
  const nodeParam = params.get('node');
  const sceneParam = params.get('scene');
  // `?battle=demo` (dev builds) starts a new game and opens the handoff's demo fight.
  if (import.meta.env.DEV && params.get('battle') === 'demo') {
    const session = ManorSession.newGame(game, nodeParam && isLocation(nodeParam) ? nodeParam : undefined);
    await session.start();
    await session.demoBattle();
  } else if (nodeParam && isLocation(nodeParam)) await ManorSession.newGame(game, nodeParam).start();
  else if (sceneParam && SCENES.has(sceneParam)) scenes.switchTo(await ExplorationScene.create(game, sceneParam));
  else scenes.switchTo(new TitleScene(game));

  if (import.meta.env.DEV) {
    // Debug handle for browser-driven checks; not in production builds.
    (window as unknown as { __ashenVow?: unknown }).__ashenVow = {
      game,
      get manor() {
        return ManorSession.active;
      },
    };
  }

  startLoop((dt) => {
    input.pollGamepads();
    const scene = scenes.current;
    if (!scene) return;
    scene.update(dt);
    scene.render(display.ctx);
    display.present();
  });
}

function wireSettings({ settings, display }: GameContext): void {
  settings.subscribe((s) => display.setScaleSetting(s.pixelScale));

  // Keep the stored preference in step when the player leaves fullscreen
  // with the browser's own controls.
  document.addEventListener('fullscreenchange', () => {
    const on = isFullscreen();
    if (settings.get().fullscreen !== on) settings.update({ fullscreen: on });
  });

  // Browsers only allow fullscreen from a user gesture, so a saved "on" is
  // applied at the first click / key press.
  if (settings.get().fullscreen) {
    const apply = () => {
      window.removeEventListener('pointerdown', apply);
      window.removeEventListener('keydown', apply);
      if (settings.get().fullscreen) void setFullscreen(true);
    };
    window.addEventListener('pointerdown', apply);
    window.addEventListener('keydown', apply);
  }
}

boot().catch((err: unknown) => {
  console.error(err);
  const stage = document.getElementById('stage');
  if (stage) {
    const msg = document.createElement('p');
    msg.className = 'boot-error';
    msg.textContent = 'The Light and Dark failed to start. See the console for details.';
    stage.append(msg);
  }
});
