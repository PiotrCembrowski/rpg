# The Light and Dark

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
- `?node=<id>` starts a new game in that location, e.g. `?node=G18`. `?node=chapel_square`
  plays the prologue.
- `?scene=<folder>` starts directly in an exploration scene, outside the house's state,
  e.g. `?scene=undercroft` (the Undercroft is only reachable this way now).

Keys in exploration scenes: **M** opens the map. Debug: **F7** opens the house debug panel,
**F9** returns to the title screen, **F8** pauses updates (rendering continues), **F6** opens the
demo battle (the handoff's graveyard fight; dev builds, also `?battle=demo`).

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
  battle/arena/              formation.json (slots), graveyard_bg.png, graveyard_fog.png, vignette.png (640×360)
  battle/sprites/            128×128 battle sprites (anchor 64,124) + sprites.json (lights, boxes, shadows)
  battle/portraits/          24×24 portrait crops for the turn bar and the party cards
  battle/stages/             forest, lakeshore, outskirts: five 320×180 parallax layers each (drawn at 2×)
  ui/title_bg.png
  scenes/<folder>/           one folder per exploration scene: scene.json + its PNGs
  manor/                     manor.json (the house graph) and maps/<floor>.png
  cutscenes/<id>.json        cutscene scripts (data only; see "Cutscenes")
  audio/                     sound effects and music by id (empty for now: see "Audio")
docs/reference/              reference renders for visual checks (battle/: the battle handoff's targets)
tools/interior-kit/          Python generator for the manor interiors (see its README),
                             plus lights.py, which writes the flicker data into scene.json,
                             and ashford.py, Ashford's seven building interiors
tools/town-kit/              town.py + townkit.py: the Ashford town map (scrolling, 1504×832)
tools/battle-art/            the battle handoff's sprite generator (engine.py, sprites.py, compose.py)
                             for new poses and enemies: 128×128, anchor (64,124); never run by the game
tools/battle-kit/            stages.py: the three layered battle stages (assets/battle/stages/<stage>/)
src/
  engine/                    framework-free plumbing: integer scaling, display, input
                             (keys, held directions, gamepad), scenes, loop
  game/
    heroes/                  typed hero data from heroes.json; sprite anchor; 8-direction
                             idle/walk animation set with fallback to the single front frame
    exploration/             the exploration scene system (see below)
    manor/                   Morlaine House: graph, game state, locks, placeholder rooms,
                             room behaviours, map screen, debug panel (see below)
    story/                   places outside the house (Ashford: chapel square, town,
                             buildings and their people), New Game
    battle/                  random encounters, battle rules and the battle screen
    cutscene/                cutscene validation, player and director (see "Cutscenes")
    dialogue/                dialogue box: wrapping, typewriter, view
    audio/                   AudioService: sfx and crossfaded music by id
    save/, settings/         localStorage `ashenVow.save.v1` / `ashenVow.settings.v1`
    title/, ui/, scenes/     title backdrop, menus, Title and Options scenes
  test/pngGray.ts            tiny greyscale PNG decoder so tests can read the real masks
  test/fontMetrics.ts        WOFF advance widths, so tests can wrap text like the browser
```

## Exploration scenes

`src/game/exploration/ExplorationScene.ts` runs any `assets/scenes/<id>/scene.json`.
Each frame it draws:

1. `layers.background`, then props with `floor: true` (steps, a dais), under every actor
2. props, the hero and any other actors (NPCs, the cutscene cast), sorted by `baseY` /
   feet y (`depth.ts`). Actors get the same light tint as the hero. The selection ring is
   drawn in the hero's slot, just before him.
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
- **People:** NPCs (`actors.ts`) block a small ellipse (14×6 px) around their feet in the walk
  mask. Clicking one (their opaque pixels) walks the hero to a spot beside them, never on
  top of them, and opens the dialogue box with their line. Props can talk too when the
  location says so (the chapel square's townsfolk).
- **Objective marker:** the exit named by the active quest's `marker` gets a small gold
  arrow over it.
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
   - `props[]`: `{ id, sprite, x, y, baseY, foreground?, floor? }`, cut-outs drawn at x,y,
     sorted by `baseY`; `foreground: true` is always drawn over actors, `floor: true`
     always under them (something people stand on)
   - `player` (optional): `{ hero, start {x,y}, facing }`; positions are feet points.
     Without a start the hero appears at an exit's spawn point.
   - `hotspots[]`: `{ id, polygon [[x,y]…], interactPoint [x,y], examine }`
   - `lights`: `candles[]` (flame pixels), `embers[]`, `glows[] {x,y,radius,color}`,
     `candleGlow` (one glow, older format), `moonbeam {polygon,color}`; all optional
   - `exits[]`: `{ id, polygon, to, spawnPoint, label?, locked?, facing? }` (`target` and
     `spawn` are accepted too). `to` is a scene folder, or a node id inside the house.
   - `stage_marks.json` (optional, next to scene.json): named feet points for cutscenes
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

Only one hero walks in exploration scenes (`player.hero`, Aldric). The rest of the party
appears in cutscenes, and stands in the chapel square as NPCs until Aldric takes the road.

## Morlaine House

New Game starts with the prologue in Ashford (below); the east road out of the chapel
square leads to the estate gate (E1). The house is `assets/manor/manor.json`: 59 nodes on
four floors (estate, ground, upper, basement), the edges between them, links A–F and other
named doors, and key items. Each node also has `mapRect`/`mapCenter` in its floor's map image.
`src/game/manor/`:

- `LocationGraph.ts`: neighbours, shortest routes, connections (edges and links are two-way,
  except the one-way minstrels' drop U1 → G5).
- `GameState.ts`: current node, time of day (day, dusk, night, midnight), flags (on/off, or
  holding a word like `aldric_resolve: "duty"`), quests, inventory, visited rooms and used
  links. It autosaves into `ashenVow.save.v1` (`world`) on every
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
  Reconsecrate, Visit all, Replay prologue.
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


## The prologue: Ashford chapel square

`src/game/story/story.ts` lists places outside the house graph. Today there is one:
`chapel_square` (`assets/scenes/chapel_square/`). `ManorSession` treats it like a node.

- **New Game** enters the square with no spawn point, so `prologue_chapel` plays: black,
  three bell tolls, the caption, fade in, the conversation with its three-way choice
  (`aldric_resolve` = `bold` / `doubt` / `duty`), the spotlight on the open grave, Aldric's
  vow, the title card, the "New quest" toast for **The Light and Dark**, then control.
  The game saves once control is handed over, never during the cutscene.
- **After the cutscene** Elira, Garron and Malachai stand on their marks and can be talked
  to, the townsfolk say their line, and the chapel door, open grave and cart can be
  examined. The chapel door leads into Ashford Chapel and the west lane into the town (see
  below). The east road (`road_to_manor`, with the quest marker) leads to E1. Taking it sets `party_left_ashford`: from then on the
  companions are gone from the square and only Aldric walks. E1 has an exit back.
- **Loading** a save made after the prologue goes straight to the saved location; the
  prologue plays only while `prologue_done` is unset. Debug: F7 → **Replay prologue**
  clears `prologue_done` and `party_left_ashford` and plays it again.

## Ashford: the town and its buildings

`src/game/story/ashford.ts` adds the town and every building on it as story locations:

| location | scene | inside |
| --- | --- | --- |
| `ashford_town` | `scenes/ashford_town/` (1504×832, scrolls) | the town map, with woods, two lakes, the creek and graveyard |
| `ashford_town_hall` | Ashford Town Hall | Reeve Harlan Voss, Edwy the clerk |
| `ashford_cobb_house` | The Cobb House | Mother Cobb, Pip |
| `ashford_hollin_house` | The Hollin House | Oswin Hollin |
| `ashford_merchant` | Tamsin's Goods | Tamsin |
| `ashford_inn` | The Lantern Inn | Bram, Fen, Ysolde, a hooded stranger. **Rest** on the stairs |
| `ashford_hut` | Old Mag's Hut | Old Mag (she says how to beat ghosts) |
| `ashford_chapel` | Ashford Chapel | Hobb the sexton. **Pray** at the altar |

- Each building's door on the town map leads in; the front edge of each room leads back out.
  The chapel's front leads to the chapel square, its side door to the town.
- People are props named `npc_<who>`; `people` in `ashford.ts` gives each one's line.
- `rest` names hotspots with a rest button (**Rest**, **Pray**); it heals the whole company.
- The town's west and north roads are shut (`ashford_ford_flooded`, `ashford_north_road`,
  TODO). Its east road leads to E1, like the square's, and also counts as the company leaving.

### Random encounters

Nothing is shown on the map: fights start out of nowhere, as in Pokémon. `scene.json` may
list `encounters`: polygons with a table id, first match wins, and `table: null` marks safe
ground. The town lists the lamplit streets and the park as safe, then the water (`water`:
the drowned), the graveyard (`graveyard`), the woods (`forest`) and, last, the whole map
(`outskirts`). Skeletons and wraiths are the forest, graveyard and outskirts tables; ghouls
dig only in the graveyard.

`battle/encounters.ts`: every 16 px walked rolls the zone's rate (forest and water 6 %, the
graveyard 7 %, outskirts 3.5 %). After arriving somewhere, and after each fight, the first
160 px are always quiet.

### Battles

The battle screen follows the battle handoff (`docs/reference/battle/`: the command and
strike frames it is checked against). The world is drawn straight onto the 640×360 back
buffer at an integer scale with nearest-neighbour; every sprite position is a whole pixel and
nothing is rotated, scaled or blurred. Everything is in `battle/`:

- **Layers** (`BattleScreen.render`), back to front: the arena; pools of light on the ground;
  contact shadows (an inner `shadowWidth × 7` ellipse over an outer `(w + 12) × 11`) and the
  active hero's dotted gold ring; afterimages; the fighters, sorted by feet y then x, each
  drawn at slot − anchor; sprite glows; effects; `graveyard_fog.png`; `vignette.png`; the
  screen flash. Shake moves all of that by whole pixels; the interface never shakes.
- **Light** (`fx/lighting.ts`): glows, ground pools, the impact flash and Malachai's column
  are added light dithered with a 4×4 Bayer matrix (the handoff's formulas), cached as
  stamps. Lights die with their fighter.
- **Arenas** (`arena.ts`): the graveyard is the handoff's painted backdrop. Forest, lakeshore
  and outskirts are the layered stages from `tools/battle-kit` (`stage.ts`, with their
  fireflies, leaves, wisps, bats and water), drawn at 2× behind the fighters, with the same
  fog and vignette on top. Encounter tables name their `arena`.
- **Staging** (`battleArt.ts`): slots come from `formation.json` (the dead on the left
  facing right, the company on the right facing left; the front row fills first), sprite
  data from `sprites.json`. Both are validated on load and by the tests.
- **Idle life**: heroes bob 1 px every 1.2 s, skeletons sway 1 px on a 1.6 s cycle, the
  ghoul jerks every 0.9 s with the odd twitch, the drowned sway, the wraith floats
  (`round(2·sin(t·1.7))`, its shadow 4 px narrower at the top). Ember eyes flicker every
  120–200 ms, the crucifix and the wraith pulse; each fighter has its own phase. The dead
  don't idle.
- **Actions** (`choreo.ts` groups an `act` event with its hits, heals and falls; the screen
  times them): **Oath Strike** to the millisecond (banner 0–500, dash 150–330 with
  afterimages every 60 ms, the strike frame at 330, impact at 340 with 90 ms hit-stop, a
  2-on 2-off 2-on white flash, −12 px knockback eased back over 250 ms, a 2 px 6-step shake
  and a radial screen flash; the gold slash arc 340–600 with 30 sparks and 6 bone shards;
  the number at 360; back from 700). Aldric's plain attack is the same dash with a steel
  arc; Garron lunges 40 px; Elira's arrow flies from her bow hand to the target in 180 ms;
  Malachai's crucifix ramps up and a dithered column of light falls on the foe (the dead
  flash gold-white); Volley rains arrows on every foe; Prayer lifts motes off the company;
  Hold the Line lays a gold ward. Skeletons and the ghoul lunge 30 px, the drowned drag
  their victim into a splash, the wraith glides with brightening fingers and its victim
  flashes ice-blue. Hit-stop freezes game time; flashes, shake and the screen flash run on.
- **Death**: one white flash, then a 600 ms dissolve by Bayer threshold, darkest pixels
  first (the wraith fades upward from its hem; skeletons spray 8 bone shards). Fallen
  heroes sink into the dark until healed.
- **Interface** (`hud.ts`, DOM at output resolution in Pixelify Sans, banners in Jacquard
  24; sizes are the 1080p design values in `--u`): the turn bar (current fighter, then who
  is next, sliding along), the log line, the command menu beside the hero (Attack, the
  skill with its readiness, Guard, Items, Flee) with a description box, target brackets
  with the foe's name, WEAK / RESIST chips and HP, the party cards (portrait, Faith, HP
  with a white drain segment, skill pips that refill as it rests; the active card lifts),
  floating numbers (WEAK orange, RESIST grey, heals green) and the result banner.
  Portraits are drawn at a whole multiple of their 24×24 pixels. A hidden live region
  reads the narration, menu and targets to screen readers.
- **Reduced motion** (`?still` or the system setting): no idle bobbing, shake, screen
  flash or afterimages; fewer particles.
- **Turns**: each round everyone acts once, fastest first (`battle.ts`).
- **Commands**: Attack (choose a foe), the hero's skill, Guard (half damage until their
  next turn), Flee (quicker companies get away more easily). Items is shown but there is
  nothing to use yet. Arrows or the mouse (click a foe to attack it, right-click to go
  back); holding Enter hurries the action along.
- **Skills**: Aldric **Oath Strike** (holy blow, strength and faith), Elira **Volley** (every
  foe), Malachai **Prayer** (heals everyone, raises the fallen), Garron **Hold the Line** (the
  company takes half damage until his next turn). Each rests for a few turns after use.
- **Numbers** (`combatants.ts`): max HP = 20 + hp × 6, attack = 4 + strength × 2;
  defence and faith come straight from `heroes.json`. Faith blunts the wraiths' cold.
- **The dead**: the **Drowned** (tough and slow, soft to blunt and holy blows), the
  **Skeleton** (shrugs off arrows, breaks under blunt and holy blows), the **Ghoul** (hits
  hard, soft to blades and holy blows), the **Wraith** (quick, half damage from weapons,
  double from holy blows; Malachai's staff is holy). The drowned's battle sprite was made
  with `tools/battle-art` (`sprites.drowned`) to match the handoff's set.
- **Afterwards**: hit points carry over (`partyHp` in the save; a hero not listed is at full
  health); the fallen get up with 1 HP after a win. If the company falls, it wakes before the
  altar in Ashford Chapel at full health.
- **Sounds** called (silent until the files exist; a missing one logs once): `battle_start`,
  `dash`, `hit_heavy`, `arrow`, `holy_chime`, `bone_shatter`, `wraith_hiss`, `shield`,
  `splash`, `heal`, `fall`, `victory`, `defeat`, `menu_move`, `menu_confirm`, `menu_back`,
  `menu_no`.
- Debug (dev builds): **F6** or `?battle=demo` opens the demo fight. On the screen
  (`__ashenVow.manor.battleScreen`): `debugHideUi(true)` hides the interface,
  `debugPauseAt(0.36)` freezes the next action at 360 ms, `debugCommand({ kind: 'skill',
  target: 'skeleton_1' })` gives the current hero a command. `__ashenVow.manor.rng = () =>
  0.01` makes the next step past the quiet stretch start a fight;
  `__ashenVow.manor.startBattle({ id: 'x', rate: 1, arena: 'lakeshore', groups: [] },
  ['drowned', 'drowned'])` starts one at once.

## Cutscenes

A cutscene is data only: `assets/cutscenes/<id>.json` (the id must match the file name).
Every file is validated when the game loads (and by `npm test`). Any problem stops the
game with the path of the bad field, e.g.
`Invalid cutscene: cutscenes/prologue_chapel.json: script[12].who: unknown cast member "malachi"`.

- `parseCutscene.ts`: validation, defaults, and cross-checks against the scene (spotlight
  hotspots, quest marker exits; the tests also check that every mark is on the floor).
- `CutscenePlayer.ts`: runs the script. It is pure logic with no DOM or canvas, so it can be
  unit-tested. Commands block until done, except `move` with `wait: false`, `music`, and
  `sfx` (unless it repeats with a gap). Instant commands run in the same frame.
- `CutsceneDirector.ts`: plugs a player into an `ExplorationScene` and takes the player's
  input while it runs. It draws the fade, spotlight, caption, title card and quest toast.
  The dialogue box is `dialogue/DialogueView.ts`.

**Input:** click / Enter / Space / gamepad A advances. A line that is still typing is
completed first. Holding fast-forwards (typing ×4, everything timed ×2). ↑/↓, hover,
Enter or click pick a choice. Esc → "Skip scene?" → Yes jumps to the end. Skipping applies
every flag, the first option of an unanswered choice (or the one already picked), the quest
and the final positions, exactly as watching would, so the end state is the same.

### Writing a cutscene

1. Put the named feet points in `assets/scenes/<folder>/stage_marks.json`:
   `{ "altar": [320, 200], ... }`. The cutscene's own `marks` are merged in. A mark in both
   files must agree.
2. Write `assets/cutscenes/<id>.json`:

```json
{
  "id": "my_scene",
  "scene": "scenes/<folder>/scene.json",
  "marks": { "door": [400, 230] },
  "cast": {
    "aldric": { "name": "Aldric", "title": "Lord of Ashford", "sprite": "sprites/aldric.png", "portrait": [8, 0, 24, 28] },
    "crowd": { "name": "Townsfolk", "sprite": null, "portrait": null }
  },
  "script": [
    { "cmd": "black" },
    { "cmd": "place", "actor": "aldric", "at": "door", "face": "S" },
    { "cmd": "fade_in", "seconds": 1 },
    { "cmd": "say", "who": "aldric", "text": "We go at dusk." },
    { "cmd": "control", "actor": "aldric" }
  ],
  "afterControl": { "talk": { "crowd": "God keep you, my lord." } }
}
```

- `cast`: `sprite` is a hero sprite (matched by file name: aldric, elira, malachai, garron)
  or null. `portrait` is `[x, y, w, h]`, cropped from the sprite and drawn at 2×.
- `afterControl.talk`: what each cast member says when talked to after the cutscene.
- The script must end with exactly one `control`, and `control` can't appear anywhere else.

| command | fields (defaults) | blocks |
|---|---|---|
| `black` | | no |
| `place` | `actor`, `at` (mark), `face` (`S`) | no |
| `move` | `actor`, `to` (mark), `speed` px/s, `wait` (`true`) | if `wait` |
| `fade_in` / `fade_out` | `seconds` | yes |
| `caption` | `text`, `seconds` (hold; 0.4 s fades either side) | yes |
| `say` | `who` (cast id), `text` (wraps to ≤ 3 lines) | until advanced |
| `choice` | `who`, `options[] { text, set {flag: value}, then [commands] }` | until picked |
| `spotlight` | `hotspot`, `seconds` | yes |
| `sfx` | `id`, `repeat` (1), `gap` s (0), `loop` (`false`) | if `repeat` > 1 and `gap` > 0 |
| `music` | `id`, `fade` s (0, crossfade) | no |
| `title_card` | `text`, `seconds` (hold; 0.8 s fades either side) | yes |
| `set_flag` | `flag`, `value` (`true`; or a word) | no |
| `quest` | `id`, `title`, `objective`, `marker` (exit id or null) | 3 s (toast) |
| `control` | `actor` (becomes the player) | ends the cutscene |

A `move` follows the walk mask when the straight line is blocked. To play a cutscene on
arrival, add a `StoryLocation` (scene, cutscene id, done flag) to `story.ts`.

### Audio

`AudioService` plays `assets/audio/**/<id>.ogg|mp3|wav` by id. There are no audio files
yet: a missing id plays silence and is logged once (`console.info`). Dropping in
`bell_toll.ogg`, `wind_night.ogg` and `prologue_theme.ogg` is enough to hear the prologue.
