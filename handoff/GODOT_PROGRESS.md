# The Ashen Vow, Godot build: progress notes

Running notes kept per milestone, for the final report. The project is `godot/` (res://);
the handoff's docs, references and tools stay in `handoff/`.

## How to check

- Tests: `cd godot && ./run_tests.sh` (GUT, headless).
- Capture: `xvfb-run -a godot --path godot --resolution 1920x1080 -- --capture=<name> '--place=<json>' [--state=<json>]`
  writes `user://captures/<name>.png`; compare with
  `python3 handoff/tools/compare_capture.py <capture> <reference> --tol 24 --out diff.png`.
- Scripted run: `xvfb-run -a godot --path godot --resolution 1920x1080 -s res://tests/tools/drive.gd -- --steps=<file.json>`
  (steps are listed at the top of `tests/tools/drive.gd`; start with a `go`). Note: it uses the real `user://` saves.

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
