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
