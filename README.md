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
- `?node=<id>` starts a new Morlaine House game in that location, e.g. `?node=G18`.
- `?scene=<folder>` starts directly in an exploration scene, outside the house's state,
  e.g. `?scene=undercroft` (the Undercroft is only reachable this way now).

Keys in exploration scenes: **M** opens the map. Debug: **F7** opens the house debug panel,
**F9** returns to the title screen, **F8** pauses updates (rendering continues).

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
  scenes/<folder>/           one folder per exploration scene: scene.json + its PNGs
  manor/                     manor.json (the house graph) and maps/<floor>.png
docs/reference/              reference renders for visual checks
tools/interior-kit/          Python generator for the manor interiors (see its README),
                             plus lights.py, which writes the flicker data into scene.json
src/
  engine/                    framework-free plumbing: integer scaling, display, input
                             (keys, held directions, gamepad), scenes, loop
  game/
    heroes/                  typed hero data from heroes.json; sprite anchor; 8-direction
                             idle/walk animation set with fallback to the single front frame
    exploration/             the exploration scene system (see below)
    manor/                   Morlaine House: graph, game state, locks, placeholder rooms,
                             room behaviours, map screen, debug panel (see below)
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
3. props with `foreground: true` (chandeliers, arches), then `layers.foreground` (webs),
   always over the hero
4. ambient effects: candle flicker and glow, fireplace embers, moonbeam dust, web breath
   (`ambient.ts`). Flame pixels move with their prop and are hidden with it.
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
  Enter / E (gamepad A) examine. The box closes on a click, on movement, on Esc, or after 8 s
  (a box with buttons, like "Take", stays until it is used or dismissed).
- **Depth:** a prop covers the hero when its `baseY` is greater than his feet y. Props at
  least 96 px wide (the Foyer's U-shaped staircase) use the front edge of their walk-mask
  footprint in the hero's column instead, so he isn't hidden standing between its arms.
- **Exits:** walking into an exit polygon, or clicking it, fades to black (0.3 s) and loads
  its target. The hero appears at the destination's exit that leads back to where he came
  from, else at the first exit's spawn point. A `locked` exit shows its text in the examine
  box and stays shut until its condition is met. Exit labels show on hover and Tab.
- **Camera:** `camera.ts` follows the hero and clamps to the scene. A scene the size of the
  screen never scrolls.

### Adding a scene

1. Create `assets/scenes/<folder>/` with the PNGs and a `scene.json`. It is picked up
   automatically, with no code changes, under its folder name. (A Morlaine House room's
   `id` is its node id; see below.)
2. In `scene.json` (see the Undercroft's for a full example):
   - `id`, `name`, `subtitle`: the location card
   - `logicalSize`: every layer must be exactly this size; larger than 640×360 scrolls
   - `layers`: `background`, `walkMask` (white = walkable feet position); optional
     `foreground` and `lightMap` (grey 0–255)
   - `props[]`: `{ id, sprite, x, y, baseY, foreground? }`, cut-outs drawn at x,y, sorted
     by `baseY`; `foreground: true` is always drawn over actors
   - `player` (optional): `{ hero, start {x,y}, facing }`; positions are feet points.
     Without a start the hero appears at an exit's spawn point.
   - `hotspots[]`: `{ id, polygon [[x,y]…], interactPoint [x,y], examine }`
   - `lights`: `candles[]` (flame pixels), `embers[]`, `glows[] {x,y,radius,color}`,
     `candleGlow` (one glow, older format), `moonbeam {polygon,color}`; all optional
   - `exits[]`: `{ id, polygon, to, spawnPoint, label?, locked?, facing? }` (`target` and
     `spawn` are accepted too). `to` is a scene folder, or a node id inside the house.
   - `iso` (optional): the generator's grid metadata, kept for tools
   - `ui` (optional): `selectionCircle {w,h,outer,inner}`, `moveMarker {color,ring}`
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

## Morlaine House

New Game starts at the estate gate (E1). The house is `assets/manor/manor.json`: 59 nodes on
four floors (estate, ground, upper, basement), the edges between them, links A–F and other
named doors, and key items. Each node also has `mapRect`/`mapCenter` in its floor's map image.
`src/game/manor/`:

- `LocationGraph.ts`: neighbours, shortest routes, connections (edges and links are two-way,
  except the one-way minstrels' drop U1 → G5).
- `GameState.ts`: current node, time of day (day, dusk, night, midnight), flags, inventory,
  visited rooms and used links. It autosaves into `ashenVow.save.v1` (`world`) on every
  change, so New Game asks before replacing a save.
- `lockConfig.ts`: **the one place for lock rules.** `LOCK_TEXTS` maps every lock text in
  manor.json and the scene files to a condition (a flag, items, time of day, "opens from
  one side", one-way). `ITEM_LOCKS` adds the key-item locks from manor.json's key item
  table. `KEY_ITEMS` says where each item lies, and `REST_POINTS` lists the rest points.
  Puzzles aren't implemented: each puzzle flag has a TODO, and the debug panel sets it.
  A test fails if a lock text has no condition.
- `locks.ts`: evaluates the locks on a move and records "opened from this side" doors.
- `placeholderRoom.ts`: a generated room for every node without art: dark iso floor in the
  floor type's colour, the name as a centred card, one labelled exit per connection spread
  around the walls, and the description on a plinth (the only hotspot, with "Take" buttons
  for key items lying there).
- `roomEffects.ts`: the ballroom dancers bob at midnight, the library's green light pulses
  until the organ is solved, and the chapel's red light turns warm once reconsecrated.
- `MapScreen.ts` (**M** or the Map button): Estate / Ground / Upper / Basement tabs
  (←/→, Tab, 1–4, LB/RB). Unvisited rooms are veiled, the current room pulses in gold, and
  hovering a visited room shows its name. Link letters appear once found; secret ones only
  once used.
- `DebugPanel.ts` (**F7**): teleport (with the route), time of day, flags, items,
  Reconsecrate, Visit all.
- `ManorSession.ts`: ties it together and builds each room.

### Adding a finished room

1. Generate it with `tools/interior-kit` and drop the folder into `assets/scenes/<folder>/`.
   Set the scene.json `id` to the node id (e.g. `G3`), and every exit's `to` to a node id.
   Lock texts go in an exit's `locked` and must be listed in `LOCK_TEXTS`.
2. Write the flicker data: `cd tools/interior-kit && python3 lights.py <room>
   ../../assets/scenes/<folder>/scene.json`. This adds only the `lights` key.
3. Set `"scene": "scenes/<folder>/scene.json"` on the node in `assets/manor/manor.json`.

The placeholder for that node is then replaced, and `npm test` checks that the scene
resolves, its id matches the node, its exits lead to real nodes, and its spawn and interact
points are walkable.

