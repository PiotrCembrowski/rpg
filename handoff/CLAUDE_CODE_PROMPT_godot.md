# Task: build THE ASHEN VOW in Godot 4.8

You are building **THE ASHEN VOW**, a Catholic dark-fantasy pixel-art RPG, as a new **Godot 4.8** project in **GDScript**.

This replaces the earlier web plan. Six earlier prompts targeted a browser stack (TypeScript, Canvas or Phaser). Their designs still hold: the look, the layouts, the timings and the rules. Their technology does not.

This document restates every one of those systems in Godot terms. It is the single source of truth. The old prompts are kept in `docs/legacy_web_specs/` only for numbers that are too long to repeat here; each section below names the file it draws on. **Where this document and a legacy spec disagree, this document wins.**

## The game in one paragraph

- **Setting.** Ashford is a small town of about 200 people. Its lord is **Aldric**, a knight and the main character. For three nights the dead have risen from Ashford's graves.
- **The prologue.** **Father Malachai** rings the chapel bell and gathers Aldric, **Elira** (archer) and **Garron** (spearman). He tells them that a man calling himself the Count lives in the old Morlaine house and seems to be a vampire. Aldric swears the **Ashen Vow** to protect the town.
- **Exploration.** The player explores alone as Aldric: the town, its interiors, the world map, Morlaine House and its 55 locations, and the Undercroft beneath Saint Jude's.
- **Battles.** Turn-based, with all four heroes.
- **The core pillar: Faith, not Magic.** The heroes never cast spells. Faith is a permanent attribute that resists Hell's magic, and only Malachai performs divine rites (`docs/faith_system.md`).

---

## 0. Ground rules

1. **Engine and version.**
   - Use Godot **4.8**. 4.8 RC 3 shipped on 8 December 2026 and the stable release is imminent: use 4.8-stable if it is out, otherwise 4.8 RC 3.
   - Don't rely on APIs that are new in 4.8. The project should also open in 4.7.
   - If something fails on 4.8, check the 4.8 migration notes before working around it. 4.8 has breaking changes in core, GDScript and input.
2. **Code.**
   - GDScript only, statically typed (`var x: int`, typed arrays and dictionaries, `-> void`), with `class_name` on reusable scripts.
   - No C#, no GDExtension, no paid or closed add-ons. The only allowed add-on is a test framework (section 14).
3. **Art is final. Never resample, filter, recolour or "clean up" it.**
   - Import every PNG as Lossless with no mipmaps and Nearest filtering.
   - Never scale pixel art by a fraction, never rotate it, never blur it.
4. **Data is JSON and is the source of truth.**
   - Scene layouts, dialogue, the house graph, the world map and the battle rules all come from `res://data/**` and the `scene.json` files next to the art.
   - No dialogue or tuning number in code.
   - Validate on load, and fail loudly in debug builds with the file and field.
5. **Work in milestones (section 15).**
   - After each milestone the game runs, the tests pass, and you commit.
   - Report what you built, what you skipped and every assumption you made.
6. **Ask nothing you can find in the files.** When something is truly undecided, choose the simplest option that keeps the data-driven structure, leave a `# TODO(design):` comment, and list it in your report.

---

## 1. What is in this handoff

```
CLAUDE_CODE_PROMPT_godot.md      this file
godot/                           copy its CONTENTS into the Godot project root (res://)
  assets/fonts/                  PixelifySans.ttf (variable weight), Jacquard24-Regular.ttf, OFL licences
  assets/heroes/                 aldric/elira/malachai/garron.png (40×64, feet on row 60), heroes_sheet.png
  assets/ui/title_bg.png         320×180 title background
  assets/scenes/flat/            640×360 screen-space scenes (walk mask, prop cut-outs, light map):
      undercroft/  chapel_square/  manor_foyer/  manor_ballroom/  manor_library/
      manor_dining/  manor_chapel/  manor_bedroom/          (each: bg.png, prop_*.png, walkmask.png, lightmap.png, scene.json)
  assets/scenes/baked/           world-space scenes with per-pixel depth:
      ashford/  (bg_chunks/ 9×5 tiles of 512 px, depth.bin, walk.png, floor.png, scene.json)
      tavern/ chapel/ council/ library/ cottage/ storeroom/ herbalist/   (bg.png, depth.bin, walk.png, floor.png, scene.json)
  assets/sprites/npc/            ~56 px NPC sprites for the baked scenes; player_aldric_idle.png = the player placeholder there
  assets/maps/manor/             estate/ground/upper/basement.png (640×360 map art)
  assets/battle/arena/           graveyard_bg.png, graveyard_fog.png, vignette.png (640×360)
  assets/battle/sprites/         128×128 battle sprites (aldric, aldric_strike, elira, malachai, garron, skeleton, wraith, ghoul)
  assets/battle/portraits/       24×24 portraits
  assets/world/                  bg.png (1920×1080 world-map art, night), water_mask.png
  data/heroes.json               heroes, ratings, passives, title-screen positions
  data/scenes.json               registry: every scene id → kind + json path
  data/manor.json                Morlaine House graph: 59 nodes, edges, links (stairs, secrets), key items, rules
  data/cutscenes/prologue_chapel.json   the prologue script
  data/battle/formation.json     battle slots, demo encounter, Oath Strike demo numbers
  data/battle/sprites.json       battle sprite metadata: anchor, bounds, targetBox, lights, ground lights, shadows
  data/world.json                world map: locations, travel graph with road polylines, labels, ambient emitters, UI text
  data/design/faith.json         Faith, Devotion, Corruption, anchors, arcs (all constants)
  data/design/balance.json       physical combat, turn order, hero scaling, per-hero resources
  data/design/skills.json        per-hero commands and skills
  data/design/enemies.json       skeleton, ghoul, wraith
  data/design/items.json         consumables, holy relics, forbidden items
  data/design/quests.json        main quest + two placeholder side quests
  data/design/locks.json         lock text → condition (flags, items, time of day)
docs/faith_system.md             the design pillar in prose (read before section 12)
docs/legacy_web_specs/1_…6_*.md  the earlier web prompts (look, layout and timing numbers)
reference/<system>/              target images per system (see each section)
reference/world/world_map_board.html   the world-map UI as static HTML/CSS: exact positions, sizes, colours
tools/                           art generators and helpers (Python, C). Not part of the game build; keep them OUTSIDE res://
  compare_capture.py             diff a game capture against a reference image (section 14)
  preview_baked_scene.py         reference implementation of the baked-scene runtime rules (read it before section 10)
  voxel_generator/               renders Ashford, its interiors and the world map (worldmap.py, wmb.py, export_world.py)
  battle_sprites/  interior_kit/ generators for battle sprites and Morlaine interiors
```

**Path rules.**
- Inside a `scene.json`, file names are relative to that `scene.json`'s folder.
- Every other cross-file reference is an absolute `res://` path.
- `data/scenes.json` maps scene ids to files. Exits name either a scene id, `"world"`, or a Morlaine node id (such as `E1` or `G5`).

---

## 2. Project setup

### 2.1 `project.godot` (exact values)

| Setting | Value |
|---|---|
| `application/config/name` | `"The Ashen Vow"` |
| `application/config/features` | `PackedStringArray("4.8", "GL Compatibility")` |
| `application/run/main_scene` | `res://scenes/boot/boot.tscn` |
| `application/boot_splash/bg_color` | `#0B0A0D` |
| `display/window/size/viewport_width` / `viewport_height` | `1920` / `1080` (the **UI design size**, not the pixel-art size) |
| `display/window/stretch/mode` | `"canvas_items"` |
| `display/window/stretch/aspect` | `"keep"` |
| `display/window/stretch/scale_mode` | `"fractional"` |
| `rendering/renderer/rendering_method` | `"gl_compatibility"` (and `.mobile` the same) |
| `rendering/textures/canvas_textures/default_texture_filter` | `0` (Nearest) |
| `rendering/2d/snap/snap_2d_transforms_to_pixel` | `true` |
| `rendering/2d/snap/snap_2d_vertices_to_pixel` | `true` |
| `rendering/environment/defaults/default_clear_color` | `#050505` |
| `gui/theme/custom` | `res://ui/theme/ashen_theme.tres` |

- `[importer_defaults] texture`: compress mode **Lossless** (0), mipmaps off, `process/fix_alpha_border` off, `process/premult_alpha` off, `detect_3d/compress_to` disabled.
- After copying the assets, reimport them and check that no `.import` file uses VRAM compression.
- **Exports.** `export_presets.cfg` must have `include_filter="*.json, *.bin"`. JSON and `.bin` files are not imported resources, and Godot drops them from exported builds without this filter. Add a test that loads `data/scenes.json` through `FileAccess` (section 14).
- **Data images.** `walkmask.png`, `lightmap.png`, `walk.png`, `floor.png` and `water_mask.png` are data, not art. Read them with `(load(path) as Texture2D).get_image()`, which works in exported builds because they are imported Lossless. Never use `Image.load_from_file("res://…")`: it fails after export.

### 2.2 Folder layout

```
res://assets/…  res://data/…            (from the handoff, unchanged)
res://core/       autoload scripts, pure-logic classes (no nodes): data loading, pathfinding, rules
res://scenes/     .tscn + scripts per feature: boot/, title/, explore_flat/, explore_baked/, world/, battle/, cutscene/, manor/, ui/
res://shaders/    *.gdshader
res://ui/theme/   ashen_theme.tres, fonts (FontFile resources)
res://tests/      unit tests
```

### 2.3 Input map (add all of these to `project.godot`)

| Action | Keys | Gamepad |
|---|---|---|
| `move_up`, `move_down`, `move_left`, `move_right` | W A S D and the arrow keys | left stick (deadzone 0.25), d-pad |
| `run` | Shift | B (hold) |
| `interact` | E, Enter, Space | A |
| `confirm` | Enter, Space | A |
| `cancel` | Esc, Backspace | B |
| `menu` | Esc | Start |
| `map` | M | Back / Select |
| `quests` | Tab | Y |
| `legend` | Q | X |
| `next_target`, `prev_target` | Right/Left in battle (reuse the move actions) | d-pad |
| `debug_menu` | F1 (debug builds only) | – |
| `capture` | F12 (debug builds only) | – |

Mouse: left click = move, select or confirm; hover = highlight. Wrap menu navigation at both ends. Skip disabled items.

### 2.4 Autoloads (singletons), in this order

1. **`Data`**
   - Loads and validates every JSON file at boot and exposes typed accessors: `Data.hero("aldric")`, `Data.scene_entry("tavern")`, `Data.world()`, `Data.manor()`, `Data.faith()`, …
   - A loader helper `Data.read_json(path) -> Variant` uses `FileAccess.get_file_as_string` and `JSON.parse_string`.
2. **`Settings`**
   - Stored in `user://settings.cfg` (ConfigFile).
   - Fields: music volume (0–10), SFX volume (0–10), fullscreen, pixel scale (`auto` | 2 | 3 | 4 | 5 | 6, the maximum integer scale for pixel stages), text speed (normal or fast).
   - Apply volumes with `AudioServer.set_bus_volume_db` and `linear_to_db`, and fullscreen with `DisplayServer.window_set_mode`.
3. **`GameState`** holds:
   - `flags: Dictionary[String, Variant]` and `inventory: Dictionary[String, int]`
   - `visited: Dictionary[String, bool]`
   - `time_hours: float` (0–24), with `time_of_day()` returning `day` (6–18), `dusk` (18–20), `night` (20–24) or `midnight` (0–6)
   - `location: {scene_id, position: Vector3 (baked) / Vector2 (flat), world_node, manor_node}`
   - `party`: per hero `{hp, faith_base, kinship_cap, corruption, unlocked: Array[String], equipment}`
   - `quests` (state per step) and `aldric_resolve` (from the prologue)
   - `to_dict()` / `from_dict()` with `"version": 1`
4. **`SaveService`**
   - Slots `user://saves/slot_{1,2,3}.json` plus `user://saves/autosave.json`.
   - `has_any_save()`, `latest_slot()`, `save(slot)`, `load(slot)`. Writes are atomic: write to `.tmp`, then rename.
5. **`Audio`**
   - Buses `Master`, `Music`, `SFX`.
   - `sfx(id)`, `music(id, fade_s)` and a crossfade.
   - A missing asset id is a no-op, logged once per id. There is no audio in this handoff; build only the hooks.
6. **`Router`**
   - Owns the current "place": title, flat scene, baked scene, world map, battle or manor placeholder.
   - `go(target: Dictionary)` fades to black (0.25 s; 0.3 s for flat-scene exits, as in the legacy spec), frees the old place, instances the new one, places the player, then fades in.
   - Handles the targets `{"scene": id, "spawn": key}`, `{"world": node_id, "road": key}`, `{"manor": node_id, "from": node_id}`, `{"battle": encounter, "return": <current place>}` and `{"title": true}`.
   - Autosaves on every arrival, except during cutscenes and battles.
7. **`Fx`**
   - Shared visual helpers: the 4×4 Bayer matrix (`[[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]] / 16`), dithered glow stamps, and the screen flash.
8. **`Debug`** (debug builds only)
   - **F1 menu:** teleport to any scene, world node or manor node; set and clear flags; give items; set the time of day; start the demo battle; replay the prologue; toggle the walk grid, exits and hotspot overlays.
   - **F12:** captures the screen (section 14).

---

## 3. Rendering architecture

The game mixes three kinds of image:
- **Low-resolution pixel art:** 640×360 scenes and battle, and the 320×180 title.
- **The native-resolution world map:** 1920×1080 art at 1 art pixel per screen pixel.
- **Crisp UI text** at 1080p sizes.

So:

**UI root.** The window's canvas is 1920×1080 design units (`canvas_items` stretch, `keep` aspect). All menus, dialogue, cards and banners are `Control` nodes in a `CanvasLayer` (layer 10) sized in these units. Text is rasterised by Godot at the real window resolution, so it stays sharp.

**`PixelStage`** (`res://scenes/ui/pixel_stage.tscn`, `class_name PixelStage`) is a reusable `Control`.
- It holds a `SubViewport` of a fixed **stage size**: 640×360, 320×180 or 1920×1080. The viewport has `canvas_item_default_texture_filter = Nearest`, `snap_2d_transforms_to_pixel = true` and a transparent background off.
- A `TextureRect` shows `viewport.get_texture()` with Nearest filtering and `stretch_mode = STRETCH_SCALE`.
- **Integer scaling against physical pixels.** On resize, `phys = Vector2(get_window().size)` and `f = min(phys.x / 1920, phys.y / 1080)` (the canvas scale). Then `scale = clamp(floor(min(phys.x / stage.x, phys.y / stage.y)), 1, Settings.max_scale)`.
  - The rect's physical size is `stage * scale`. Its physical top-left is `floor((phys - stage * scale) / 2)`. Convert both into canvas units by dividing by `f`, so the texture lands on whole physical pixels.
  - At 1920×1080 a 640×360 stage is drawn at exactly 3×, and at 2560×1440 at exactly 4×.
- **When the window is smaller than the stage** (only the 1920×1080 world map on small screens): fit to the window and switch the `TextureRect` to Linear filtering. This is the only place filtering is allowed.
- **API:**
  - `stage_to_ui(p: Vector2) -> Vector2` converts a stage pixel to a UI design unit.
  - `ui_to_stage(p)` is the inverse, for mouse picking.
  - `stage_scale() -> int`.
- Use `stage_to_ui` to place every UI element that points at something in the art: examine boxes, menus beside a hero, damage numbers, target brackets and map banners. Anchor screen-fixed UI (dialogue box, party cards, turn bar) to the UI root.
- The letterbox colour is `#050505` (clear colour). The title uses `#0B0A0D` behind its stage.

**Converting legacy UI numbers.**
- The legacy specs give UI sizes in **logical pixels** of a 640×360 screen (or 320×180 for the title).
- Multiply by **3** (or **6** for the title) to get UI design units. For example, the dialogue box at x 16–624 and y 264–348 logical becomes x 48–1872 and y 792–1044.
- The battle spec (`5_battle.md`, section 6) is already written at 1920×1080: use its numbers as they are.

**Inside a stage**, every `Node2D` position that is drawn is rounded to whole stage pixels. Keep floats for simulation in scripts and assign `position = sim_pos.round()`.

**Shaders** (`res://shaders/`, all `shader_type canvas_item`):

| File | What it does |
|---|---|
| `actor.gdshader` | multiply tint, flash to a colour (`flash: float`, `flash_color: vec4`), and an optional depth test (section 10.2) |
| `silhouette.gdshader` | fill opaque pixels with one colour and alpha (afterimages, hit flashes) |
| `dither_glow.gdshader` | `render_mode blend_add`; a radial or elliptic falloff quantised with Bayer in stage pixels (`FRAGCOORD`), with `strength`, `radius` and `color` |
| `dissolve.gdshader` | Bayer threshold death dissolve ("darkest first" or "from the bottom row up") |
| `water_shimmer.gdshader` | world map (section 11) |

---

## 4. Shared UI kit (`res://scenes/ui/`)

- **Fonts.**
  - `PixelifySans.ttf` for all UI text. It is a variable font: create `FontVariation` resources for weights 400 and 700.
  - `Jacquard24-Regular.ttf` for titles, banners and location cards.
  - Settings: antialiasing Grayscale, hinting None, subpixel positioning Disabled, MSDF off.
- **Palette** (put it in the theme as constants):

  | Use | Colour |
  |---|---|
  | ivory | `#ECE4D3` |
  | text | `#DDD5C4` |
  | muted | `#A89F8E` |
  | dim | `#8C8780` |
  | disabled | `#5E5A55` |
  | gold | `#C9A961` |
  | light gold | `#E8D49A` |
  | bright gold | `#F2C24E` |
  | selected gold | `#D8BC78` |
  | dark gold | `#8E6F34` |
  | gold shadow | `#786439` |
  | enemy red | `#B5473A` |
  | ember red | `#D9694F` |
  | blood shadow | `#3E1E1A` |
  | panel | `rgba(10,9,8,0.84–0.9)` |
  | panel border | `#4A4128` with a 1-unit `#0A0908` outer line |
  | battle panel | `rgba(18,16,24,.94)` → `rgba(10,9,14,.94)`, border `#2E2A36` |
- **Components** (each one a scene with a script):
  - `Panel9`: a dark panel with a gold corner square (4×4 logical, so 12×12 units).
  - `ExamineBox`: max width 600 units, text about 24 units, word-wrapped. It stays until a click, a move or Esc, or for 8 s, and is kept fully on screen.
  - `LocationCard`: top-left at (36,30). The title is Jacquard at about 48 units; the subtitle is Pixelify at about 18 units, tracked out, `#A89F8E`. It fades in over 0.4 s, holds 3 s, then fades out.
  - `DialogueBox`: section 8.
  - `Toast`: "New quest", "Saved". Shown for 3 s.
  - `InteractPrompt`: "E · Enter the Ashen Cup", above the player.
  - `ChoiceList` and `ConfirmDialog`.
  - `PauseMenu`: Resume / Save / Load / Options / Quit to title. Save is disabled during cutscenes and battles.
  - `QuestLog`: on Tab.
  - `Cursor`: an examine cursor (a pixel eye), a default pointer, and a "travel" cursor on the world map. Use `Input.set_custom_mouse_cursor`, with pixel-art textures drawn in code into `ImageTexture`s at 3× scale.

---

## 5. Boot and title screen  ·  legacy: `1_heroes_title.md`  ·  reference: `reference/title/`

- **Boot** loads `Data`, `Settings` and the theme, then calls `Router.go({"title": true})`.
- **Title stage.** A `PixelStage` with stage size **320×180** (6× at 1080p). Inside it:
  - `title_bg.png` at (0,0).
  - The heroes, top-left positions from `heroes.json → titleScreen`, drawn in this order (back to front): Elira (156,112), Aldric (188,112), Malachai (222,112), Garron (256,112).
  - Under each hero, two shadow rows in `#080706`: a 24×2 rect at (x+8, y+61) and a 30×1 rect at (x+5, y+62).
  - Ambient motion:
    - 40–60 ash pixels drifting slowly down and left (`#4A4641`, `#5E5A55`).
    - A few embers drifting up (`#D9694F`, `#B5473A`).
    - Integer positions only; they wrap around the edges.
- **UI layer.** Positions are the legacy logical values ×6.
  - **Title** "The Ashen" / "Vow" in Jacquard, `#ECE4D3`.
    - Hard shadow offset 6 units in `#3E1E1A`.
    - Left edge x=132, top y=150, about 168 units per line.
  - **Tagline** "STEEL · SACRIFICE · FAITH" in Pixelify, `#C9A961`, wide tracking.
  - **Menu** at x=132, from y≈642, items about 78 units apart: **New Game**, **Load Game**, **Options**.
    - Selected item: `#D8BC78`, with a gold pixel-cross cursor to its left.
    - Unselected: `#A89F8E`. Disabled: `#5E5A55`.
  - **Footer:** the version bottom-left (from `application/config/version`), and the hint "↑ ↓ choose · Enter confirm" top-right. Hide the hint when the last input came from touch.
- **New Game.**
  - If any save exists, confirm first: "Start a new game? Your saved games are kept."
  - Then reset `GameState` and start the prologue (section 8).
- **Load Game** is disabled when there is no save. When enabled, it opens a slot picker (autosave plus slots 1–3, each with location name, time of day and play time).
- **Options:**
  - Music, SFX (0–10)
  - Fullscreen
  - Pixel scale (Auto / 2×–6×)
  - Text speed
  - Back
  
  Changes are saved at once. Esc or Backspace goes back.
- **Acceptance:** at 1920×1080, the stage matches `reference/title/title_scene_1920x1080.png` pixel for pixel, apart from the text and particles.

---

## 6. Heroes

- `heroes.json` holds: id, name, class, rating stats (hp, strength, defense, speed, faith), faithAnchor, passives, the sprite file and `feetRow` 60.
- Build a `HeroDef` Resource-like class from it. There is no Magic attribute anywhere.
- **Sprites by context:**

  | Context | Sprite |
  |---|---|
  | Flat scenes, cutscenes, title | 40×64 sprites, feet on row 60 |
  | Baked scenes | `player_aldric_idle.png` (~56 px) |
  | Battle | 128×128 battle sprites |

  Never rescale one into another.
- **Animation.** Only one front-facing frame exists per context.
  - Build an `AnimationSet` (8 directions × idle/walk/attack…) that falls back to the single frame.
  - Flip horizontally only in baked scenes, when moving screen-left.
  - New frames can then be dropped in as data later.

---

## 7. Flat exploration scenes  ·  legacy: `2_undercroft_exploration.md`, `3_morlaine_house.md`  ·  reference: `reference/undercroft/`, `reference/manor/`

These are the 640×360 screen-space scenes: `undercroft`, `chapel_square` and the six `manor_*` rooms. Scene type: `FlatScene` (`res://scenes/explore_flat/flat_scene.tscn`).

### 7.1 Scene format (read the real files)

- **`layers`:** `background`, `foreground` (optional; drawn over actors), `walkMask` (white = walkable feet position), `lightMap` (grey = light level).
- **`props[]`:** `{id, sprite, x, y, baseY, foreground?}`. The sprite's top-left is (x, y); `baseY` is its sort line.
- **`player`:** `{hero, start {x, y}, facing}`, as feet points.
- **`hotspots[]`:** `{id, polygon, interactPoint, examine}`.
- **`exits[]`:** `{id, to, polygon, spawnPoint, label, locked, spawn?, worldNode?}`.
  - `to` is a scene id, a Morlaine node id, or `"world"`.
  - Here, `spawn` is a key in the target's spawn table (for baked targets).
  - Exits from `chapel_square` and the Undercroft go to `"world"`, `"ashford"` or `"chapel"`, as edited for this build.
- **`lights`:** candle flame points, candle glow, moonbeam polygon.
- **`ui`** colours, and **`iso`** (debug overlay only).
- `chapel_square` also has `stage_marks.json` (named feet points for cutscenes).

### 7.2 Node tree

```
FlatScene (Node)
 └ PixelStage (640×360)
    └ SubViewport
       ├ Background (Sprite2D, centered=false)
       ├ Sorted (Node2D, y_sort_enabled = true)
       │   ├ Prop nodes: Node2D at (x, baseY) with child Sprite2D offset (0, y − baseY), centered=false
       │   ├ Hero: Node2D at the feet, Sprite2D offset (−20, −60)  (40×64, feet row 60)
       │   └ NPCs / cutscene actors (same as the hero)
       ├ ForegroundProps (z_index 10): props with foreground = true (chandeliers)
       ├ Foreground (Sprite2D, z_index 20): fg layer (webs)
       ├ Ambient (z_index 30): candle flicker, glow, dust
       └ StageUI (z_index 40): selection circle under the hero (drawn in Sorted, just before the hero), move marker
```

- Godot's Y-sort compares node positions, so a prop's node sits on its `baseY` and the hero's node on his feet. The hero is hidden behind the statue when standing north of it.
- Webs and foreground props are always on top.

### 7.3 Movement

- **Nav grid.** Build an `AStarGrid2D` from `walkMask` with 4 px cells; a cell is solid unless all its pixels are white. Use `diagonal_mode = DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES`.
- **Click to move.**
  - Find a path, then smooth it with line-of-sight checks against the mask (string-pulling).
  - If the clicked point is blocked, use the nearest walkable cell (breadth-first search outward).
  - Speed 60 px/s.
- **Keyboard and gamepad.** Move in 8 directions, with collision against the mask and sliding along edges (resolve x and y separately).
- **Light tint.** Sample `lightMap` at the feet, map 0–255 to a brightness clamped to 0.55–1.1, and set `actor.gdshader`'s `tint`.
- **Selection circle.** A 36×13 ellipse centred on the feet: 1 px `#C9A961` outline, 1 px `#786439` inner ring, no fill.
- **Move marker.** Four gold `#C9A961` inward triangles around a dark `#786439` ellipse ring, 28×14. It disappears on arrival or when a new order is given.
- **Hotspots.**
  - Hover changes the cursor to the examine cursor.
  - A click walks to `interactPoint`, faces the hotspot, then shows the `ExamineBox` above its polygon.
  - Tab cycles hotspots with a 1 px gold outline of the polygon; E or Enter examines.
- **Exits.**
  - Walking into an exit polygon (or clicking it) checks its lock (section 9.3). Locked: show the lock text as an examine box. Open: call `Router.go(...)`.
  - An exit fires only when the player **enters** it, never when spawned inside it.
  - **Arrival spawn:** the destination's exit whose `to` points back to where the player came from, using its `spawnPoint`. Otherwise use `player.start`, otherwise the first exit's `spawnPoint`.
- **Ambient effects:**
  - Candle flame pixels cycle `#F0D080`, `#E09A6A`, `#D9694F` at irregular 8–12 Hz.
  - Glow pulses ±2–3 px with `dither_glow`.
  - Moonbeam dust: 20–30 pixels `#C8C8BE` drifting inside the moonbeam polygon.
- **Location card** on entering (from `name` / `subtitle`).
  - The Undercroft's subtitle is now "Beneath Saint Jude's graveyard": it is entered from Saint Jude's on the world map.
  - Its new `stairs_up` exit is the front edge of the cave floor, bottom-left of the start point (the art has no stair). Walking off the bottom there leaves for the world map.
  - Show a small gold chevron there as an exit hint.

**Acceptance:**
- Each scene matches its `reference/…_1920x1080.png` at 1080p, apart from the hero, UI and animated pixels.
- The hero can't enter props, walls or chasms.
- Depth behaves as described for statues, pillars, pews, beds, tables and chairs.
- Every hotspot text appears exactly as written.

---

## 8. Cutscene system and the prologue  ·  legacy: `4_prologue_cutscene.md`  ·  reference: `reference/prologue/`

**`CutscenePlayer`** (a Node) runs `data/cutscenes/*.json` over a loaded FlatScene (or a BakedScene later).
- Implement every command as a small class with `func run(ctx) -> void` (awaitable, using `await`) and `func apply_skip(ctx) -> void` (side effects only).
- **The commands:** `black`, `place`, `move` (`wait:false` doesn't block; walks along the mask when blocked), `fade_in` / `fade_out`, `caption`, `say`, `choice` (`set` → flags, then `then[]`), `spotlight`, `sfx`, `music`, `title_card`, `set_flag`, `quest`, `control`.
- Their behaviour and timings are in `4_prologue_cutscene.md`, section 1.
- **Input.**
  - `confirm` or click advances. If the line is still typing, it completes the line first.
  - Holding `confirm` fast-forwards: typing ×4, fades ×2.
  - `cancel` opens "Skip scene? Yes / No". **Skip** runs `apply_skip` for every remaining command (all `set_flag`, the first choice option's `set`, `quest`), then jumps to `control`. The end state must be identical to watching.
- **`DialogueBox`** (UI layer, at x 48–1872 and y 792–1044 units):
  - Background `rgba(10,9,8,0.9)`, border `#4A4128` with a `#0A0908` outer line.
  - Portrait on the left: the speaker's sprite cropped to `cast[who].portrait` [x, y, w, h]. Draw it with a `TextureRect` using an `AtlasTexture` region at an integer scale of 6 (2 stage px × 3), inside a 6-unit `#8E6F34` frame. No portrait when it is null.
  - Name in Pixelify Bold `#D8BC78`; text in Pixelify `#DDD5C4`, up to 3 lines.
  - Typewriter at 40 characters/s, with a short pause after `. ? !` and a blinking gold ▼ when the line is complete.
  - Choices appear inside the box with a gold `>` cursor.
- **Prologue flow:**
  1. New Game, then `prologue_chapel.json` on `chapel_square` (Ashford's chapel square, at night).
  2. When it ends, the player controls Aldric. The NPCs stay on their marks and can be talked to (`afterControl.talk`).
  3. Hotspots: chapel door, open grave, cart.
- **Exits after the prologue** (edited for this build):
  - **`road_to_manor` → world map at node `ashford`.** Show the caption "First light", set `time_hours = 6.0`, and draw the objective route to `morlaine`. The companions leave with Aldric; from now on only Aldric walks, and the full party appears in cutscenes and battles.
  - **`to_town` → baked scene `ashford`, spawn `chapel_door`.** No lock.
  - **`to_chapel` → baked interior `chapel`.** Locked: "Not now. Morlaine House first." until `q_ashen_vow` is done.
- **Flags written:** `prologue_done` and `aldric_resolve` (`bold` | `doubt` | `duty`). Quest `q_ashen_vow` becomes active, then the game saves.
- **Acceptance:** `reference/prologue/prologue_cast_1920x1080.png` matches when the scene fades in. All 21 lines and the 3-way choice play in order. Skipping and watching give the same state.

---

## 9. Morlaine House  ·  legacy: `3_morlaine_house.md`

### 9.1 House graph

`data/manor.json` holds 59 nodes (estate E1–E13, ground floor, upper floor, basement and 4 corridors), plus edges, links (A–F stairs and secrets, a one-way drop, front and side doors) and key items.
- Build `LocationGraph` (pure logic): neighbours, shortest path, lock evaluation, visited state.
- Six nodes have a `scene` (FlatScene). Every other node gets a **generated placeholder** at runtime:
  - A dark room of flat iso floor tiles in the room type's floor colour.
  - The node's name as the location card.
  - One exit per connected edge or link, spread evenly around the floor edge and labelled with the target's name.
  - The `description` as its only hotspot.
  - Key items found there, offered with a "Take" choice.

  Keep this generator in one small, clearly separate script; it will be replaced room by room.
- **New link `W`:** `E1 ↔ world:morlaine` ("The road back"). Its placeholder exit leaves for the world map at node `morlaine`.

### 9.2 Behaviour

- **Ballroom (G5):** at midnight, the dancer props bob ±1 px every 0.5 s.
- **Library (G7):** the secret stair opens when `organ_solved` is set; the green light pulses ±10%.
- **Chapel (G18):**
  - The crypt stair opens when `chapel_reconsecrated` is set. The debug menu has a "Reconsecrate" action.
  - Once the flag is set, swap the red tint for a warm one and make the chapel a rest point.
- **Foyer (G1):** both stairs lead to `U_landing`.

### 9.3 Locks and conditions

`data/design/locks.json` maps each lock text to a condition: `flag:x`, `item:x`, `time>=dusk`, `quest:id.done` or `never`.
- The evaluator is pure logic and unit-tested.
- An unknown lock text counts as locked and is logged once.
- `manor.json` rules: the front door opens after dusk; the maze shifts at midnight; rest is allowed only in G16, or in G18 once it is reconsecrated.

### 9.4 Map screen

Opened with M inside Morlaine House.
- Tabs: Estate / Ground / Upper / Basement, using the 640×360 map art in a PixelStage.
- Unvisited rooms are covered by a 70% `#0B0A0D` overlay over their `mapRect`.
- The current room has a pulsing gold outline and a marker at `mapCenter`.
- Hovering a visited room shows its name. Links appear as letters once discovered.
- Estate map centres are missing from the data: add them to `manor.json` by reading `estate.png`, or mark them TODO.

---

## 10. Baked scenes: Ashford and its seven interiors  ·  legacy: `6_ashford_baked.md`  ·  reference: `reference/ashford/`  ·  **read `tools/preview_baked_scene.py` first**

Scene type: `BakedScene`. These are rendered 3D dioramas with a per-pixel depth map. Characters live in **world coordinates** (32 units per metre; `x` and `y` on the ground, `z` up).

### 10.1 Projection, camera, background

- **Projection:** world → background pixel is `sx = x − y + ox`, `sy = (x + y) / 2 − z + oy`, with `ox`/`oy` from `scene.json → projection`. It is exact.
- **Background.**
  - **Town:** 45 `Sprite2D` tiles from `bg_chunks/bg_{row}_{col}.png` (512×512; the last row and column are narrower), positioned at `(col*512, row*512)`. Godot culls tiles outside the view automatically.
  - **Interiors:** one `bg.png`.
- **Camera.** A `Camera2D` in the 640×360 stage.
  - Follow the player's screen position with lag: per frame (60 fps), `pos = lerp(pos, target, 0.15)`.
  - Clamp it to the image bounds and round it to whole pixels before applying.
  - Recentre instantly after a transition.

### 10.2 Depth-tested characters (the key feature)

- **Loading.** Read `depth.bin` with `FileAccess.get_file_as_bytes`: uint16 little-endian, row-major, with the size in `scene.json → depth`. `depth = x + y + z` of the visible surface; 0 means nothing. Keep it as one `PackedByteArray` and read with `decode_u16((py * W + px) * 2)`.
- **Per character, per frame, only when it moved:**
  - Take the sprite's screen rect: `left = round(fsx − w/2)`, `top = round(fsy − (h − 4))`, where `(fsx, fsy)` is the projected feet point.
  - Build a `w×h` `Image` in `FORMAT_RG8` (R = depth >> 8, G = depth & 255; 0 outside the background).
  - Update an `ImageTexture` with it, and set the uniforms `depth_crop`, `feet_depth = x + y + z`, `feet_row = fsy − top` and `flip_h`.
- **In `actor.gdshader`:**
  ```glsl
  vec2 duv = vec2(flip_h ? 1.0 - UV.x : UV.x, UV.y);
  vec2 rg  = texture(depth_crop, duv).rg;
  float scene_d  = floor(rg.r * 255.0 + 0.5) * 256.0 + floor(rg.g * 255.0 + 0.5);
  float row      = floor(UV.y * float(textureSize(TEXTURE, 0).y));
  float sprite_d = feet_depth + (feet_row - row);   // higher = closer to the camera
  if (scene_d > sprite_d + 2.0) discard;            // hidden behind the scene
  ```
  The sampler uses `filter_nearest` and `repeat_disable`.
- **Contact shadow.** An ellipse 25×7 centred on the feet, using the same depth test, with `render_mode blend_mul` and colour 0.6 grey. Draw it before the sprite.
- **Character against character.** Sort by `x + y` (smallest first) by setting `z_index` from each character's rank every frame. Don't use the raw value: `z_index` is limited to ±4096 and the town goes past that.

### 10.3 Movement, collision, height

- **`walk.png`** is a **top-down world grid**: cell `(col, row)` covers `x ∈ [col*cell, …)` and `y ∈ [row*cell, …)`. The cell is 8 units in the town and 4 in interiors; 255 means walkable.
- **`floor.png`** gives the floor height per cell. Ease `z` towards it over 80 ms.
- **Collision.** The character is a circle of radius 6. Resolve x and y separately, so the player slides along walls.
- **Input mapped to world directions:**
  - screen up = (−1,−1)/√2
  - screen right = (+1,−1)/√2
  - screen down = (+1,+1)/√2
  - screen left = (−1,+1)/√2
  - Diagonals sum the two.
- **Speed:** walk 48 units/s, run ×1.8.
- **Click to move** (new in this build):
  - Turn the mouse point into world coordinates on the floor at `groundZ`: `x = ((sx − ox) + 2*(sy − oy + z)) / 2`, `y = (2*(sy − oy + z) − (sx − ox)) / 2`.
  - Path-find with an `AStarGrid2D` over `walk.png`, smooth the path, and walk it.

### 10.4 Light on characters

The backgrounds already contain their lighting. Characters must match the light where they stand.

- `scene.json` has `ambient` and `lights[]` (world position, colour, radius). Each frame, `d` is the distance from the light to `(x, y, z+40)`:
  ```
  c = ambient * 1.2
  for each light within radius:
      f = 1 − d/radius ;  q = d/(0.5*radius)
      c += color * f*sqrt(f) / (1 + q*q) * 0.9
  tint = clamp(c * 1.8, 0.25, 1.35)
  ```
- Use a spatial grid (the town has 70 lights).
- Optionally, warm lights flicker the tint by ±4% with slow noise. Never animate the baked background.

### 10.5 NPCs, doors, gates

- **NPCs** come from `scene.npcs`: one idle frame each, with a 1 px bob every ~1.4 s and its own phase.
  - They block movement with the same radius-6 circle.
  - Within 28 units of a facing player, the interact action opens the `DialogueBox` with a placeholder line per preset (TODO for writing).
- **Exits** `{id, rect (world x0,y0,x1,y1), to, spawn, prompt, edge?}`:
  - With the feet inside the rect, show `InteractPrompt`; `interact` transitions (0.25 s fade).
  - `edge: true` fires on entering, with no key.
  - **Building → interior:**

    | Building | Interior |
    |---|---|
    | Town Hall | `council` |
    | Red house with the tankard sign | `tavern` |
    | Chapel | `chapel` |
    | Thatched hut | `herbalist` |
    | Back red house | `library` |
    | Blue house | `cottage` |
    | Market hall | `storeroom` |

    All of it is in the data already.
- **New for this build: three town gates** leave for the world map:
  - `gate_church` (Saint Jude's road)
  - `gate_east` (Whispering Path)
  - `gate_south` (Lakeside Road)

  Each is `edge: true`, `to: "world"`, `worldNode: "ashford"`, with a `road` key. Arriving from the world map by a road puts the player at that road's gate spawn (`world.json → ashford.enter.spawnByRoad`).
- **Player sprite** in baked scenes: `player_aldric_idle.png` (one frame, a 1 px walk bob, flipped when moving screen-left). Walk cycles at this scale are a later art task.

**Acceptance:**
- Hiding and revealing match `reference/ashford/debug/*_walk_and_sprites.png`, including behind the Town Hall, trees, the market awning, the bridge, gravestones and furniture.
- The player can't enter forest, river, ponds, walls or furniture.
- Every door works both ways.
- 60 fps in the town with 9 characters on screen on a mid-range laptop.

---

## 11. The world map (new)  ·  reference: `reference/world/` (open `world_map_board.html` in a browser)

**A place, not an overlay.** The player reaches it through town gates, the prologue's east road, the Undercroft stairs and the manor's road back, and travels between locations on it.

### 11.1 Rendering

- A `PixelStage` with stage size **1920×1080** (art at 1:1: 1× at 1080p, 2× at 4K; fit-down with Linear filtering on smaller windows; see section 3).
- **Inside the stage, back to front:**
  1. `bg.png`. Smoke, bats, glows, reflections and mist are already **baked in**.
  2. **Water shimmer** (`water_shimmer.gdshader` on a full-size `ColorRect` with `water_mask.png`). Where the mask is white, now and then brighten single pixels along diagonal ripple bands by up to +18, moving slowly; about 0.5% of water pixels lit at any moment. It must stay subtle.
  3. **Light flicker.** For every `ambient.lights[]` entry of kind `warm`, a `dither_glow` stamp (its `radius`, its colour, strength 0.10) whose strength follows a slow noise of ±40%. Lights of kind `red` (Morlaine) pulse slowly over 3.2 s. `cold` lights stay as they are.
  4. **Bats.** 8 bats circling `ambient.bats.center` on an ellipse with radius (120, 60), at varied speeds and phases. Each is a 7-pixel shape in `#08060A`: wings up `(0,0) (−1,−1) (1,−1) (−2,−1) (2,−1) (−3,0) (3,0)`, wings down with the outer two pixels at +1 y. They swap shape every 0.15 s.
  5. **Objective route.** A dotted line along the shortest graph path from the player's node to the current quest marker: 4×4 `#F2C24E` dots every 14 px with a 2 px `#000` outline, gently "marching" along the path.
  6. **The player token.** Aldric's 24×24 battle portrait drawn at 3× (72×72) in a 6 px gold frame `#C9A961`, a small pin tail pointing to the node point, and a soft gold ground glow.
- **UI layer** (positions converted with `stage_to_ui`; exact styles in `world_map_board.html` and `world_map_with_ui_1920x1080.png`):
  - **Parchment banners** for nodes that have `banner` (Jacquard name and a Pixelify subtitle; large style for Ashford and Lake Veridian).
  - **Small outlined labels** for nodes that have `label`.
  - **Location icons** (main quest star, side quest diamond, location castle, dungeon arch, shop coin, rest flame) beside banners, according to each node's `icon` and quest state.
  - "YOU ARE HERE" under the token.
  - **Fixed corners:**
    - Compass (top-left).
    - Current-objective panel (top-left, x 188).
    - Title cartouche "The Ashen Vow / Drive back the forces of Hell" (top-right).
    - Legend (bottom-right; toggled with Q).
    - Flavour scroll (bottom-left, from `ui.flavour`).
    - Scale bar.
    - Controls bar "E Travel · Q Legend · Tab Quests · Esc Close" (bottom centre).
- The objective text comes from the active quest step (`quests.json`). **The reference image shows an outdated objective; the data wins.**

### 11.2 Travel

- **Graph.** `world.json` has `nodes` and `edges`.
  - Each edge has `points` (a screen polyline), `hours`, `danger` (0–3), `painted` (whether the road is drawn in the art) and `length`.
  - Junction nodes (`kind: junction`) are never selectable and have no label.
  - `lake_veridian` has no `at`: it is a label only.
- **Selection.**
  - Hovering or clicking a node shows its **info panel**: name, subtitle, `examine` text, travel time from here ("2 h 15 min"), danger as 0–3 skulls, and status (quest marker, rest, shop, locked).
  - Arrow keys and the stick move the selection to the neighbouring node whose direction best matches the input.
  - `interact` or a second click travels there.
- **Moving.**
  - The token moves along the shortest path (Dijkstra by `length`) at `travel.pxPerSecond` (120), following each edge's polyline.
  - Unpainted edges are drawn as a faint dotted trail while travelling.
  - Game time advances by each edge's `hours` as it is finished.
- **Encounters.**
  - When the token passes the middle of an edge with `danger > 0`, roll `0.08 × danger`.
  - On a hit: pause, show the encounter banner, then go to battle (section 12) with a random encounter from the danger pool (danger 1: skeletons; 2: + ghoul; 3: + wraith).
  - After a win, the travel continues. After a defeat, show the Game Over screen.
  - The debug menu can switch encounters off.
- **Arriving:**
  - If the node has `enter`, go there:
    - `{"scene": id}` to that scene.
    - Ashford uses `spawnByRoad[last edge's road]`.
    - `{"manorNode": "E1"}` enters Morlaine House at E1 (placeholder) and marks the quest step.
  - Otherwise open the info panel with actions:
    - **Rest** (if `rest`): set the time to the next 06:00, restore HP, autosave.
    - **Shop** (if `shop`): a placeholder panel "The trader has nothing to sell yet."
    - **Leave.**
- **Arriving from a scene:** the token is placed on the given `worldNode`. If the exit had a `road`, the token sits at the end of that road's first edge segment, so the player sees which way they came out.
- **Esc** opens the pause menu (save is allowed). Tab opens the quest log.

**Acceptance:**
- With no UI, the stage matches `world_map_art_1920x1080.png` pixel for pixel, apart from the shimmer, flicker and bats.
- With UI, it matches the layout of `world_map_with_ui_1920x1080.png`.
- Every node can be reached.
- The token follows the drawn roads; compare with `world_travel_graph_debug.png`.
- Ashford ↔ town gates, Undercroft ↔ stairs and Morlaine ↔ E1 all round-trip.

---

## 12. Battle  ·  legacy: `5_battle.md` (presentation: sections 1–7, exact)  ·  rules: `docs/faith_system.md` + `data/design/*.json`  ·  reference: `reference/battle/`

### 12.1 Rules (pure logic, `res://core/battle/`, fully unit-tested, no nodes)

- **`BattleState`** holds combatants (hero or enemy, slot, HP, resources, statuses, buffs, alive) and the turn timeline.
- **Turn order.** CTB per `balance.json`.
  - Each actor's delay is `100 / (4 + speed × 1.2)`, scaled by the action's `delayMult`.
  - `turn_preview(n=7)` returns the next 7 actors for the turn bar.
- **Hero scaling** from ratings: HP `40 + 14r`, Attack `6 + 4·strength`, Defense `4 + 3·defense`. Speed and Faith use the ratings directly.
- **Physical damage:** `max(1, floor(attack × power × 30 / (30 + defense) × variance × weaknessMult × critMult))`.
  - `weak` ×1.5, `resist` ×0.5.
  - Crit chance 5%, ×1.5.
  - Oath Strike gets ×1.5 against `unholy` targets.
  - With the demo numbers, Oath Strike one-shots a skeleton: keep it that way while tuning.
- **Magic damage and status effects:** the Faith formulas (`faith.json`). Current Faith = base + relics + passives (Oathbound, Kinship) + buffs (Divine Protection) − Corruption band, never below 0.
- **Resources** per hero (`balance.json → resources`): Resolve (Aldric), Focus (Elira), Devotion (Malachai; earned only by deeds, per `faith.json`) and Guard (Garron).
- **Skills** from `skills.json`; enemy actions from `enemies.json` (weighted random; target the lowest-HP hero 30% of the time).
- **Interrupts and statuses.**
  - Implement now: Burning, Domination wind-up, Soul Drain (and its return of Faith), Guard, Brace and Last Sacrament.
  - The rest of the statuses in `faith_system.md` §5 are data-ready stubs with TODOs.
  - Wraith Soul Drain steals 1 Faith (except from Garron) until the wraith dies.
- **Outcomes.**
  - **Win:** XP is summed (levelling is a TODO), the party is shown, and the game returns.
  - **Lose:** Game Over screen with Load last save / Title.
  - **Flee:** chance per `balance.json`.
- **Corruption** persists in `GameState.party` and reduces current Faith by its band.

### 12.2 Presentation (exactly as `5_battle.md`, translated)

- **The stage.** A `PixelStage` 640×360 holds a `World` Node2D, offset as a whole for **screen shake** (whole pixels).
- **Layers inside `World`, back to front:**
  1. `graveyard_bg`
  2. ground lights
  3. contact shadows
  4. afterimages
  5. combatants (sorted by feet y, then x; each drawn at `slot − (64,124)`)
  6. sprite glows
  7. VFX in front
  8. `graveyard_fog`
  9. `vignette`
  10. screen flash
- Glows use `dither_glow.gdshader`, with the stamp formulas from `5_battle.md` §4 (sprite glow and ground light).
- The **UI** sits in the UI layer at the 1080p values from `5_battle.md` §6: turn bar, battle log line, command menu beside the active hero (via `stage_to_ui`), target brackets with name/weakness/HP, party cards with resource pips, and an active-hero dotted ring (in the stage).
- **Idle life**, **lights flicker** and **action timelines** (Oath Strike: banner, dash with afterimages, sprite swap, hit-stop, white silhouette flash, knockback, shake, flash, triple slash arc, sparks and bone shards, damage number, return), along with generic melee, Elira's arrow, Malachai's holy column, enemy lunges and the wraith glide, all follow `5_battle.md` §3–§5.
- Build them as a `Timeline` player of steps (`at_ms`, `duration_ms`, callable), driven by `_process` with hit-stop support (a global time scale of 0 for 90 ms on the battle stage only).
- **Damage numbers** are UI `Label`s: Pixelify Bold 44, a 3-unit `#08080F` outline, the colour rules from the spec, a pop from 1.4 to 1.0, a 24-unit rise and a fade. "WEAK!" and "RESIST" tags are rotated −4°.
- **Death:** `dissolve.gdshader` (skeletons also throw 8 bone shards; the wraith fades upward), and its lights go out.
- **Holy visuals** (Malachai): pale gold and ivory, thin columns, restrained motes. Never fireballs.
- **Arena.** Only the graveyard arena exists. Use it for every encounter for now, and leave the arena id as data on the encounter.

**Acceptance:**
- The debug battle with no UI matches `battle_command_1920x1080.png`.
- Oath Strike paused at 360 ms matches `battle_strike_1920x1080.png`.
- A full demo fight can be won and lost.
- All formula unit tests pass.

---

## 13. Game flow and saving

```
Boot → Title
  New Game → Prologue (chapel_square) → control
      chapel_square: to_town → Ashford town (chapel_door) · road_to_manor → "First light" → World map @ ashford (route → Morlaine)
  Ashford town: 7 doors ↔ interiors · 3 gates → World map @ ashford
  World map: travel between 14 places; encounters → Battle → back
      saint_jude (rest) · undercroft → Undercroft (stairs_up → world) · morlaine → Morlaine House E1 (link W → world)
      travellers_camp, fishers_dock (rest/shop placeholders) · old_mill (side quest) · ruined_watchtower, splitwood (examine only)
  Morlaine House: graph + 6 real rooms + placeholders, map screen, locks
  Load Game → the saved place, position and state
```

- **Autosave** on arriving at any place and after each won battle. Manual save is available from the pause menu outside cutscenes and battles.
- A **save stores** `GameState` plus the place:
  - flat: scene id and feet x,y
  - baked: scene id and world x,y,z
  - world: node id
  - manor: node id
- **Story placement** (decided for this build; list it in your report):
  - The prologue happens at **Ashford's** chapel square, as its script says.
  - **Saint Jude's** is the old church on the hill above the town, with the Undercroft beneath its graveyard.
  - The baked town has its own chapel exterior. Re-staging the prologue in the baked town (spawn `chapel_door`) is a later task; keep `chapel_square` for now.
- **Time of day.** Track it, show it in the pause menu and world info panel ("Night · 01:40"), and use it for locks. All art is night-only: day and dusk lighting variants are a later art task, so don't tint the art.

---

## 14. Tests and verification

- **Test framework.**
  - Use **GUT** (the latest release that supports Godot 4.x). If it doesn't run on 4.8, use **gdUnit4** instead and say so.
  - Run the tests headless: `godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`.
- **Required unit tests (pure logic):**
  - JSON validation for every data file, loaded through the same `FileAccess` path the exported build uses.
  - **Flat scenes:** mask → nav grid; A* plus smoothing never crosses a blocked cell; nearest-walkable fallback; prop depth rule (`baseY` vs feet); point in polygon; examine box clamped at all four screen edges.
  - **Cutscenes:** script validation; blocking vs non-blocking commands; skip end state = watched end state; choice flags; every line wraps to at most 3 lines in the box.
  - **Manor:** graph load and adjacency; every one of the 59 nodes is reachable from E1; lock evaluation; exit → spawn matching.
  - **Baked scenes:** projection round trip (world → screen → world on the floor plane); collision slides; depth test on hand-made 4×4 depth arrays; light tint formula against `tools/preview_baked_scene.py` values for 3 sample points.
  - **World map:** every non-junction node is reachable from `ashford`; Dijkstra path and travel time; encounter roll bounds; `spawnByRoad` keys exist in the Ashford spawn table.
  - **Battle:** CTB order for the demo party; physical, magic and status formulas against the worked examples in `faith_system.md` (Faith 3/6/7/10/14 → 20/33/37/45/54%; Elira 3 vs witch 7 → 22%); Oath Strike one-shots a skeleton at minimum variance; Devotion is only earned by deeds; Corruption band penalties; Soul Drain Faith returns on the drainer's death.
  - **Integer scaling:** for window sizes 1280×720, 1366×768, 1920×1080, 2560×1440, 3840×2160 and 3440×1440, the stage scale and the rect land on whole physical pixels.
  - **Save and load** round trip for each place type.
- **Visual checks.**
  - Add a capture mode: `godot --path . --resolution 1920x1080 -- --capture=<name> --place=<json>`. It loads a place in a fixed state (no particles, flicker frozen at phase 0, a fixed RNG seed), waits 10 frames, saves `user://captures/<name>.png` and quits. On Linux without a display, use `xvfb-run`.
  - Compare against the references with `python tools/compare_capture.py capture.png reference.png --tol 24` (prints the share of differing pixels and writes a heat map).
  - Do this for: the title, the Undercroft (hero at start, move order to (520,300)), the six manor rooms, the prologue cast, two Ashford views, the world map (art only), the battle command and the battle strike.
  - Report the percentages. Differences should come only from the hero, UI and dither.

---

## 15. Milestones (in this order; each one ends with a running game, passing tests, a commit and a short report)

| # | Milestone | Done when |
|---|---|---|
| M0 | Project, settings, input map, autoloads, `PixelStage`, theme, fonts, Router, save and settings services, capture mode, test runner | an empty place renders a 640×360 test pattern crisp at 1×, 2×, 3× and 4×; the tests run headless |
| M1 | Title screen + heroes data + Options + Load Game slot picker | matches the title reference; options persist |
| M2 | `FlatScene` + Undercroft (hotspots, light tint, fg webs, dust, candles) | Undercroft acceptance list |
| M3 | Cutscene system, DialogueBox, prologue, chapel square after-control | prologue acceptance list; skip = watch |
| M4 | Morlaine House: graph, locks, placeholders, 6 rooms, map screen, debug teleport | every node reachable; the 6 rooms match their references |
| M5 | `BakedScene` + Ashford town + 7 interiors + town gates | baked acceptance list incl. 60 fps |
| M6 | World map: rendering, UI, travel, rest/shop/examine, objective route | world acceptance list; all round trips |
| M7 | Battle rules (core) + presentation + encounters from the world map + Game Over | battle acceptance list |
| M8 | Full flow, autosave and manual save, pause menu, quest log, export presets (Windows, Linux, macOS, Web) and an exported build that loads every JSON and `.bin` | a fresh export plays New Game → prologue → town → world → Morlaine E1 and a battle |

At the end, report:
- what you built, where it lives, and how to add a scene of each kind (flat, baked, world node, cutscene, encounter)
- the visual-check percentages
- every assumption and `TODO(design)`
- the list of legacy assets or rules you didn't use

---

## 16. Known gaps (do not invent content for these; leave clean hooks)

- **Walk and attack cycles:** 40×64 (flat), ~56 px (baked), 128×128 (battle). Each needs new frames in its own scale.
- **Audio:** none is supplied, so only the hooks exist.
- **Day and dusk variants** of every background.
- **Arenas** other than the graveyard; more enemies, bosses and the casters for the §5 spells.
- **Levelling and XP curve, the shop, the Confession shrine** (UI exists, numbers are TODO); the content of the side quests.
- **Re-staging the prologue** in the baked Ashford; the real Morlaine room art for the 53 placeholder nodes.

## 17. Tools (never part of the game)

- `tools/voxel_generator/` renders Ashford, its interiors and the world map.
  - Needs Python 3 with numpy, scipy, Pillow and matplotlib, plus gcc to build `vox.c` into `libvox.so`: `gcc -O3 -march=native -fopenmp -shared -fPIC vox.c -o libvox.so`.
  - `export_world.py <outdir>` rewrites the world map's `bg.png`, `water_mask.png` and `world.json` together.
  - Its output paths were written for the original workspace; adjust them before running.
- `tools/battle_sprites/` and `tools/interior_kit/` make battle sprites and Morlaine rooms. Their READMEs or headers explain how.
- **Keep `tools/` outside `res://`.** If it must live inside the repo next to the project, put an empty `.gdignore` file in it so Godot doesn't import it.
