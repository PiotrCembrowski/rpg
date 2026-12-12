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
