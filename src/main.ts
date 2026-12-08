import '@fontsource/jacquard-24/400.css';
import '@fontsource/pixelify-sans/400.css';
import './styles.css';

import { Display } from './engine/display';
import { isFullscreen, setFullscreen } from './engine/fullscreen';
import { InputService } from './engine/input';
import { startLoop } from './engine/loop';
import { SceneManager } from './engine/scene';
import { loadGameAssets } from './game/assets';
import type { GameContext } from './game/GameContext';
import { HEROES_MANIFEST } from './game/heroes/heroes';
import { buildHeroSprites } from './game/heroes/heroSprites';
import { SaveService } from './game/save/SaveService';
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
    settings,
    version: __APP_VERSION__,
    ambientMotion,
    backdrop: new TitleBackdrop(assets, heroSprites, ambientMotion),
  };

  wireSettings(game);
  scenes.switchTo(new TitleScene(game));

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
    msg.textContent = 'The Ashen Vow failed to start. See the console for details.';
    stage.append(msg);
  }
});
