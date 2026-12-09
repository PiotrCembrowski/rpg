# The Ashen Vow

Pixel-art RPG. TypeScript + plain Canvas 2D, built with Vite, tested with Vitest. No game engine.

```bash
npm install
npm run dev        # http://localhost:5173
npm test           # unit tests
npm run lint
npm run typecheck
npm run build      # typecheck + production build into dist/
```

URL switches (dev and production):

- `?still` turns off ambient motion: title ash, candle flicker and glow, moonbeam dust,
  web "breath". OS "reduce motion" settings do the same. Use it to compare frames with
  `docs/reference/`.
- `?scene=<id>` starts directly in an exploration scene, e.g. `?scene=undercroft`.

Debug keys in exploration scenes: **F9** returns to the title screen, **F8** pauses updates
(rendering continues).

## Rendering rules

- Logical resolution **640×360** for the whole game. Scenes draw into a 640×360 back buffer
  at whole-pixel positions only. Sprites are never scaled by fractions or rotated.
- The buffer is copied to the visible canvas at the **largest whole-number scale that fits**
  the window in *device* pixels (1080p → 3×, 1440p → 4×). Smoothing is off. The rest is
  letterboxed in `#050505`. Options → Pixel scale can force 2×–6×. A forced scale that
  doesn't fit is clamped down to the largest one that does.
- The title and options screens were authored at 320×180. They render into their own
  320×180 buffer, which is copied at exactly 2× (nearest-neighbour). At 1080p they are still
  pixel-identical to `docs/reference/title_scene_1920x1080.png`.
- Text and menus are a DOM overlay laid exactly over the canvas, so menu items are real
  `<button>`s. The CSS variable `--gpx` is one game pixel. `--px` is the pixel a screen was
  authored in: 2 × `--gpx` on `.low-res` (title/options) screens.
- Fonts (Jacquard 24, Pixelify Sans) are self-hosted from `@fontsource/*`. No runtime
  request to Google Fonts.

## Layout

```
assets/                      art + data (file names in JSON are relative to the JSON's folder)
  sprites/heroes/            aldric/elira/malachai/garron.png, heroes_sheet.png, heroes.json
  ui/title_bg.png
  scenes/<id>/               one folder per exploration scene: scene.json + its PNGs
docs/reference/              reference renders for visual checks
src/
  engine/                    framework-free plumbing: integer scaling, display, input
                             (keys, held directions, gamepad), scenes, loop
  game/
    heroes/                  typed hero data from heroes.json; sprite anchor; 8-direction
                             idle/walk animation set with fallback to the single front frame
    exploration/             the exploration scene system (see below)
    save/, settings/         localStorage `ashenVow.save.v1` / `ashenVow.settings.v1`
    title/, ui/, scenes/     title backdrop, menus, Title and Options scenes
  test/pngGray.ts            tiny greyscale PNG decoder so tests can read the real masks
```

## Exploration scenes

`src/game/exploration/ExplorationScene.ts` runs any `assets/scenes/<id>/scene.json`.
Each frame it draws:

1. `layers.background`
2. props and the hero, sorted by `baseY` / feet y (`depth.ts`). The selection ring is drawn
   in the hero's slot, just before him.
3. `layers.foreground` (webs), always over the hero
4. ambient effects: candle flicker and glow, moonbeam dust, web breath (`ambient.ts`)
5. UI: keyboard hotspot outline and move marker. The examine box and location card are
   DOM, on top of everything.

- **Movement:** `walkMask` builds a nav grid of 4 px cells (`navGrid.ts`); a cell counts as
  walkable only if all its pixels are white. Clicks run A* (8 directions, no corner cutting),
  then the path is smoothed by line of sight (`pathfinding.ts`). A blocked or unreachable
  click walks to the nearest reachable point. Arrows, WASD and the stick move directly at
  60 px/s and slide along the mask's edges (`movement.ts`).
- **Light:** the hero is tinted by `lightMap` sampled at his feet: 0–255 maps to a ×0.55–1.1
  multiply, with tinted copies cached per level (`lightTint.ts`).
- **Hotspots:** hovering one shows the eye cursor; clicking walks to its `interactPoint`,
  faces it, and shows `examine`. Tab / Shift+Tab (gamepad LB/RB) cycle hotspots and
  Enter / E (gamepad A) examine. The box closes on a click, on movement, on Esc, or after 8 s.
- **Camera:** `camera.ts` follows the hero and clamps to the scene. A scene the size of the
  screen never scrolls.

### Adding a scene

1. Create `assets/scenes/<id>/` with the PNGs and a `scene.json`. The folder name must equal
   the JSON's `id`; it is picked up automatically, with no code changes.
2. In `scene.json` (see the Undercroft's for a full example):
   - `id`, `name`, `subtitle`: the location card
   - `logicalSize`: every layer must be exactly this size; larger than 640×360 scrolls
   - `layers`: `background`, `walkMask` (white = walkable feet position); optional
     `foreground` and `lightMap` (grey 0–255)
   - `props[]`: `{ id, sprite, x, y, baseY }`, cut-outs drawn at x,y, sorted by `baseY`
   - `player`: `{ hero, start {x,y}, facing }`; positions are feet points
   - `hotspots[]`: `{ id, polygon [[x,y]…], interactPoint [x,y], examine }`
   - `lights`: `candles[]`, `candleGlow {x,y,radius,color}`, `moonbeam {polygon,color}`;
     all optional
   - `exits[]`: `{ id, polygon, target, spawn?, facing? }`. Walking into `polygon` loads
     scene `target`.
   - `ui`: `selectionCircle {w,h,outer,inner}`, `moveMarker {color,ring}`
3. Check it with `npm run dev` and `?scene=<id>`. `parseScene.ts` reports any bad field
   with its path.

## Heroes

`assets/sprites/heroes/heroes.json` is the single source of truth. On load it is validated
into a `HeroDefinition`: `id, name, class, stats {hp, strength, defense, speed, faith},
faithAnchor, passives[]`. Stats are relative 1–10 ratings. A future balancing layer scales
hp/strength/defense/speed, while Faith feeds the resistance formulas directly. **Faith
replaces Magic**: the parser rejects any `magic` stat. Passives are stored as text only;
there is no combat system yet.

Sprites are anchored bottom-centre, with the feet on `feetRow` (60). Each hero has a
`directional` animation set (8 directions × idle/walk). Today it holds only the single front
frame (idle/S). `directionalAnimation()` falls back step by step: exact → same motion facing
S → idle in that direction → idle S. New frames added as sheet rows therefore show up
without changing any caller.

Only one hero walks in exploration scenes (`player.hero`, Aldric in the Undercroft). The full
party appears only in cutscenes.
