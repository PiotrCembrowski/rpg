# Task: make the expanded world map explorable on foot (Godot 4.8)

You are working in the existing **Godot 4.8 / GDScript** project of THE ASHEN VOW. It was built from `CLAUDE_CODE_PROMPT_godot.md`, which is still the main spec.

This prompt **replaces section 11 (the world map)** of that spec. The old world map was a 1920×1080 picture with point-to-point travel. The new one is the **expanded world map** (3840×2160), and the player **walks on it as Aldric**:

- He follows roads, crosses bridges and pushes through forest and marsh.
- He is hidden behind trees, walls and church towers.
- He enters places by walking up to them, and meets monsters in the wild.

It works like the Ashford town scene (section 10 of the Godot spec), at a smaller scale. **Reuse that code; don't write a second engine.**

Implement it in the project. Don't just describe it. Read the existing code first and follow its conventions. Where this prompt names something that differs in the project, use what is there and say so in your report.

---

## 0. What is in this handoff

```
godot/assets/world2/
  bg_chunks/bg_{row}_{col}.png     the map art, 3840x2160, cut into 512 px tiles (8 x 5)
  depth.bin                        uint16 LE, 3840x2160: depth = x + y + z of the visible surface, 0 = sky
  walk.png                         1024x1024 top-down grid, 4 world units per cell, 255 = walkable
  terrain.png                      same grid, terrain code per cell (0 blocked, 1 road, 2 open, 3 forest, 4 marsh, 5 bridge, 6 paved)
  floor.png                        same grid, ground height (world units) per cell
  water_mask.png                   3840x2160, white = water / marsh water (for shimmer)
  overview_1920x1080.png           the map at half size, for the full-map screen (M)
  aldric_map_walker.png            80x96 sheet: 16x24 frames, feet on row 22; rows down/left/right/up, cols idle + 4 walk frames
godot/data/world2.json             everything else: projection, grid rules, terrain speeds, player, camera, lights,
                                   locations with triggers, spawn points, regions with danger, encounter pools, time, overview
reference/world2/
  world2_art_3840x2160.png         the art as it must look in game (no UI)
  world2_walk_debug.png            walkable cells drawn on the art in colour: road yellow, open green, forest dark green,
                                   marsh blue, bridge pink, paved white. Also shows location triggers (red ellipses) and spawns (cyan).
  world_map2_board_with_ui.png     the design-canvas board: banners, legend, objective, route (the full-map screen look)
  aldric_map_walker_x6.png         the walker sheet enlarged
tools/                             the generator scripts (outside res://, never imported)
```

Copy `godot/` into the project root. **Keep the old world map** (`res://data/world.json`, `res://assets/world/`) on disk, but remove it from `data/scenes.json` and from the game flow. Don't delete it.

---

## 1. Coordinates (exact)

- **World units.** `x` and `y` lie on the ground and `z` points up. On the map art, 1 unit = 1 px.
- **World → map pixel:**
  ```
  sx = x - y + 1920
  sy = (x + y) / 2 - z - 944
  ```
- **Map pixel → world at a known height `z`** (for clicks):
  ```
  a = sx - 1920
  b = sy + z + 944
  x = b + a / 2
  y = b - a / 2
  ```
- **Walk grid.** Cell `(col = floor(x/4), row = floor(y/4))`. The grid is 1024×1024, covering world `[0, 4096)` on both axes.
  - Read `walk`, `terrain` and `floor` with `(load(path) as Texture2D).get_image()`. They are imported Lossless, so this works in exported builds.
  - Convert each to a `PackedByteArray` once (`Image.FORMAT_L8`), then index it with `row * 1024 + col`.
- **Depth** is read exactly as in the baked scenes: `FileAccess.get_file_as_bytes` then `decode_u16`.

---

## 2. The `WorldScene` (new place type `"world2"`)

Add `"world2": {"kind": "world_explore", "json": "res://data/world2.json"}` to `data/scenes.json`. Make the Router handle the target `{"world": {"spawn": "<spawn id>"}}`, plus `{"world": {"pos": [x, y, z]}}` for loading saves.

**Build it from the BakedScene pieces you already have:**

- chunked background
- depth-tested actor shader (per-actor RG8 depth crop)
- contact shadow
- light tint from `ambient.lights`
- camera with lag

Share that code; don't copy it.

**Stage:**

- A `PixelStage` of **960×540**, so the art draws 1:1 at 2× on a 1080p screen and 4× at 4K.
- **Camera:** follows the player's screen point with `camera.follow`. It only moves once the player leaves the dead-zone rectangle `camera.deadzone` around the centre. It is clamped to 0–3840 × 0–2160 and rounded to whole pixels.
- Godot culls the chunk sprites outside the view by itself.

---

## 3. The player on the map

**Sprite:** the frames come from `player.sheet`.

| Frame | Index |
|---|---|
| idle | 0 |
| walk | 1–4 |

- Walk frames play at `player.fps` (8) × the current speed factor.
- **Rows:** down, left, right, up.
  - On screen, *down* is world `+x +y`, *up* is `−x −y`, *left* is `−x +y`, *right* is `+x −y`.
  - Pick the row from the movement direction projected on screen. Diagonals use the nearer of the four.
- The sprite's top-left is `round(sx − 8)`, `round(sy − 22)`, with feet on row 22.
- The contact shadow is a 9×3 ellipse, multiplied, and depth-tested like the sprite.

**Movement (keyboard and gamepad):**

- Use the same screen-to-world mapping as the town: up = `(−1,−1)/√2`, right = `(+1,−1)/√2`, and so on; diagonals sum the two.
- **Speed:** `player.walkSpeed` (56 units/s), × `runMult` while holding Run, × the speed of the terrain under the feet (`terrain` table).

**Collision:**

- The player is a circle of radius `player.radius` (3) against non-walkable cells. Resolve x and y separately so he slides along edges.
- A move into a neighbouring cell is allowed only if the floor difference is within `walk.stepUp`. Use `walk.stepUpPaved` when both cells are road, bridge or paved, or when either cell is marsh.
- Marsh cells carry floor 18, wading level.

**Height:** ease `z` towards the cell's floor over 80 ms. Bridges and stairs have their own floor values in the data.

**Click to move:**

1. Turn the click into world coordinates on the floor. Do it iteratively: start with `z` = the player's `z`, look up the floor at the resulting cell, and repeat twice.
2. Path-find with `AStarGrid2D` over the 1024² grid.
   - Set the solid cells from `walk`.
   - Set `set_point_weight_scale` to `1 / speed` of the cell's terrain, so roads are preferred.
   - Use diagonal mode `ONLY_IF_NO_OBSTACLES`.
3. Smooth the path with line-of-sight checks on the grid, then walk it.
4. Show the gold move marker from the flat scenes at the target.

**Terrain feedback:**

- **Forest** (`occluded: true`): the depth test hides Aldric under the canopy. Wherever a sprite pixel is hidden, draw it instead as a dithered dark silhouette, every other pixel in `#0E0C10` at 70%, so the player never loses him. Do this in the actor shader with a uniform `silhouette_when_hidden`, on for the world map only.
- **Marsh** (`wading: 4`): don't draw the bottom 4 sprite rows. Draw a 2-pixel ripple ring (`#9AB0C4`, 60%) at the feet that expands every 0.6 s while moving.
- **Footstep sounds** play by terrain through the Audio hooks. There are no audio files yet.

---

## 4. Locations, spawns and regions

**Locations** (`locations[]`):

- Each has a `trigger` (a world `center` [x, y, z] and a `radius`), plus `name`, `subtitle`, `kind`, `icon`, and the optional `enter`, `panel`, `examine`, `rest` and `shop` fields.
- **When Aldric's feet are inside a trigger:** show the `InteractPrompt` above him, e.g. "E · Enter Ashford" or "E · Look around: Fallen Shrine".
- **`interact` does:**
  - **`enter.scene`:** goes to that scene.
    - Ashford uses `spawnFromGate`. Pick the town gate whose world spawn (`ashford_gate_church` / `_east` / `_south`) is nearest to Aldric, and arrive at the matching town gate spawn (`gate_church` / `gate_east` / `gate_south`).
    - The Undercroft arrives at its start point.
  - **`enter.manorNode`:** enters Morlaine House at that node, which is `E1`. This completes the quest step `road` of `q_ashen_vow`.
  - **`panel`:** opens a location panel in the UI layer, styled like the world-map banners. It shows the name, subtitle, `examine` text and actions:
    - **Rest** (if `rest`): heal the party, set the time to the next 06:00, autosave.
    - **Shop** (if `shop`): placeholder, "The trader has nothing to sell yet."
    - **Leave.**

**Spawns** (`spawns{}`) are named world positions:

| Spawn | Used when |
|---|---|
| `ashford_gate_church`, `ashford_gate_east`, `ashford_gate_south` | leaving Ashford through each town gate (wire each gate exit in `assets/scenes/baked/ashford/scene.json` to them) |
| `undercroft_stairs` | leaving the Undercroft |
| `morlaine_gate` | leaving Morlaine House through link `W` |
| `new_game_after_prologue` | the prologue's `road_to_manor` exit |

Update those exits to target `{"world": {"spawn": …}}`.

**Regions** (`regions[]`) are world polygons with a `name` and a `danger` of 0–3. They are checked in order, and the last one, "The Wilds", is the fallback.

- When Aldric enters a different region, show the `LocationCard` with its name. Debounce it: the new region must hold for 0.5 s.
- **Discovery:**
  - The first time a location's trigger is entered, store it in `GameState.flags["discovered"]` and show the toast "Discovered: <name>".
  - Undiscovered locations don't appear on the full map (section 6).

---

## 5. Encounters in the wild

- Every `encounters.rollEveryUnits` (48) world units walked, roll.
  - Chance = `encounters.base × region danger × terrain.encounter`.
  - Never roll in danger-0 regions, on bridges, inside a location trigger, in UI or cutscenes, or during `graceSeconds` (6) after arriving or after a battle.
- **On a hit:**
  1. Stop Aldric.
  2. Show a 0.4 s flash: a white silhouette pulse on the player, plus a dithered screen tint.
  3. Go to battle with a random formation from `encounters.pools[danger]`, using the graveyard arena.
  4. After a win, return to the same world position.
  5. After a defeat, show Game Over. Fleeing also returns to the position.
- The debug menu gets a toggle to turn encounters off and a slider for the rate.

---

## 6. HUD and the full-map screen

**HUD** (UI layer, small, never covering the middle of the screen):

- **Top-left:** the region name and the time of day ("Night · 01:40").
- **Top-right:** a compact current-objective panel, from the active quest step.
- **Bottom-centre:** a controls hint that fades after 6 s of no input: "E Interact · M Map · Tab Quests · Shift Run".

**Full-map screen** (`map` action, M; and from the pause menu):

- Draw `overview_1920x1080.png` (the art at half size) in the UI layer, fitted to the window with linear filtering. This is the one place filtering is allowed, because it is an overview.
- **Overlay, styled exactly like `reference/world2/world_map2_board_with_ui.png`:**
  - the compass
  - the legend (Main Quest, Side Quest, Ancient, Dungeon, Shop, Rest Point)
  - the title cartouche and the scroll
  - parchment banners for **discovered** locations, at `labelScreen × 0.5`
  - the "YOU ARE HERE" portrait pin at Aldric's map pixel × 0.5
- **Objective route:** a dotted gold line along the path `AStarGrid2D` finds from Aldric to the objective target (the trigger of `world2.objective[quest] → location`). Simplify it to about 40 points.
- **Fast travel:** selecting a discovered location that has `rest: true` offers "Travel here". It costs time (path length × `time.hoursPerUnit`) with no encounters, then arrives at the nearest walkable cell beside the trigger.
- Esc or M closes the screen.

---

## 7. Ambient life (subtle, on top of the baked art)

- **Water shimmer** from `water_mask.png`, as in the old spec: single pixels brightened along slow diagonal bands, about 0.5% of water pixels lit at once.
- **Light flicker:** for warm lights in `ambient.lights` that are inside the view, a dithered glow whose strength follows slow noise, ±40%. Red lights pulse over 3.2 s.
- **Bats:** 10 bats circling Morlaine, using `ambient.bats` (the 7-pixel shape from the old spec).
- **Smoke:** the chimney smoke is already baked in. Optionally add 2–3 drifting puffs per `ambient.smoke` point. Keep it subtle.
- **Light on Aldric:** the tint from `ambient.color` and the nearby lights, using the town formula. Torches and windows light him as he passes.

---

## 8. Time, saving, story wiring

- **Time:** walking advances the clock by `time.hoursPerUnit` × distance. Resting and fast travel set or advance it.
- **Saving:** a save on the world map stores `{"world": {"pos": [x, y, z], "facing": "down"}}`.
  - Autosave on arriving at the world map, after battles, and every 2 in-game hours of walking.
  - Manual save works from the pause menu.
- **After the prologue's `road_to_manor`:** the caption "First light", time 06:00, arrive at `new_game_after_prologue`. The objective is "Follow the road to Morlaine House. Reach his gate before dusk."
- **Morlaine:** the front door opens only after dusk (the existing lock). The estate gate at E1 works at any time.

---

## 9. Tests (headless, project runner)

**Data:**

- `world2.json` validates.
- Every location trigger centre and every spawn is on a walkable cell.
- Every trigger and spawn is reachable from `ashford_gate_east`. Use a BFS that applies the exact step rules.

**Maths:**

- The world → pixel → world round trip at a known `z`.
- Click-to-floor converges in 3 iterations on 10 sample points taken from `floor.png`.

**Movement:**

- Collision slides along a wall.
- The step rule blocks a 7-unit step on open ground but allows it on paved ground.
- Terrain speed factors apply.
- The A* path prefers road over forest when both are possible.

**Encounters:**

- No rolls in danger 0, on bridges or during the grace period.
- The roll frequency over 10,000 simulated units matches the formula within 10%.

**Flow:**

- Ashford gates go to the world, and the world goes back to Ashford at the nearest gate.
- The Undercroft and Morlaine (E1) round-trip.
- A save on the world map loads at the same position.

**Visual check** (capture mode from the Godot spec):

- The world map with no player and no UI, compared against `world2_art_3840x2160.png` crops at four camera positions using `tools/compare_capture.py`. Differences should come only from shimmer and flicker.
- A capture of Aldric standing behind the Saint Jude's tower and inside the Splitwood, to show the silhouette.

**Performance:** 60 fps while walking across the whole map on a mid-range laptop. Depth crops rebuild only when the player moves.

---

## 10. Milestones

| # | Milestone | Done when |
|---|---|---|
| W1 | `WorldScene`: chunks, camera, projection, walk grid, player movement and collision, floor heights, walker animation | Aldric walks every road in `world2_walk_debug.png` and can't leave the coloured area |
| W2 | Depth test, forest silhouette, marsh wading, light tint, shadow | he hides behind the church, keep, ruins and trees exactly where the art says |
| W3 | Locations, prompts, panels, rest and shop placeholders, regions with cards, discovery, spawns, and every scene connection | all round trips work |
| W4 | Encounters and battle return, time of day, saves | a full loop: Ashford → walk → battle → Morlaine E1 → back |
| W5 | HUD, full-map screen with route and fast travel, ambient life, tests, export check | the tests pass and an exported build plays the loop |

Report after each milestone: what you built, the files, the test results, and every assumption.

---

## 11. Known limits (don't invent content)

- **The walker is a placeholder:** 16×24, one front, back and side pose with a 4-frame step. Final walker art comes later, in the same sheet layout.
- **Night only:** the map art has no day or dusk versions yet. Don't tint it by time.
- **The walk grid is generated:** a few blocked cells may sit at forest edges or in odd corners. If you find a spot where the art clearly shows a path but the grid blocks it, list it in the report instead of editing the PNG by hand. The generator (`tools/voxel_generator/worldmap2.py walk I J` and `export_world2.py`) regenerates the grid.
- Interiors for the Watcher's Keep, the Drowned Ruins, the Splitwood and the Marsh don't exist yet. Their locations open panels only.
