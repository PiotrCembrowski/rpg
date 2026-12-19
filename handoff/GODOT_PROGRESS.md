# The Ashen Vow, Godot build: progress notes

Running notes kept per milestone, for the final report. The project is `godot/` (res://);
the handoff's docs, references and tools stay in `handoff/`.

## How to check

- Tests: `cd godot && ./run_tests.sh` (GUT, headless).
- Capture: `xvfb-run -a godot --path godot --resolution 1920x1080 -- --capture=<name> '--place=<json>' [--state=<json>]`
  writes `user://captures/<name>.png`; compare with
  `python3 handoff/tools/compare_capture.py <capture> <reference> --tol 24 --out diff.png`.
- Scripted run: `xvfb-run -a godot --path godot --resolution 1920x1080 -s res://tests/tools/drive.gd -- --steps=<file.json>`
  (steps are listed at the top of `tests/tools/drive.gd`; start with a `go` or `ensure_title`). Note: it uses the real
  `user://` saves.
- Exports: `godot --headless --path godot --export-release "Linux" export/linux/TheAshenVow.x86_64` (also
  `"Windows Desktop"`, `"macOS"`, `"Web"`; output goes to `godot/export/`, which git ignores). Templates 4.8.stable
  must be installed. `<build> --headless -- --verify-export` checks that the build carries its data. A debug export runs
  the same driver: `<build> -- --drive=<abs path to drive_runner.gd> --steps=<file.json>`.

## M0 – project, autoloads, pixel stage, saves

- Test pattern at 1920×1080, 1366×768, 2560×1440, 1280×720 and 640×360: whole-number scale 3/2/4/2/1,
  0 non-uniform pixel blocks, letterbox offset correct.
- Assumption: `data/text.json` (new) holds UI strings, so no menu text lives in code.

## M1 – title

- Stage area matches `reference/title/title_scene_1920x1080.png` with 0 differing pixels outside the text.

## M2 – flat scenes, Undercroft

- `compare_capture` vs `reference/undercroft/…`: 0.01% of pixels differ by more than 24 (candle glow only).
- Data edit: `undercroft/scene.json` exit `stairs_up` gets `"chevron": true`.

## M3 – cutscenes, dialogue box, prologue

- Built: `CutscenePlayer`, `CutsceneContext`, one class per command (`scenes/cutscene/`), `DialogueView`,
  `DialogueLayout`, `spotlight.gdshader`, the exit `onLeave` hook, story cast restored after the prologue.
- Prologue cast vs `reference/prologue/prologue_cast_1920x1080.png`: **1.06%** of pixels differ by more than 24.
  All of it is on the four characters: the reference draws them untinted, while the spec (section 7 and
  legacy 4, "exactly like the playable hero") asks for the light-map tint (0.67–0.79 on the marks). Kept the tint.
- TODO(design): Garron's mark lies inside two townsfolk figure props (`figure_12.6_5.6`, `figure_13.0_6.4`);
  the reference shows them gone, so a story actor placed on a mark hides any figure prop under its feet.
- Data edit: `chapel_square/scene.json` exit `road_to_manor` gets `onLeave` (caption "First light", 2.5 s,
  time 06:00, companions leave, flag `party_left_square`, once).
- Checked with the driver: New Game → prologue; all lines and the 3-way choice; skip at the start and after the
  choice give the same state as watching (also a unit test); talking to Elira; the locked chapel door; the road
  exit shows "First light", sets 06:00 and goes to the world map (the test pattern until M6); coming back, only
  Aldric is in the square.
- Not done yet: `to_town` and `to_chapel` lead to baked scenes (M5); until then they open the test pattern.

## M4 – Morlaine House

- Built: `LocationGraph` (`core/rules/location_graph.gd`: neighbours, BFS path, reachability, lock state, rest
  points, key items per room), `ManorData` validation, the placeholder generator (`core/explore/placeholder_room.gd`,
  one small file) with `ManorPlaceholder` (`scenes/manor/`), the map screen (`scenes/manor/manor_map.gd`, M), room
  effects from scene.json `fx` (`scenes/explore_flat/flat_room_fx.gd`), the F1 debug menu (`scenes/ui/debug_menu.gd`).
- The six rooms vs `reference/manor/*` with the hero hidden (capture key `hide_hero`): **0.00%** of pixels differ by
  more than 24 in all six. With the hero shown the difference (0.48–0.63%) is the hero and the move marker only.
- Data edits (each carries a note in the file):
  - `manor.json`: estate `mapRect`/`mapCenter` read off `estate.png`; new edge G18–G4 (the chapel scene already has a
    door to the west gallery); `lockedFrom` on `front_door` (a), `E` (a) and `F` (b), so "opens after dusk",
    "bolted from below" and "opened from the crypt side" lock one side only; `restPoints` (G16; G18 once
    `chapel_reconsecrated`) as data.
  - `manor_ballroom`, `manor_library`, `manor_chapel` scene.json: `fx` blocks (midnight bob, green pulse,
    consecrated warm multiply).
  - `text.json`: floor subtitles, map tabs and hint, "Taken: …".
- TODO(design):
  - Key items do not lock anything yet: the data's edges carry no item locks (gate, galleries…), so keys are only
    picked up (placeholder "Take", flag `taken_<item>_<node>`).
  - Link letters on the map appear once both ends of the link have been visited.
  - The ballroom bob is 2-frame (0 / −1 px), all dancers together.
  - The hedge maze's midnight shift has no behaviour yet (no maze scene).
  - Rest is queryable (`LocationGraph.is_rest_point`); the Rest action itself comes with the pause menu (M8).
- The debug menu is a developer tool built from stock Godot controls with English labels in code.
- Checked with the driver: E1 from the world spawns at "The road back"; examining the gate-lodge plinth offers
  "Take Gate key" and gives `gate_key`; E1 → E2 and foyer → Long Hall → foyer spawn at the matching doors; the
  library's secret stair shows its lock text and leads to B7 once `organ_solved` is set; the ballroom dancers bob
  only at midnight; the map opens with M (visited rooms clear, current room outlined, link letters A/B1); F1 opens
  the debug menu (teleport list of every scene, world node and manor node).
- Unit tests (`tests/test_m4_manor.gd`): data validation, 59 nodes / 6 scenes, all nodes reachable from E1 by the
  exits the player can use, symmetric adjacency except the one-way drop, every exit has a door back, locks on one
  side, rest points, key items, placeholder build (~100 ms, spawns and exits walkable), map rects, save/load.

## M5 – Baked scenes: Ashford, seven interiors, three gates

- Built:
  - `BakedRules` (`core/baked/baked_rules.gd`): projection both ways, screen → world directions, sprite placement
    with Python rounding, the depth rule, the light tint, a light grid (`LightIndex`) and the walk grid
    (`WalkGrid`: circle collision resolved x then y, NPC blockers, nearest free spot, A* over cells the body fits
    in, line-of-sight smoothing).
  - `BakedDepth` (`core/baked/baked_depth.gd`): depth.bin as one `PackedByteArray`; crops are copied row by row.
  - `BakedActor` (`scenes/explore_baked/baked_actor.gd`): a sprite with a depth crop (rebuilt only when its rect or
    depth changes), a contact shadow (`shaders/contact_shadow.gdshader`, blend_mul 0.6, depth-tested on the floor
    plane) and a tint.
  - `BakedScene` (`scenes/explore_baked/baked_scene.gd`):
    - background chunks or `bg.png`, and a `Camera2D` that lerps (0.15 per 60 fps frame), clamps, centres small
      rooms and rounds;
    - x + y ranking into `z_index`;
    - keyboard and click-to-move, run ×1.8, floor height eased over 80 ms;
    - NPC bob (1.4 s, own phase) and a player step bob (0.16 s);
    - talking (28 units, facing), exits with prompt or edge, gates to the world with their road, `spawnByRoad`
      on arrival, the location card and the save location.
  - `data/npc_lines.json`: one placeholder line per preset (validated: every preset used has one).
- `actor.gdshader` gained `depth_lo_hi`. The crop is copied straight from little-endian depth.bin (R = low byte)
  instead of being repacked to R = high byte; the decoded depth is the same.
- Visual check:
  - `handoff/tools/preview_baked_bin.py` is `preview_baked_scene.py` reading depth.bin. With dots it reproduces
    `reference/ashford/debug/<interior>_walk_and_sprites.png` at **0.00%** for all seven interiors, so it is the
    oracle for the game's captures.
  - Game captures vs the oracle (camera at both corners of each interior, player at the door spawn):
    tavern 0.07%, library 0.05%, storeroom 0.00/0.01%, chapel, cottage, council and herbalist 0.00%.
    The only differences are contact shadows the game hides behind furniture (the bar, a table, a desk):
    the spec depth-tests the shadow, the Python preview does not.
  - Ashford views (cameras found by matching the views against `ashford_town_full_4290x2517.png`):
    - square (1280,820) with the player at `start`: 0.00% vs the oracle, 0.81% vs the supplied view;
    - tavern (2380,1060): 0.06% vs the oracle, 0.20% vs the supplied view;
    - chapel, park and cemetery (no people): 0.00% vs the supplied views.
    The supplied views add a baked moon cast-shadow behind each character, which the runtime rules don't
    specify. That is the whole difference.
- Performance:
  - The per-frame actor work (9 characters all moving, every crop rebuilt, tint, sort) is **0.24 ms** in a unit
    test.
  - The town's A* grid is built on entry (~150 ms) instead of on the first click.
  - Under software rendering in this container (llvmpipe, 4 cores, 1920×1080) the town with 9 characters on
    screen runs at 47 fps, and the flat Undercroft at 44 fps. So the limit here is the missing GPU, not the
    scene. 60 fps on a real GPU was not measured here.
- Checked with the driver:
  - Keyboard: right moves (+x, −y), and the sprite flips when moving screen-left.
  - Town Hall: the door shows "Enter the Town Hall" and E enters the council. Its edge exit leads back to
    `hall_door`.
  - Tavern: click-path from the hall to the tavern door, then E enters. Inside, "Leave" plus E returns to
    `tavern_door`.
  - Talking to the elder (prompt "Elder", line shown, prompt hidden while talking).
  - Chapel square `to_town` arrives at `chapel_door`, and arriving by the Lakeside road puts the player at
    `gate_south`.
  - The church gate leads to `{"world": "ashford", "road": "church"}`. That shows the test pattern until M6.
  - Nine characters in a crowd sort correctly.
- TODO(design):
  - NPC lines are placeholders per preset (`npc_lines.json`, the old web build's generic lines).
  - Talking needs the player to face the NPC within ±69° (cos 0.35, as the web build did).
  - The camera follows the body, 28 px above the feet.
  - The flicker is ±4% on each warm light's share of the tint (r > g > b); capture mode freezes it.
  - A click on an NPC walks up to 16 units short of them and talks; a click inside an exit rect walks in and takes
    it.
  - Path-finding is conservative: a cell is open only if the 6-unit body fits at its centre. Gaps the body can
    squeeze through off-centre are still walkable by keyboard.

## M6 – World map

- Built:
  - `WorldGraph` (`core/rules/world_graph.gd`):
    - nodes and edges from `world.json`; junctions are not selectable;
    - each edge's polyline oriented from either end, with the node point added when the art's road stops short;
    - Dijkstra by length, a route as legs, travel hours and the "2 h 15 min" text;
    - neighbours through junctions, and direction selection (the best cos > 0 from the current node);
    - the encounter roll and the pool for a danger;
    - the arrival point (the end of the arriving road's first segment, so the token stands on the road).
  - `WorldData` (`core/data/world_data.gd`) validates `world.json` and the new `data/battle/encounters.json`:
    - kinds, points, names, banners and labels, icons, `enter`, edge ends, danger 0–3;
    - each edge's length within 2% of its polyline, and each end within 16 px of its node;
    - `spawnByRoad` roads, `playerStart`, ambient light kinds, bats, the UI lists;
    - encounter pools against `enemies.json` and the formation slots.
  - `WorldMap` (`scenes/world/world_map.gd`):
    - the art at 1920×1080 (stage = UI pixels), with a water shimmer (`shaders/water_shimmer.gdshader`, masked by
      `waterMask`);
    - dither glows on warm lights (flicker) and red lights (3.2 s pulse);
    - bats, the route dots from the token to the objective, and the unpainted-road trail (`WorldStageFx`);
    - the portrait token;
    - hover shows the info panel, a click selects, a second click (or E) travels; arrows select by direction;
      Q toggles the legend; Esc deselects;
    - travel at `pxPerSecond`: time advances per leg, the danger is rolled at each leg's middle, and an ambush
      shows a banner for 1.2 s, then goes to `{"battle": id, "return": {world, travel: {from, to, s}}}`, so the
      trip resumes where it stopped;
    - arriving enters the node's scene (spawn by the arriving road) or Morlaine House, or offers Rest / Trade /
      Leave;
    - Rest waits until 06:00, restores HP and autosaves.
  - `WorldUI` (`scenes/world/world_ui.gd`): parchment banners and outlined labels pinned to the map, icon rows,
    the compass, the objective panel, the title cartouche, the legend, the flavour scroll, the scale bar, the
    controls bar, the info panel (danger as skull images, since the font has no ☠) and the action list.
    `MapIcons` draws the board's SVG icons.
- Data edits (each one is explained in the file's note):
  - `world.json`:
    - `banner` is now the board's banner centre in UI pixels; the old values are kept as `bannerArt`;
    - `iconsAt` set for Morlaine, Saint Jude, Ashford and the camp;
    - the Undercroft label moved to where the board draws it (the old value is `labelArt`);
    - Lake Veridian has `bannerSize: large`, as on the board.
  - New `data/battle/encounters.json`: `rollPerDanger` 0.08, pools by danger (1 skeletons, 2 ghouls, 3 wraiths
    and the graveyard host), each encounter an arena plus enemies in formation slots.
  - New `world.*` strings in `text.json`.
- Visual check:
  - Art only vs `world_map_art_1920x1080.png`: **0.00%** at tolerance 0.
  - The full UI vs `world_map_with_ui_1920x1080.png` (quest active, token at Ashford): **4.76%** at tolerance 24.
    The differences are:
    - the objective text: the reference shows an older step;
    - the route dots: they march, and they follow the current objective;
    - glyph edges: Godot's font rasteriser vs the browser's.
    Every panel, banner, label and icon is in place.
- Checked with the driver:
  - Ashford's church gate → map, token on the church road at (521.1, 728).
  - Up selects Saint Jude. Travelling there takes the time on the graph and offers Rest / Leave; Leave closes it.
  - Left selects the Undercroft, which is entered. Its stairs return to the map at the Undercroft.
  - Travelling from the Undercroft to Ashford arrives by the church road at `gate_church` (380, 2450).
  - Ashford → Morlaine takes 2 h 45 min and enters E1. E1's world exit returns to the map at Morlaine, beside the
    house.
  - With `rollPerDanger` 1.0, an ambush happens on the first leg. The battle place is the test pattern until M7.
- TODO(design):
  - Bats: the spec says 8, but `world.json` says 10 and the data wins. Their speed is 0.25–0.6 rad/s, random
    direction and phase.
  - The encounter is chosen uniformly from the pool. The roll happens at each leg's midpoint.
  - The info panel sits 56 px right of the node (left near the edge).
  - No shop yet: Trade shows "The trader has nothing to sell yet.". The board draws a coin at Ashford, but its data has no shop.
  - Esc on the map only deselects. The pause menu (with Rest) and the Tab quest log come in M8.

## Expanded world map (after M6)

- Asked for: a new world map based on the expanded painted concept, made like the existing one.
- The concept is kept as `reference/world/world_map_expanded_concept.png`.
- How it was made: with the same voxel diorama generator as the first map (`tools/voxel_generator`), which reproduces
  the shipped `world_map_art_1920x1080.png` at 0.00%.
  - `worldmap_expanded.py` builds the new scene with the same materials, buildings (`wmb.py`), night light, sky, mist
    and post-processing. Every layout position is a pixel of the concept.
  - `export_world_expanded.py OUT` writes `bg.png`, `water_mask.png` and `world.json` in the game's format.
  - Running the export again reproduces the shipped files byte for byte.
  - To run it:
    - `gcc -O3 -march=native -fopenmp -shared -fPIC vox.c -o libvox.so -lm`
    - `pip install numpy scipy matplotlib pillow`
    - about 2 minutes on 4 cores.
  - The new art is also kept as `reference/world/world_map_expanded_art_1920x1080.png`. The game's art-only capture
    matches it at 0.00%. The old map's art and references stay in `reference/world/`.
- What is on the map:
  - Kept from the first map: Saint Jude's with its graveyard and the Undercroft, Ashford (a compact town: hall, market,
    chapel, six houses, the square), the Old Mill, the Whispering Path, the Stonebridge, the Traveller's Camp, the
    Shadowed Trail, the Splitwood, the Hollow Ridge Path, Morlaine House, the Ruined Watchtower, Lake Veridian with
    Fisher's Dock, and the Lakeside Road.
  - New from the concept:
    - Frostcrown Ridge, a snowy range;
    - the Watcher's Keep, a beacon tower on a crag;
    - the Ironspine Pass;
    - the Fallen Shrine, below a waterfall;
    - Greenholt Fields, with farms and a windmill;
    - the Drowned Ruins, a flooded castle with blue light;
    - the Sorrowing Marsh, with dead trees, gothic ruins and a boat.
  - Also new: rivers with three waterfalls, four plank bridges and torches along the new roads.
- The travel graph has 21 places (it was 14), 5 junctions and 26 roads. Each place has a banner or label, as
  before. Banners are placed by hand beside what they name, clear of the map's panels.
- `Data` and the game code are unchanged; only `assets/world/*.png`, `data/world.json` and the M6 tests (new
  distances, routes and directions) changed. The in-game driver went from the Ashford church gate to the map
  (token on the church road), then to the Watcher's Keep (Rest / Leave), then to Morlaine (enters E1).
- TODO(design):
  - Ashford stands where the concept says "Elderwood Village", because the game's town is Ashford. Morlaine House is
    not on the concept; it sits at the end of the Hollow Ridge Path, as on the first map.
  - The new places have no scenes yet. On arrival they offer Rest, Trade or Leave:
    - Frostcrown, the Drowned Ruins and the Sorrowing Marsh are dungeons (Leave only);
    - the Keep and the Shrine are rest points;
    - Greenholt is a rest point and a shop.
  - Travel time is now each road's length at 360 px an hour, in quarter hours. The new map covers about twice the
    ground at the same pixel size, so per-pixel time is about 2.2 times the first map's. The two short walks (the
    graveyard steps and the camp spur) keep their 0.1 h.
  - The new dangers: Keep, Ironspine and Shrine roads 2; Frostcrown, ruins and marsh roads 3; the fields 0–1.
  - The scale bar still says "4 leagues".
  - The concept's legend entry "Ancient" and its "km" scale are not used; the game keeps its own legend.
  - Grass meadows, mist banks and the moon (top-left, mostly behind the compass) are the generator's own choices.
- Also fixed: the map no longer calls `grab_focus()` on the action list. That list reads keys without focus, and the
  call only printed a warning.

## M7 – Battle

- **Rules** (`res://core/battle/`, pure, no nodes; `tests/test_m7_battle.gd`, 26 tests):
  - `BattleRules`: every formula, read from `balance.json` and `faith.json`. Hero scaling, CTB delay, physical
    damage, magic resistance and damage, status chance, affinities, Corruption bands, flee chance.
  - `BattleState`: combatants, the CTB timeline (`next_turn`, `pass_turn`, `turn_preview(7)`), skills, items, flee,
    statuses and outcomes. Every command returns a list of events (`damage`, `heal`, `res`, `death`, `faith_lost`,
    …) for the presentation to play.
  - `Combatant` and `EnemyAI` (a weighted action; 30% the lowest-HP hero; casters go for Marked heroes first).
  - Implemented: Guard, Brace, Burning, the Domination wind-up (with interrupts and immunities), Soul Drain and its
    return of Faith, Last Sacrament, Divine Protection, Holy Absolution, Oathbound, Kinship, Doubt and Unwavering.
    Devotion comes only from deeds. Corruption bands lower Faith and persist through `write_back`.
  - The tests cover:
    - the Faith examples (3/6/7/10/14 → 20/33/37/45/54%; Elira 3 vs a witch 7 → 22%);
    - the demo party's CTB order, and that the preview matches the real order;
    - Oath Strike one-shotting a skeleton at minimum variance (57 vs 56 HP);
    - Devotion only from deeds; Corruption penalties; Soul Drain and its return;
    - Guard, Brace, Last Sacrament, Burning, Domination, items, the row rule;
    - a full demo fight won, a fight lost, and the data validators (`BattleData`).
- **Presentation** (`res://scenes/battle/`), per `5_battle.md` §1–§6:
  - `BattleStage` is the World node in the 640×360 PixelStage, with its ten layers, the shake (whole pixels),
    hit-stop (the stage clock stops for 90 ms) and the radial screen flash (`shaders/screen_flash.gdshader`).
  - `BattleActor`: the sprite, contact shadow, glows and ground light (`dither_glow.gdshader`, which gained a gain
    before quantising and a local Bayer origin), idle life, flicker, flashes, knockback and the dissolve
    (`shaders/battle_sprite.gdshader`).
  - `Timeline`: steps at ms with a duration and a callable, advanced by `_process`; `seek()` for capture.
    `BattleTimelines` builds Oath Strike, Aldric's attack, Garron's and Malachai's lunges, Elira's arrows and volley,
    Malachai's holy column and rites, prayer, Guard, the undead lunge and the wraith glide, and deaths.
  - `BattleVfx`: slash arcs, sparks and bone shards, arrows, the holy column (`shaders/holy_column.gdshader`), motes.
  - `BattleUI`: turn bar (sliding), log line, command menu beside the hero (a Rites submenu for Malachai), target
    brackets with name, weakness chips and HP bar, party cards (lift, HP drain, pips), damage numbers and the skill
    banner.
  - `BattlePlace` runs the loop: next actor, its command (menu or AI), its timeline, until win, loss or flight.
    - Win: HP, Corruption and items are written back, the XP is summed on each hero, and "Victory" is shown. Then
      it returns to the travel target, and the Router autosaves on arrival.
    - Loss: the Game Over place (`scenes/battle/game_over.gd`), with Load last save and Title.
- **Encounters**: the world map's ambush goes to `{"battle": id, "return": …}`, and the battle reads the slots and
  arena from `encounters.json`. The debug battle (F1 → Actions → Start the demo battle) is the demo encounter.
- **Checks**:
  - The debug battle with no UI (`--place={"battle":"demo","ui":false,"active":"aldric"}`) against
    `battle_command_1920x1080.png`: 0.45% of pixels differ by more than 8.
    - All of that is under the feet. The spec's shadow is two ellipses, the inner one at 0.67. The reference
      generator drew its outer ellipse over the inner one, so its shadows are a single 0.24 ellipse. The game
      follows the spec.
    - Every other pixel is within 8 of the reference: glows, fog, vignette, positions and the ring.
  - Oath Strike paused at 360 ms (`"strike_ms":360`) against `battle_strike_1920x1080.png`: 1.60% differ by more
    than 8.
    - 1.22% is the back skeleton: the reference composer moved it from its slot (228,276) to (248,270) for that
      picture, and the game keeps it in its slot.
    - The rest is the shadows (as above), the random sparks and arc edges.
  - In-game drives (the driver gained a `wait_until` step):
    - a demo fight won, back to the world map with an autosave;
    - a fight lost, to Game Over, where Load last save works;
    - Pinning Shot, Garron's attack, the Rites submenu, Holy Water and a live Oath Strike;
    - a world-map ambush to a battle and back.
- TODO(design):
  - Every hero starts a battle with one full delay on the CTB timer, so Elira acts first and Aldric ninth in the
    demo.
  - Pinning Shot's `delayTarget: 30` adds 30% of the target's delay.
  - Burning deals 8% of max HP a turn.
  - Melee skills without `anyRow` reach the back row only once the front row has fallen.
  - Holy damage uses the magic formula against the target's Faith, times the holy weakness.
  - Exorcism has no channel yet and needs a demon or possessed target; none exist.
  - Last Sacrament's 20% can kill Malachai.
  - A hero who falls in a won battle gets up with 1 HP.
  - XP is summed on each hero; levelling is not designed.
  - The command menu shows up to two skills inline; more go in a "Rites" submenu.
  - Arc A for Aldric (Oathbound below 40%) and Malachai's Humility are not wired.
  - Statuses not yet in the rules: Curse of Decay, Nightmare, Blood Ritual, possession, enemy Corruption.

## M8 – Flow, saving, pause menu, quest log, exports

- Built:
  - `PauseMenu` (`scenes/ui/pause_menu.gd`): Esc / Start. Shows the place, "Night · 01:40" and the play time; rows
    Resume, Save (slot picker, "Saved" toast), Load, Rest until dawn (only at rest points), Options, Quests, Quit to
    title (asks first). Save is off in cutscenes, battles and mid-trip. The tree is paused while it is open.
  - `QuestLog` (`scenes/ui/quest_log.gd`): Tab / Y (also from the pause menu). Main quest, then side quests; done
    steps dim, the current step bright, later steps hidden; finished quests say Done.
  - The Router owns both, on its own layer (40), and opens them only when the place did not use the key first
    (closing a box, leaving a battle submenu, Tab cycling hotspots) and the place allows it (not on the title or Game
    Over). Places are now pausable (`PlaceRoot` is `PROCESS_MODE_PAUSABLE`); battle and ambush timers respect pause.
  - Rest: `GameState.rest_until_morning()` (next 06:00, full HP) shared by the world map and the pause menu.
    `FlatScene.can_rest()` uses `manor.json` rest points; the world map offers it at rest nodes.
  - `SymbolFont` (`core/ui/symbol_font.gd`): Pixelify and Jacquard lack ↑ ↓ ← → ▶ ▼ ▸ ■ □ ✓. A pixel bitmap font
    built in code is their fallback, so the Web build (no system fonts) draws them too. `liga` is off: Pixelify's
    "fi" ligature read as "A" ("conArm").
  - Exports: `export_presets.cfg` with Windows Desktop, Linux, macOS (universal, unsigned) and Web (no threads);
    every preset has `include_filter="*.json, *.bin"` and leaves out `tests/*` and `addons/gut/*`.
  - `ExportCheck` (`core/util/export_check.gd`) and `-- --verify-export`: reads every JSON under res://data through
    FileAccess, every `.bin`, and every data image through `load().get_image()`, then quits 0 or 1.
  - The driver is now a Node (`tests/tools/drive_runner.gd`, wrapped by `drive.gd`) so a debug export can run it
    (`-- --drive=<path>`); it gained `ensure_title`, and `here()` / `prop()` for null-safe expressions.
- Checks:
  - Export self-check: **OK · 34 JSON · 8 .bin · 33 data images** in the editor, the Linux release build and the
    Web build (in Chromium). Windows and macOS builds export without errors (not run here: no Windows or Mac).
  - The Web build reaches the title in headless Chromium.
  - Full flow, scripted with real inputs, in the editor and in the exported Linux debug build: title → New Game →
    prologue (skipped with Esc → Yes) → chapel square → `to_town` → Ashford → walk to the church gate → world map →
    travel to Morlaine with a forced ambush → battle won by pressing confirm → the trip resumes → Morlaine E1 (quest
    step `road` done) → autosave → pause → Save to slot 1.
  - Pause in the world map, a flat scene, a battle and at G16 (Rest 22:00 → 06:00 with an autosave); load from the
    pause menu; quit to title.
  - Tests: 149 / 149 (`tests/test_m8_flow.gd`, 12 new: pause rules, status line, quest log reveal, presets, export
    check, font coverage of every UI string, rest).
- TODO(design):
  - The pause menu adds Quests and (at rest points) Rest to the spec's five rows.
  - Tab cycles hotspots in flat scenes that have them; there the quest log is on gamepad Y and in the pause menu.
  - Saving is disabled while travelling on the world map (the save stores a node, not a point on a road).
  - In a battle the pause menu shows the last place's name.

## After M8 – changes asked for

- Leaving the chapel square (the prologue's "Ashford Chapel") now enters Ashford town, not the world map.
  - `chapel_square/scene.json`: `road_to_manor` now goes `to: "ashford"`, spawn `chapel_door`. It still plays "First
    light", sets 06:00 and takes the companions along the first time.
  - Its label is now "Through Ashford to the Morlaine road".
  - The spec (§13) sent this exit to the world map. The town's gates are now the only way from the square's
    district to the map.
  - Test: `test_leaving_the_chapel_square_enters_ashford_town`.
  - Checked with the driver: New Game → skip → the east road → "First light" → Ashford at the chapel door at 06:00
    → the church gate → the world map at Ashford.

- The player now looks like the Knight (Aldric's title-screen sprite) in town, in the flat scenes and on the world
  map, and he walks instead of sliding.
  - New frames at the sprite's own 40×64 scale, in its 17 colours only, made by
    `handoff/tools/hero_walk/make_aldric_walk.py`, in `godot/assets/heroes/aldric_walk/`:
    - front: `aldric.png` with the feet lifting in turn, a 1 px body bob and the cape swinging;
    - back: the same silhouette with the back of the coif and the cape;
    - side: new pixel art in the same palette and outline style; the west frames are the east frames mirrored.
  - Each walk is 4 frames (contact, passing, contact, passing) at 8 frames a second. Standing still, he shows the
    idle frame for the way he faces; facing us, that is `aldric.png` itself.
  - `heroes.json` → `aldric.animations` lists the frames per direction. The diagonals use the side view (`alias`).
    The data check fails loudly on an unknown direction, a missing file or a frame of another size.
  - `AnimationSet.for_sprite(path)` gives a hero's frames to whatever draws that sprite: FlatActor, BakedActor and
    the world-map token.
  - **Town and interiors:** the player was `sprites/npc/player_aldric_idle.png`, a different man. He is now the
    Knight. He turns to the screen direction he walks in, so he is no longer flipped, and his frames carry their
    own bob. Running speeds the cycle up with him.
  - **World map:** the token was the 24×24 battle portrait in a gold pin. It is now the Knight at 1×, feet on the
    node, over a dark ground shadow with a thin gold ring. He walks along the road facing the way he goes and turns
    to face us when he arrives. `TODO(design)`: his cycle runs 1.5× faster on the map (120 px/s).
  - Tests: `tests/test_walk.gd` (9 tests): the frames, the palette, the cycle, the lookup, FlatActor, BakedActor,
    the token and the data check. 159/159 pass.
  - Checked with the driver in town, the chapel square and the world map, and in an exported Linux debug build.

- Levelling and a Party screen, asked for after M8:
  - `core/battle/progression.gd` (`Progression`, pure):
    - EXP curve: 45 + 15·(level − 1), levels 1–15;
    - class growth;
    - `add_xp`, with overflow and several levels at once;
    - `award_victory`;
    - milestones, and skills with milestone modifiers;
    - validation of the new `balance.json` blocks: `leveling`, `classGrowth`, `milestones`, `milestoneRewards`.
  - `BattleState`:
    - `add_hero` derives HP, Attack and Defense by level, then adds equipment once;
    - skills come from `Progression.skills_for`;
    - `faith_parts` lists the Faith terms in order, and `current_faith` sums them;
    - `finish_victory` writes HP back and awards EXP.
  - **Faith bug fixed:** `_try_status` used the resist chance (`BattleRules.status_resist`, formerly
    `status_chance`) as the land chance. It now uses `status_land_chance` = 1 − resist.
  - `GameState`:
    - save version 2: party entries add `level`, `xp` and `milestones_granted`;
    - v1 saves are migrated: their summed EXP is replayed through `add_xp`, and HP is clamped to the new max.
  - **UI:**
    - `scenes/ui/party_screen.gd`, opened by "Party" in the pause menu (after Resume);
    - `core/heroes/party_model.gd`, the screen's data, taken from a `BattleState` preview;
    - `scenes/battle/level_up_panel.gd`, shown after the victory panel when someone levelled;
    - strings in `text.json`.
  - Tests: `tests/test_leveling.gd` (29 tests). Two existing tests changed: the pause rows and the save version.
    188/188 pass.
  - Checked with the driver:
    - the Party screen for all four heroes, with tabs, ← → and Esc back to the pause menu;
    - a real won battle → victory → level-up panel (Aldric 1 → 2, Elira 2 → 3 with her milestone) → Ashford;
    - the Party screen afterwards showing the new EXP.
- **Consumables** (after levelling): Health Potion, Greater Health Potion, Holy Water, Greater Holy Water,
  Antidote and Purification Elixir, added to the existing item system. Smelling Salts and Ashes stay; Healing
  Draught and the Vial of Holy Water are retired, and old saves map them to the new items.
  - **Data:**
    - identity in `items.json`, numbers in `balance.json` → `consumables`;
    - `core/items/item_book.gd` merges and validates them.
  - **Rules (`BattleState`):**
    - `can_use_item`, `item_targets` and `_item_effect`;
    - the `holy_water` status: a temporary Faith term plus a resistance bonus after the Faith formula (later
      revised: up to 100%, for the whole battle, no stacking; see below);
    - `BattleRules.magic_resist(f, bonus)`;
    - a working Poison;
    - `use_outside`, for items used outside battle.
  - **UI:**
    - battle Items rows with icons and effect text;
    - effect chips over the party cards;
    - `scenes/ui/items_screen.gd`, opened by Pause → Items;
    - `core/items/items_model.gd`.
  - **Pack:**
    - stacks stop at 20;
    - loading replaces the starting pack;
    - retired ids are mapped on load.
  - **Fix:** single-ally battle targets were treated as "all".
  - **Icons:** 8 icons from `handoff/tools/item_icons/make_item_icons.py`.
  - **Tests:** `tests/test_consumables.gd` (34 tests). Two existing tests changed: the pause rows and the item test
    in `test_m7_battle.gd`. 222/222 pass.
  - **Checked with the driver:**
    - battle Items menu;
    - Health Potion on Garron (40 → 90);
    - Holy Water on Aldric (Faith 7 → 10, chip with 3 turns);
    - Items screen: potion and elixir used outside battle; Holy Water and Smelling Salts refused as battle-only.

## World exploration (W1–W5): the walkable world map

Built from `handoff/CLAUDE_CODE_PROMPT_world_explore.md` and the world2 handoff. The handoff's `godot/` part is
in the project:
- `assets/world2/`: 40 background chunks, `depth.bin`, the walk, terrain, floor and water masks, the overview and
  the placeholder walker;
- `data/world2.json`.

The references are in `handoff/reference/world2/`, and the generator is in `handoff/tools/world2_generator/`. The
old `data/world.json` and `assets/world/` stay on disk, but nothing loads them any more. Their scene, map screen,
graph and tests are gone.

### W1 – the scene, camera, movement and walker

- `scenes/world2/world_scene.gd` (`WorldScene`) extends `BakedScene`, so it reuses its code rather than copying
  it.
  - To allow that, `BakedScene.enter` was split into the hooks `_load` and `_entered`.
  - The fixed constants became the variables `stage_size`, `camera_lift`, `camera_lerp` and `body_radius`. A town
    keeps 640×360; the world uses 960×540.
- **Coordinates:** `sx = x − y + 1920`, `sy = (x+y)/2 − z − 944`, from `BakedRules.project` with the world's
  origin.
- **Camera:** follow 0.12 with a [48, 28] deadzone, clamped to the 3840×2160 map, whole pixels.
- **Movement:**
  - speed = 56 × terrain speed (× 1.6 running);
  - the collision circle resolves x and y separately, so the body slides along walls;
  - a step is allowed up to 6 floor units, or 10 when both cells are road, bridge or paved;
  - z eases to the floor over 80 ms.
- **Click to move:**
  - the click is unprojected onto the floor in 3 passes;
  - `AStarGrid2D` is weighted by 1 / terrain speed, so it prefers the road;
  - the path is smoothed, and a gold marker shows the goal.
- **The step rule in A\*:** `AStarGrid2D` has no edge costs, so a path that breaks the step rule has the breaking
  cell made solid for one retry. About 600 cliff edges in the map break the rule.
- **Walker:** a 16×24 sheet, feet on row 22, rows down/left/right/up, 8 fps × the speed factor, and a 9×3 shadow.
  `BakedActor` gained `feet_row` and `set_shadow_size` for it.
- **Shared data:** the grid, A\* and depth are built once (about 200 ms) and shared by every visit.
- `core/world2/world2_rules.gd` (`World2Rules`) holds the pure logic: projection, click to floor, facing, the
  deadzone, regions, triggers, spawns, the encounter chance and clock, and formation slots.
- `core/world2/world2_data.gd` validates `world2.json` loudly. It checks:
  - the `depth.bin` size and the terrain codes;
  - the spawns and every location field (kind, icon, trigger, labelScreen, `enter.scene` / `manorNode`,
    returnSpawn);
  - region dangers 0–3, the pool enemies, the time block, the overview and the objective.

### W2 – depth, silhouettes, wading, lights

- **Depth:** the hero is depth-tested against `depth.bin`, through `BakedScene`'s existing actor shader.
- **Hidden pixels:** these draw as a dithered silhouette, `#0E0C10` at 70%, through the shader's new
  `silhouette_when_hidden` uniform. This applies behind Saint Jude's tower, the town hall, the graveyard wall and
  inside the Splitwood.
- **Marsh:** the bottom 4 sprite rows are cut (`wade_rows`). A `#9AB0C4` ring at 60% grows every 0.6 s while he
  moves.
- **Footsteps:** they go through `Audio.sfx("step_<footstep>")` every 14 units. These are hooks only; there are no
  sounds yet.
- **Aldric's tint:** the town light formula, from the converted `lights`.

### W3 – locations, panels, regions, discovery and connections

- **Prompts:** "E · Enter X" for places you enter, "E · Look around: X" for panels. The nearest trigger centre
  within its radius wins.
- **Entering:**
  - **Ashford** uses `spawnFromGate`: the nearest of the three world gates picks the town gate
    (`gate_church` / `gate_east` / `gate_south`).
  - **The Undercroft** arrives at its start.
  - **Morlaine** enters manor node E1, which completes the quest step `road` (`visited:E1`).
- **Panels:** `scenes/world2/location_panel.gd`.
  - It shows a banner, the examine text, and then Rest, Shop or Leave.
  - Rest heals the party, moves the time to the next 06:00 and autosaves.
  - Shop says "The trader has nothing to sell yet."
- **Exits back onto the map:** every exit to the world now carries `worldSpawn`. The Ashford gates lead to
  `ashford_gate_church` / `_east` / `_south`, the Undercroft stairs to `undercroft_stairs`, and the E1 road to
  `morlaine_gate`.
- **Router targets:** the Router takes `{"world":{"spawn":id}}` and `{"world":{"pos":[x,y,z]}}`. Old string
  targets and old world saves map to a spawn (`PlaceTargets.LEGACY_WORLD_SPAWNS`).
- **Regions:** the polygons are tested in order, and the last one, the Wilds, is the fallback. The location card
  shows after the region has held for 0.5 s.
- **Discovery:** stepping into a trigger discovers it, stored in `flags.discovered`, with the toast
  "Discovered: <name>".
- **Checked with the driver:**
  - the Ashford east gate → the world at `ashford_gate_east`;
  - the world at `ashford_gate_church` → E → the town at `gate_church`;
  - the Undercroft trigger → the Undercroft → `stairs_up` → the world at `undercroft_stairs`;
  - `morlaine_gate` → E1 → its world exit → `morlaine_gate`;
  - the Fallen Shrine panel (Leave only);
  - the Greenholt panel: Rest, Shop, Leave; resting at 22:00 → 06:00.

### W4 – encounters, battles, time and saves

- **The roll:** every 48 units on foot, with chance = 0.035 × danger × terrain encounter × the debug rate.
- **No roll:**
  - in danger-0 regions;
  - on bridges;
  - inside a trigger;
  - while a UI is open;
  - during the 6 s grace after arriving or returning.
- **On a hit:**
  - a 0.4 s dithered flash plays;
  - then a battle against a formation from `pools[danger]`, in the graveyard arena;
  - `{"battle":{"enemies":[..],"arena":"graveyard"}}` is a new battle target form;
  - `World2Rules.formation_slots` places wraiths in the back row and the others in front.
- **After the battle:**
  - a win or a flight returns to the exact position and facing, with a fresh grace period;
  - a loss goes to Game Over (the existing flow).
- **Debug menu:** an encounter toggle (the existing one), a rate slider from 0 to 5, and teleports to every world
  spawn and location.
- **Time:** walking advances `hoursPerUnit` × distance. A save stores
  `{"kind":"world","world":{"pos":[x,y,z],"facing":..},"name":region}`.
- **Autosave:** on arrival (Router), after battles (arrival again) and every 2 in-game hours on foot.
- **Checked with the driver:**
  - `morlaine_gate`, rate 40 → a battle with two wraiths in the graveyard;
  - flee → back at (2420.69, 818.58, 130), facing up, with grace 6 s;
  - the autosave holds that `world` position.

### W5 – HUD, full map, fast travel, ambient, checks

- **HUD (`world2_hud.gd`):**
  - top left: the region, with "Night · 22:00" under it (hidden while the location card shows);
  - top right: the objective;
  - bottom: "E Interact · M Map · Tab Quests · Shift Run", which fades after 6 s idle and returns on any input.
- **Full map (`world2_map_screen.gd`):** opened by M, or by "World map" in the pause menu, which shows that row only
  on the world map.
  - The overview is fitted with linear filtering (the one allowed filtered image).
  - The frame is the `WorldUI` board of `world_map2_board_with_ui.png`: compass, objective, title, motto, legend
    (Q) and scale.
  - Banners appear for discovered locations at labelScreen × 0.5, with icon rows, and the YOU ARE HERE pin shows
    the walker.
  - A dotted gold A\* route leads to the objective, resampled to about 40 points.
  - Clicking a banner shows its info.
  - Rest locations offer "Travel here": time = path length × `hoursPerUnit`, no encounters, arrival beside the
    trigger.
  - Esc or M closes the map.
- **Ambient (`world2_fx.gd`):**
  - water shimmer through `water_mask`;
  - warm light glows flicker ±40%; red lights pulse over 3.2 s;
  - 10 bats;
  - smoke puffs from the chimney points.
  - All of it freezes in capture mode.
- **Fix:** the map info panel now measures wrapped text before sizing, and sits clear of the banner and its icons.
- **Checked with the driver:**
  - HUD with the objective;
  - Pause → World map;
  - select Greenholt → Travel here → 22:00 → 00:51, arriving in the Greenholt trigger.
- **Visual check, art only:** no player, no UI, no ambient, a fixed camera (new `"camera":[x,y]` target key), at
  (600, 300), (1440, 780), (2300, 1200) and (2880, 1620). Each was compared with its crop of
  `world2_art_3840x2160.png`, upscaled ×2 nearest, at tol 24: **0.00%** each.
  - With ambient on and the hero and HUD hidden, the view at (1440, 780) differs by 1.05%. The heat map shows the
    differences only at lamp glows; the rest is the HUD panel and the hint.
- **Silhouette captures (W2):** Aldric behind Saint Jude's tower at (1075.5, 1681.5, 72), and inside the Splitwood.
- **Performance** (software GL, llvmpipe under xvfb):
  - the world map idles at 33 fps, walks at 31–33 and runs the map screen at 25;
  - the title screen alone runs 35 fps, with 32 ms of process time on this machine;
  - so the world scene adds about 5 ms. A GPU will be far faster; it was not measured here.
- **Tests:** `tests/test_world2.gd` has 35 tests:
  - data and bad data;
  - every trigger and spawn walkable and reachable by BFS with the step rule. All 291,207 walkable cells are
    reachable from the Ashford east gate, so there are no grid-blocked spots;
  - the body reaching every trigger, projection round trip, click convergence, facing, the walker sheet, the
    deadzone, sliding, the step rule and terrain speeds;
  - the scene's walking speed, A\* preferring the road and keeping the step rule;
  - regions, triggers and prompts, entering, panels;
  - encounter chance, roll frequency (2304 hits vs 2333 expected), no rolls when not allowed, where they are
    allowed, the battle target, the 2-hour autosave, formation slots;
  - spawns and location, Router targets, exits, a save round trip, old saves, walking time and rest, fast
    travel, the map screen and the pause row.
- **Old tests:**
  - `test_m6_world.gd` was removed with the old map;
  - `test_m4_manor`, `test_m5_baked`, `test_m8_flow` and `test_walk` follow the new `worldSpawn` exits and the
    export bin count;
  - **241 / 241** pass.
- **Export:**
  - `-- --verify-export` OK in the editor and in the Linux release build: 35 json, 9 bin, 36 data images;
  - the walk, terrain and floor PNGs are read through `Image`, so they ship as data images.

## Holy Water revised (after the world map)

The updated Holy Water design replaces the 80% cap and the turn-based duration.

- **Magic resistance:**
  - the formula is now `clamp(Faith/(Faith+12) + bonus, 0, 1)`;
  - `RESIST_CAP` is removed from `faith.json`, and the data check rejects it;
  - a classified magical hit at 100% (no pierce) does 0 damage; below 100% a hit still does at least 1;
  - guard keeps 0 at 0, and the zero hit tethers nothing and earns no hit-taken resource (`TODO(design)`);
  - physical hits are unchanged;
  - Soul Drain's Faith theft is not damage, so it still happens.
- **Duration:**
  - `balance.json` Holy Water `duration` is now `"battle"`, the only value the data check accepts;
  - the status carries `battle: true` and no turn count;
  - `holy_water` is gone from `END_OF_TURN_STATUSES`.
- **End of battle:**
  - `BattleState.end_battle()` removes every dose when the outcome is set (win, lose, fled);
  - `BattlePlace._exit_tree` calls it again for interrupted battles;
  - it is idempotent, and statuses never reach `write_back` or a save.
- **No stacking:**
  - `ItemBook.holy_improves` decides: the stronger dose replaces the weaker one;
  - an equal or weaker dose is refused (`holy_active`) and not consumed;
  - such a hero is not a target, and a row with no one left says "Holy Water is already active."
- **Curses:** they keep `1 − clamp(0.50 + 0.07·(Faith − potency), 0.05, 0.95)` on effective Faith, so Holy Water's
  Faith still helps, and 100% magic resistance is not immunity.
- **UI:**
  - the Holy Water chip shows the vial with no count;
  - the effect text reads "Increases Faith by 3 and magic resistance by 15% until the battle ends."
- **Tests:**
  - `test_consumables.gd` has 47 tests, 13 of them new: exactly 100%, never above 100%, the spec's examples, zero
    magical damage at 100%, physical unaffected, lasting the battle, not expiring after the holder's turn, ending
    on victory / defeat / flight / interruption, not reaching the next battle or the save, original Faith
    untouched, no stacking, Greater replacing Holy Water, Holy Water never replacing Greater, curses still landing
    at 100%;
  - `test_m7_battle` no longer expects the 80% cap;
  - **254 / 254** pass.
- **Checked with the driver** (demo battle):
  - Holy Water on Aldric: Faith 7 → 10; a second dose is refused with `holy_active`;
  - Greater Holy Water on Garron: Faith 6 → 11, resistance 0.73;
  - both chips show the vial with no count.

## Living water and nature (water handoff, part 1)

Commit `bae300e`.

- **Shader:**
  - `shaders/world_fx.gdshader` moves only pixels of the fx classes (water, falls, marsh, grass, crops, trees) on
    the world chunks;
  - the art comes in through an `art_tex` uniform because TEXTURE cannot be passed to functions.
- **Particles:** `scenes/fx/pixel_particles.gd` draws spray and mist at the falls, marsh rings, and fireflies at
  night. Spray and mist rates count per 16 px of fall foot (`world2.json fx.particles`).
- **Fall feet:** `handoff/tools/water/export_fx_points.py` now writes one foot per connected falls component.
- **Ambient motion** (Options; Full / Reduced / Off):
  - Off is exactly the art: 0 px differ at four cameras;
  - Full changes only fx pixels, never past the +28 brightness cap.
- **Debug:** F1 → Living world has Water / Grass and crops / Trees / Particles / Show fx classes / Freeze time.
- **Tests:** `test_living_water.gd` has 11 tests. 3-frame captures are in `handoff/reports/water/`.

## The Drowned (water handoff, part 2)

**Data:**

- **Enemies:** `drowned` and `drowned_fisherman` in `enemies.json`, merged from `handoff/data_water`.
  - The handoff's `habitat`, `onDeath` and action `desc` were dropped.
  - AI flags: `ai.focusLowestHpPct`, `prefersBackRow`, `noRepeat`.
  - Targets: `front_row`, `row`, `all_heroes`.
- **Statuses:** in `balance.json` under `statuses`:
  - grasped: chance 0.6, delayPct 25;
  - ensnared: chance 0.45, delayPct 40, blocks Brace, Cut Free;
  - dirge.
- **Absolution** cleanses `dirge`.

**Battle rules** (`battle_state.gd`):

- **Grasped and ensnared:**
  - they are physical: a fixed chance that Faith does not resist;
  - each delays the hero's next turn by delayPct of their own turn delay;
  - they end after that turn, or when the source dies (grasped) or the hero is cut free; an early end refunds
    the delay;
  - a second hold on a held hero only renews it (`TODO(design)`).
- **Cut Free:** a command on another hero's turn while someone is ensnared. It is free once per battle for Elira
  and Garron: the turn goes on.
- **Gaff Hook:** pulls a back-row hero into the front slot of the same number, swapping.
- **Drowning Dirge:** all heroes, Faith formula at potency 5. On a land the hero gains +4 battle Corruption.
- **AI:**
  - the Drowned swarm the lowest HP%;
  - the Fisherman hooks back-row heroes and never sings twice in a row.

**World** (`world_scene.gd`, `world2_rules.gd`, `world2.json encounters.water`):

- **Zone:** `near_water.png` (distance in walk cells) and `near_water_kind.png` (lake / river / marsh). The zone
  is near ≤ 10 cells.
- **Chance:** in the zone it is × 2.2, and × 1.4 again at night (`time.nightHours`). A danger-0 region counts as
  danger 1 at night in the zone.
- **Pools:** a fight in the zone takes the water pools with `drownedShare` (lake .7, river .75, marsh .9), else
  the region pool.
- **Bridge ambush:** one roll per crossing, 5% by day and 12% at night. It is always a drowned group, and the
  splash comes at Aldric's feet.
- Every old no-encounter rule still holds (locations, grace, busy, encounters off).
- **Lurk:** at night in the zone, every 4–9 s, ripple rings and sometimes a pale hand within 120 px of Aldric.
  The hand chance and lifetimes are in JSON.
- **Ambush beat:** 0.9 s, skippable with confirm. A toast line, then splash, hands and rings at the nearest
  water.
- **Debug:** F1 → Water has the zone overlay (red at 50%) and live sliders for the zone size, the multipliers
  and the shares.

**Battle presentation:**

- the graveyard arena with fog `#4A5A58` (`riverbank_tint`);
- drips at 2/s per Drowned;
- 1 px sway on a 1.2 s loop, no float bob;
- water spray on hits;
- `collapse_splash` death: an 8 px sink with a dither dissolve over 0.5 s, and a puddle ring;
- hand / net / curse icons on the hero cards and the turn order (`status_icons.gd`).
- There is no bestiary in this build, so no bestiary lines.

**Tests:**

- `test_drowned.gd` (15) covers grasp, net, Cut Free, the Gaff, Retch, the Dirge, Absolution and the AI.
- `test_water_encounters.gd` (9) covers:
  - the zone at the lake shore, a far meadow, the marsh and Stonebridge;
  - the multipliers;
  - 10,000-roll shares within ±2%;
  - the bridge roll once per crossing, at 5% / 12%;
  - safe places never firing.
- **289 / 289** pass; the export check is OK.

**Balance:** `handoff/reports/water/drowned/BALANCE.md`.

- The handoff numbers won every group 100%, so the Drowned were buffed:
  - Drowned: HP 64 → 282, Attack 20 → 88;
  - Fisherman: HP 92 → 230, Attack 26 → 65.
- A level-4 party now wins 90.7% at danger 2 and 69.8% at danger 3 (500 battles per group).
- Danger 1 (a danger-0 shore at night) stays a 100% win even at level 1.
- **Captures:** `handoff/reports/water/drowned/`: night lurk at the lake, the bridge ambush beat, three Drowned
  and a Fisherman with the icons, the death splash, the zone overlay.

## The in-game sidebar (sidebar handoff)

A menu rail on the left edge in exploration, opening to Profile, Map and Settings. Prompt:
`CLAUDE_CODE_PROMPT_sidebar_menu.md`; notes: `README_sidebar.md`.

**Assets and data:**

- `godot/assets/ui/sidebar/{icons,frames,glyphs,maps}`, imported Nearest. Icons draw at 3× (72 px).
- `godot/data/design/sidebar.json` holds the hero sheets, the Ashford local map, `interiorsUseParentMap`, the
  settings defaults and the keys.
  - `SidebarData` (`core/data/sidebar_data.gd`) validates it with the other data, and fails loudly.
- `ui/theme/sidebar_theme.tres` comes from `handoff/tools/sidebar/build_theme.py`.
  - Panel, rail, card, tooltip, keycap, button and glow styles.
  - Every colour of the prompt sits under the `Sidebar` type.

**Scenes** (`godot/ui/sidebar/`):

- `Sidebar.tscn` is a CanvasLayer at layer 20: above places and the HUD, below the pause menu and dialogs (40)
  and the fade (50). It runs with `PROCESS_MODE_ALWAYS`.
- The panels are `ProfilePanel.tscn`, `MapPanel.tscn` and `SettingsPanel.tscn`, loaded on first use.
- Parts are scripts with `class_name` in `parts/`: key cap, badge, rail and nav buttons, pip and value bars,
  stat tile, skill card, map pin, segmented and cycle controls, block slider, setting row.
- `SidebarLogic` holds the rules as static functions, so tests call them without nodes.

**When it shows:** only in exploration (Ashford and its interiors, Morlaine House, the world map), and only
while the player has control. It is hidden and won't open:

- during dialogue, choices, examine boxes and modals;
- during cutscenes and director mode (the prologue);
- while a battle starts (`busy_reason`), during the ambush beat and encounters;
- during transitions (`Router.busy`) and while a pause-layer menu or dialog is open;
- on the title, battle and Game Over screens.

**Rail:**

- At left 24, vertically centred, 116 wide.
- Emblem and "X MENU", then three 88×88 buttons with the key number.
- The hover tooltip has a 12 px pointer.
- Badges:
  - a gold chevron on Profile while a level-up is unseen (per hero, cleared when that hero's page is shown);
  - a red "!" on Map while the quest step changed (cleared when the Map opens).
- Level notices ("Elira reached level 4") show for 3 s, queued.
- The mouse works on the rail; it never takes keyboard focus.

**Open state:**

- X / Esc / Start, a rail click, 1 / 2 / 3, or M (opens the Map on the World tab).
- Opening pauses the tree (clock, walking, encounter steps, NPCs). The dim is 0.74.
- The nav slides in from −24 px and the panel fades in over 0.12 s; both are instant with Ambient motion Off.
- Side nav: brand, MENU buttons with sub-lines, PARTY rows (HP from the battle derivation), the LOCATION box,
  key hints.
- Focus: the nav and the panel.
  - Right / Z enters the panel; Cancel in the panel returns to the nav; Cancel on the nav closes.
  - Q / E (LB / RB) switch tabs.
  - Reopening returns to the last panel (saved).

**Profile:**

- Tabs for the heroes.
- Left: the sprite at 3× with the name, role and tagline.
- Middle:
  - vitals: Level / EXP, HP, resource pips, Faith ×10, Corruption ×10 scaled from 100;
  - the 2×2 stat tiles with the ratings, the badge tag, the weak point.
- Right: skills in battle-menu order with cost, type or SELF tags, then passives; it scrolls.
- Every number comes from `BattleState.for_party`, the derivation a battle uses.
- `skills.json` gained the missing descriptions.

**Map:**

- **Local tab:**
  - the local map at 1:1 in a 6 px `#3A3530` frame;
  - numbered pins, exits, and YOU (scene coordinates projected × 0.261072);
  - interiors show YOU at their door on the parent map, with "(inside)";
  - the quest marker sits on the exit `questExits` names for the step's target, else the exit whose
    `worldSpawn` is nearest the target. The Morlaine step lands on `gate_east`;
  - the PLACES list (nearest place highlighted) and the LEGEND;
  - the objective strip with the main quest and the active side quests;
  - the cursor snaps within 24 px;
  - Z sets or clears a marker. It is saved in scene pixels and also bobs in the world.
- **No local map** (Morlaine House, the world map): the Map opens on World, with Local greyed and the tooltip
  "No local map yet".
- **World tab:**
  - the overview fitted to 1120 px;
  - discovered locations, the quest target and YOU;
  - the route on the world map, and travel to a discovered rest point (with a confirm);
  - "None yet" before anything is discovered;
  - in the manor, a "House plan" button opens the old manor map.

**Settings:**

- One store, `user://settings.cfg` (version 2; a version-1 file is converted). Defaults come from
  `sidebar.json`. Every change applies and saves at once.
- The title Options menu uses the same store, so there is one Ambient motion key.
- **Audio:** block sliders on the Master, Music, SFX and Ambience buses (0 mutes).
- **Display:**
  - window mode;
  - pixel scale (auto or a whole number up to what fits);
  - Ambient motion;
  - screen shake (battle shake off);
  - brightness (the game view only, ±25%).
- **Gameplay:**
  - text speed (×0.5 / ×1 / ×2);
  - battle animations (Fast = 1.6× the battle timeline);
  - danger warnings (lurk signs and the ambush beat);
  - language (en, through `tr()`).
- **Controls:** read only, from the InputMap.
- **Footer:**
  - a help box for the focused row;
  - Restore defaults, with a confirm;
  - Quit to title: "Return to the title screen? Progress since your last save will be lost.";
  - Back.

**Input** (`project.godot`):

- `menu_toggle` (X, Esc, joy Start), `menu_profile` 1, `menu_map` 2 / M, `menu_settings` 3, `tab_prev` Q / LB,
  `tab_next` E / RB.
- X joined `cancel` and Z joined `confirm`.
- The pause menu moved to `pause_menu` (P, joy Back). It also still opens where the sidebar does not exist,
  through Esc.

**Save:** a `ui` section holding:

- `seen_levels`, `notified_levels`, `seen_quest_step`;
- `map_markers`, `sidebar_last_panel`, `map_tab`.

Older saves get the defaults, with no badges for levels reached before the update. The save version stays 2.

**Tests:** `test_sidebar.gd` (19):

- Profile equals the battle at levels 1 / 3 / 10, and skills follow battle-menu order with descriptions;
- corruption pips;
- the level and quest badges appear and clear, notices show once, the seen state is saved, and old saves
  load;
- the Morlaine step marker lands on `gate_east` (with and without `questExits`);
- `chapel_door` projects within 4 px of (246, 424), and interiors use their door;
- `sidebar.json` validation;
- settings persist, drive the buses, keep one Ambient motion key, and convert a version-1 file;
- opening stops walking, the clock, encounter steps and NPC animation;
- it can't open in battle, cutscene, director mode, dialogue, transition or outside exploration;
- keys and Cancel move between the nav and the panel;
- markers are set and cleared.

**308 / 308** pass, and the export check is OK.

**Captures:** `handoff/reports/sidebar/` at 1920×1080:

- the closed rail with the Map tooltip and a level notice;
- Profile for Aldric and Malachai;
- the Map, Local and World;
- Settings with Ambient motion focused;
- the Map inside Morlaine House.

They were compared with `handoff/reference/sidebar/`; see the report, §3.

## The Thief (thief handoff)

A human enemy in Ashford at night. Prompt: `CLAUDE_CODE_PROMPT_thief.md`; notes: `README_thief.md`.
Balance: `reports/thief/BALANCE.md`. Captures: `reports/thief/`.

**Assets:** the battle sprite and portrait, and the two town sprites (sneaking and lantern open).
- They live in `godot/assets/{battle/sprites,battle/portraits,sprites/npc}`.
- They are imported Lossless, without mipmaps, and drawn Nearest.
- The handoff's `reference/` and `tools/` were copied to `handoff/reference/thief/` and `handoff/tools/thief/`.

**Data** was merged into the existing files, with no second schema:
- `enemies.json` has `thief`:
  - `unholy: false`, `tags: ["human"]`;
  - the actions Quick Cut, Pilfer, Lantern Flash and Hidden Blade;
  - the `flee` block (Smoke and Run) and the `mercy` block.
- `balance.json` has the `dazzled` status.
- `sprites.json` has `thief`.
- `items.json` has `keyItems` with `chapel_silver_candlestick`.
- `quests.json` has `q_stolen_silver`, with `startWhen` and `reward`.
- The new `town_thief.json` holds the town rules.
- `ThiefData` validates all of it.

**Battle** (`BattleState`, `EnemyAI`, `BattleTimelines`, `BattleUI`):
- **Holy skills on the living:**
  - Holy Water (the `smite` skill) and Wrath of Heaven have no target among the living. The menu shows
    "No effect on the living."
  - The Rite of Exorcism can be used on a human. It finds nothing to cast out ("He is not possessed."), refunds
    its Devotion, and the turn is still spent.
- **Pilfer** steals one random consumable, never a key item. At 2 held items or with an empty bag it falls back
  to Quick Cut. The stolen item's icon floats over him (`LootMarks`).
- **Lantern Flash** inflicts `dazzled` (physical; Faith does not resist it). It pushes the next turn back by
  20% of a turn and ends after that turn. It has a 2-turn cooldown. The flash is 2 hard Bayer frames of
  `#F2B65A` (shader `flash_dither`).
- **Hidden Blade** strikes the back row; Brace takes it.
- **Smoke and Run** starts when he holds loot or is at ≤35% HP:
  - first a wind-up turn: the tell line, plus a fleeing mark over him and on his turn-bar portrait;
  - Pinning Shot, a stun or domination breaks the wind-up;
  - otherwise he escapes at his next turn in a puff of 1 px smoke. His items are lost and he gives no EXP;
  - if the last one escapes, the battle ends "The Thief escaped.", with no victory panel.
- **Mercy** fires once, at ≤20% HP, ahead of fleeing:
  - the knife drops (the sprite sinks 2 px) and a dialogue box shows his line;
  - Aldric chooses if he stands, otherwise the first hero standing: "Spare him" or "Finish it";
  - Spare: he leaves, his items return, no EXP;
  - Finish: he dies, with EXP and his items recovered.
- **Defeat:** "Recovered: …".
- **Ambush:** every hero acts before any enemy, under an "Ambush!" banner.
- The arena `ashford_street` falls back to the graveyard.

**Town** (`TownThief`, `scenes/explore_baked/town_thief.{gd,tscn}`; `ThiefRules`):
- **When he appears:** in Ashford at night or midnight, after `prologue_done`, while `thief_gone_tonight` is
  unset. He starts at the route point farthest from the player.
- **Patrol:** storeroom, then cottage, then library, using the player's A* on the walk grid.
  - He waits 2–4 s at each point and walks at 0.55× Aldric's walk.
  - While moving he bobs 1 px every 0.25 s, and he flips when moving left.
  - He is depth-tested and sorted with the NPCs.
- **Vision:** a 100° cone, 384 units long, blocked by wall cells.
- **Spotted:** he switches to the lantern sprite and a "!" shows for 0.5 s. He then runs to the nearest gate at
  1.15× walk speed (Aldric runs at 1.8×), where "He's gone into the dark." shows.
- **Caught** (within 40 units): if he hadn't seen the party, the battle starts as an ambush.
  - The group size comes from `groupByNight`, by night index.
- **Glow:** a Bayer-dithered patch under his lantern: 10 px at alpha 0.3, or 14 px at 0.35 once spotted.
- **Night bookkeeping:** `GameState.advance_hours` clears `thief_gone_tonight` at 06:00 and counts nights since
  the prologue (`thief_dawns`). Every thief battle sets `thief_gone_tonight`.

**Candlestick and quest:**
- The first thief dealt with yields the Silver Candlestick, once only (`candlestick_found`).
  - If he was killed, it is "Found: Silver Candlestick" and goes into the bag; The Stolen Silver starts.
  - If he was spared, he returns it himself (`candlestick_returned_by_thief`). The altar beat plays the first
    time the party enters the chapel.
- **Chapel altar** (`altar` in `town_thief.json`): returning the candlestick plays Malachai's line. If he is not
  in the party, a voice from the sacristy says it instead.
  - It completes the quest, and quest rewards now pay out: 2 Holy Water.
- **Counters:** `thief_spared` and `thief_killed` (the latter for "Finish it" only). These are a hook for
  Aldric's arc; there is no Faith or Corruption change.

**F1 · Thief:** spawn him; a battle with ×1, ×2 or ×3 (with or without ambush); force mercy; show the vision
cone and route; start a new night.

**Tests:** `tests/test_thief.gd` (27 tests). The whole suite passes: 335/335.
- **Balance:** `tests/tools/sim_thief.gd`, not part of the suite. It changed the handoff's numbers:
  - hp 48 → 384;
  - attack 18 → 120;
  - Pilfer weight 2 → 1.

## Bandits and hooligans (humans handoff)

Four human enemies. Prompt: `CLAUDE_CODE_PROMPT_bandits_hooligans.md`; notes: `README_humans.md`.
Balance: `reports/humans/BALANCE.md`. Captures: `reports/humans/`.

**Assets:** four battle sprites (128×128) and portraits (24×24), and the two town sprites
(`npc_hooligan.png`, `npc_brawler.png`).
- They live in `godot/assets/{battle/sprites,battle/portraits,sprites/npc}`.
- They are imported Lossless, without mipmaps, and drawn Nearest.
- The handoff's `reference/` and `tools/` were copied to `handoff/reference/humans/` and `handoff/tools/humans/`.

**Data** was merged into the existing files, with no second schema:
- `enemies.json` has `bandit`, `bandit_crossbow`, `hooligan` and `brawler`:
  - `unholy: false`; `tags`: `["human", "bandit"]` or `["human", "townsfolk"]`;
  - `prefersRow: "back"` (crossbowman, brawler) places them in the back row (`World2Rules.formation_slots`,
    which also reads it for the wraith now);
  - `passives`: `gang_up`, `lose_heart`, `stagger`;
  - action fields: `windup`, `breakWith`, `tell`, `lockTargetOnWindup`, `thenReload`, `auto` (Reload),
    `breaksGuard`, `statusChance`, `oncePerBattle`, `onlyBelowHpPct`, `healPctMaxHp`, `nextHitBonusPct`.
- `balance.json` has the `shaken` and `bleeding` statuses. The Health Potion and Greater Health Potion remove
  bleeding (`removesStatus`).
- `skills.json`: Aldric's `lords_command`; Absolution also cleanses `bleeding`.
- `sprites.json` has the four sprites.
- `world2.json` has `encounters.bandits`.
- The new `town_hooligans.json` holds the gang rules.
- `HumanData` validates all of it.

**Battle** (`BattleState`, `EnemyAI`, `BattleTimelines`, `BattleUI`, `LootMarks`, `StatusIcons`):
- **Holy-only effects** do nothing to any of them, as with the Thief.
- **Sundering Chop** (Road Bandit):
  - a one-turn wind-up with the tell and a wind-up icon (over him and on his turn-bar portrait);
  - then 1.6×, and it breaks Guard (the blow is not halved);
  - Pinning Shot (interruptsChannel), a stun or domination breaks it.
- **Roar:** shaken, which pushes the hero's next turn back by 15% of a turn. Cooldown 3.
- **Aimed Shot** (Bandit Crossbowman):
  - it prefers the back row; the wind-up locks the target;
  - the tell names the hero; a red crosshair hangs over him and on his card;
  - then 1.7×. Brace takes it. Pinning Shot, a stun or domination breaks it and the crosshair comes off;
  - the next turn is Reload ("…cranks his crossbow"). Reload is never picked at random.
- **Gang Up** (Hooligan): +50% on a hero another hooligan hit since this one's previous turn. The AI swarms
  that hero.
- **Lose Heart:** once half or more of the townsfolk are down or gone, each one left has a 30% chance to run at
  the start of his turn. A runner gives no EXP and counts as sent home. A 1 px dust puff, then he runs off left
  with a Bayer fade.
- **Broken Bottle** (Tavern Brawler): 30% to cause bleeding: 5% of max HP at the end of the victim's own turn,
  for 3 turns. A new cut refreshes it; it never stacks.
- **Another Round:** once, below 70% HP; he heals 20% of max HP and his next hit does +30%.
- **Stagger:** 15% of his actions fail ("…stumbles and nearly falls over").
- **Lord's Command** (Aldric, 1 Resolve):
  - shown only when a townsman is in the battle;
  - every townsman at or below 50% HP drops his weapon and goes home: no EXP, counted as sent home;
  - a 2-frame gold flash on Aldric and a gold "!" over each townsman sent home; they walk off together
    (0.6 s);
  - when none remain, "The crowd scatters." ends the battle (outcome `scattered`), with no fanfare.
- **Hit sparks:** `blood_small` and `glass_spark` (`#4A8A5C` / `#9ACAA8`).
- **Death:** `collapse` (a 6 px drop over 0.4 s, then a Bayer fade).
- **Counters:** `townsfolk_sent_home` and `townsfolk_killed`. These are a hook for Aldric's arc; there is no
  Faith or Corruption change.

**Bandits on the roads** (`HumanRules`, `WorldScene.encounter_target`):
- A fight on a road or paved cell, in a region not in `noRegions` and with danger ≥ 1, is a bandit group from
  `pools[danger]` with probability `share[time of day]` (45% by day, 40% at dusk, 25% at night, 20% at
  midnight).
- **Order with the water rule:** the near-water (and bridge) drowned rule chooses first. The bandit rule
  applies to the fights it leaves.
- One of the bandits' lines shows as a toast during the ambush flash and in gold in the battle log.
- Arena `road`; the graveyard stands in.

**Hooligans in Ashford** (`TownGang`, `scenes/explore_baked/town_gang.gd`; `HumanRules`):
- **When:** Ashford, at night or midnight, after `prologue_done`, from night 2 (the Thief's night index),
  once a night. `hooligans_gone_tonight` is set after any meeting and cleared at 06:00.
- **Who:** `gangByNight` (night 2: two hooligans; night 3: two hooligans and the brawler; night 4 and later:
  one of two gangs at random).
- **Where:** `standOffsets` from `tavern_door`, moved along the street until at least 40 units from every exit.
  Never in interiors; they do not move or act during cutscenes, dialogues or menus.
- **Idle:** each bobs 1 px on its own 0.6–0.9 s cycle; hooligans raise the club for 0.3 s every 3–6 s; they
  face Aldric within warnUnits.
- **Bark** within warnUnits (192), at most once every 4 s, in a speech bubble.
- **Charge** within chargeUnits (112), or when Aldric runs within 192, at 0.9× walk. Contact starts the battle
  under a "Brawl!" banner: hooligans in front, the brawler behind while there is room.
- **Talk** within talkUnits ("E · Talk"):
  - first the recognise line;
  - "Go home…": without a brawler they say sorry and walk off to the nearest town gate (all counted as sent
    home); with a brawler, his refusal and the brawl;
  - "Have it your way.": the brawl.
- Arena `ashford_street`; the graveyard stands in.

**F1 · Humans:** a battle with any bandit pool formation or any gang; spawn the gang; force the next stumble;
show bandit road cells on the world map; start a new night.

**Saves:** `hooligans_gone_tonight`, `townsfolk_sent_home` and `townsfolk_killed` are flags, so saves keep
them. Gang positions are not saved.

**Tests:** `tests/test_humans.gd` (29 tests). The whole suite passes: 364/364.
- **Balance:** `tests/tools/sim_humans.gd`, not part of the suite. It changed the handoff's numbers to HP ×4 and
  attack ×3.5 for all four (bandit 288/91, crossbowman 176/84, hooligan 160/70, brawler 256/77).
