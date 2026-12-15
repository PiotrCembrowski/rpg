# Task: Ashford at the close camera (town map and 7 interiors)

## Goal

Replace the current Ashford town map and its interiors with the new art in this handoff. Add the systems the new art needs:
- a camera that follows the player
- characters hidden correctly behind buildings, trees, fences and furniture
- walking on a world-space walk grid
- doors that move between the town and the interiors

The town keeps exactly the same layout as the current map: the same roads, river, ponds, buildings, graveyard and park in the same places. Only the art and the scale change. Compare them in `reference/ashford_layout_vs_original.png`.

This builds on the earlier handoffs:
- 640×360 logical resolution, scaled by whole numbers only (3× at 1080p), with nearest-neighbour sampling
- the scene loader (Undercroft, Morlaine House), `GameState`, and the fade and cutscene system (prologue)

Keep those working. If something is missing, build the minimum needed and say so.

## Handoff contents

```
scenes/<id>/bg.png          background art, people NOT baked in (town 4290×2517, rooms ~512–672 wide)
scenes/<id>/depth_rg.png    per-pixel depth, 8-bit RGB: depth = R*256 + G   (use this in the browser)
scenes/<id>/depth.bin       the same depth as raw Uint16 little-endian, row-major (W×H)
scenes/<id>/walk.png        top-down walk grid in WORLD space (255 = walkable), cell size in scene.json
scenes/<id>/floor.png       floor height per walk cell, in world units (bridge deck and steps are higher)
scenes/<id>/scene.json      projection, lights, ambient, NPCs, spawn points, exits (doors)
sprites/npc_*.png           NPC sprites (~56 px tall, 3/4 front view, feet on the bottom row)
sprites/player_aldric_idle.png   placeholder player sprite (one frame)
reference/                  target look (with people), the layout check, gameplay views at 1920×1080
reference/debug/*_walk_and_sprites.png   output of tools/preview.py: walk cells (green dots), exits (red), depth-tested sprites
tools/preview.py            reference implementation of the runtime rules in ~80 lines of Python: read it first
tools/generator/            the voxel renderer that made the art (Python + C); not part of the game build
```

Scene ids:
- `ashford` (town)
- `tavern`, `chapel`, `council`, `library`, `cottage`, `storeroom`, `herbalist`

Copy the assets into the repo's asset folders following its conventions. Don't recolour, filter or resample the art.

## 0. Before writing code

Inspect the repo and find:
- how the current town and its interiors are loaded and linked
- the scene loader and its scene types (the earlier handoffs used screen-space walk masks and prop cut-outs sorted by base Y)
- the player controller, camera, input, `GameState`, save data, the fade and transition code, and the UI prompt and dialogue box

Write a short plan. Add a new scene type, for example `kind: "baked3d"`, for these scenes rather than forcing them into the old model. Keep the old scene types working. Use TypeScript if the project does.

## 1. World, projection and camera

- **Units:** 32 world units per metre. `x` and `y` are on the ground and `z` points up.
- **Projection:** world to background pixel:
  `sx = x − y + ox`, `sy = (x + y) / 2 − z + oy`, with `ox` and `oy` from `scene.json → projection`.
  This is exact: the art was rendered with it.
- **Characters live in world coordinates.** The feet point is `(x, y, z)`, and `z` comes from `floor.png` at the character's cell. Never store screen positions as the truth.
- **Camera:** keep the player's screen position near the centre, with a little lag (lerp ≈ 0.15 per frame at 60 fps). Clamp the camera to the image bounds and round it to whole logical pixels. The view is 640×360 logical pixels.
- **Large images:** the town background is 4290×2517, which is over the 4096 px texture limit on some GPUs. At load or build time, slice it into 512×512 chunks and draw only the chunks inside the view, plus one chunk of margin. Interiors fit in one texture.

## 2. Depth-tested characters (the key feature)

Each scene has a per-pixel depth map: `depth = x + y + z` of the surface you see at that pixel (0 = nothing). Treat a character as a vertical card standing at its feet. For a sprite pixel drawn at screen row `py`, with the feet at screen point `(fsx, fsy)`:

```
spriteDepth = x + y + z + (fsy − py)        // higher = closer to the camera
visible     = sceneDepth[py][px] <= spriteDepth + 2
```

Hidden pixels are simply not drawn. This puts Aldric behind the table legs, the bar counter, a tree or the hall's corner, and in front of them when he walks round.

**Implementation:**
- Decode `depth_rg.png` once into a `Uint16Array`: R*256 + G. Don't load 16-bit PNGs in the browser; they lose precision. `depth.bin` holds the same data if you prefer `fetch → ArrayBuffer`.
- **Canvas 2D:** cache each sprite's `ImageData`. Per character per frame, write a masked copy into a small offscreen canvas, setting alpha to 0 where the pixel isn't visible, then `drawImage` it. A sprite is about 40×60 px, so this is cheap.
- **WebGL:** upload the depth as an RG8 texture and do the same test in the fragment shader.
- **Sprite against sprite:** draw characters sorted by `x + y`, smallest first. The depth map only handles sprite against scene.
- **Sprite placement:** sprite left = `round(fsx − w/2)`, top = `round(fsy − (h − 4))`. The feet are on the sprite's bottom rows; see `tools/preview.py`.
- **Contact shadow:** under each character draw an ellipse 25×7 px centred at `(fsx, fsy)`, multiplying the background by 0.6. Draw it before the sprite and depth-test it too.

## 3. Movement and collision (`walk.png`, `floor.png`)

- `walk.png` is a **top-down world grid**, not a screen mask: cell `(col, row)` covers world `x ∈ [col*cell, (col+1)*cell)` and `y ∈ [row*cell, …)`. The cell size is 8 in the town and 4 in the interiors. 255 means walkable.
- **What's blocked:**
  - In the town: buildings, walls, fences, hedges, tree trunks and the whole forest, water, lamp posts and props.
  - Indoors: walls, tables, the bar, shelves, beds and barrels.
  - The bridge and the hall steps are walkable.
- **Collision:** treat the character as a circle of radius 6 world units. Test the cells under the circle and resolve x and y separately, so the player slides along walls.
- **Input maps to screen directions:**
  - screen up = world (−1, −1)/√2
  - screen right = (+1, −1)/√2
  - screen down = (+1, +1)/√2
  - screen left = (−1, +1)/√2
  - diagonals combine these.
- **Speed:** walk 48 units/s (1.5 m/s) and run ×1.8.
- **Height:** `z = floor[cell]`, eased over 80 ms so steps and the bridge deck don't snap.

## 4. Doors and transitions (`exits`, `spawn`)

- Each exit has `rect` (world units, x0 y0 x1 y1), `to` (a scene id), `spawn` (a key into the target scene's `spawn`) and `prompt`.
- **Town doors:** when the player's feet are inside the rect, show the prompt, for example "Enter the Ashen Cup". The action key then fades out (250 ms), loads the target, places the player at the target spawn, recentres the camera instantly and fades in (250 ms).
- **Interior exits** with `edge: true` (the cut-away front edge of the room) trigger as soon as the player walks into them. The others need the action key.
- **Building → interior map:**
  - Town Hall → `council`
  - red front house with the tankard sign → `tavern`
  - chapel → `chapel`
  - thatched hut → `herbalist`
  - back red house → `library`
  - blue house → `cottage`
  - market hall → `storeroom`

  All of it is already in the JSON. Keep the mapping data-driven so designers can change it.
- A new game, or a load in the town, starts at `spawn.start` (in front of the Town Hall) unless the save says otherwise. Save the scene id and the world position.

## 5. Lighting the characters

The backgrounds already contain all their lighting. Characters must match the light where they stand. Each frame, for every visible character, compute a tint (as `tint()` in `tools/preview.py`):

```
c = ambient * 1.2
for each light within radius:  f = 1 − d/radius ; q = d/(0.5*radius) ; c += color * f*sqrt(f) / (1 + q*q) * 0.9
tint = clamp(c * 1.8, 0.25, 1.35)        // d = distance from the light to (x, y, z + 40)
```

Multiply the sprite's RGB by the tint. Use a grid lookup or radius culling, because the town has 70 lights.

Optional: lights whose colour is warm (r > g > b) flicker the tint by ±4% with a slow noise. Never animate the baked background brightness.

## 6. NPCs

- Spawn them from `scene.npcs`, using `sprite` at `(x, y, z)`. They are static idle sprites: one frame facing the camera.
- Give them a 1 px idle bob every ~1.4 s, each with its own phase.
- Interaction: within 28 units and facing them, the action key opens the existing dialogue box with placeholder lines per preset.
- NPCs block movement with the same radius-6 circle.

## 7. The player sprite

Only a placeholder idle frame comes in this handoff (`player_aldric_idle.png`, the same scale as the NPCs). Don't rescale the old 40×64 sprites, because pixel art must never be resampled. Use the placeholder with a 1 px walk bob and flip it horizontally when moving screen-left. If the repo already has walk cycles drawn at roughly this scale (about 56 px tall), wire those instead and say so. New 4-direction walk cycles at this scale are a follow-up art task.

## 8. Replacing the old Ashford

- Point everything that loaded the old town and old interiors at the new scene ids. That includes world-map links, quests, the save migration and debug menus.
- **Old saves** with the previous town: place the player at `spawn.start`.
- Leave the old assets in the repo for now, but unreferenced. List them in your report so they can be deleted later.
- The prologue (the chapel-square cutscene) keeps working as it is. Re-staging it in front of the new chapel (spawn `chapel_door`) is a later task; don't do it now.

## 9. Acceptance checklist

- [ ] The town and every interior look like `reference/` at 1×, 2× and 3×, with no smoothing and no seams between chunks.
- [ ] Walking Aldric round the Town Hall, behind a tree, past the market awning, across the bridge and between the graveyard stones, he is hidden and revealed correctly. Indoors, table legs and chairs cover him correctly. Match `reference/debug/*`.
- [ ] He can't walk into the forest, the river, the ponds, walls or furniture, and he slides along edges instead of sticking.
- [ ] Every door in the town reaches its interior and every interior exit returns to the right door. The spawn points don't overlap walls.
- [ ] The character tint is warm near hearths and lamps, cold in moonlight and dark in corners.
- [ ] 60 fps on a mid-range laptop in the town with 9 characters on screen.
- [ ] Saving and loading in the town and in an interior restores the scene and position.

When done, report:
- what changed and where each section lives
- anything in `scene.json` you had to adjust
- the old assets that are now unused

## 10. `tools/generator/` (for future art only)

This is the Python and C voxel renderer that produced all of this art: `town2.py` (the town), `rooms.py` (interiors), `export.py` (writes these files), and `chars.py` (NPC sprites).
- It needs numpy, scipy and Pillow, and gcc to build `vox.c` into `libvox.so`.
- Don't port it or run it at runtime.
- If a building moves or a new room is needed, change the generator and run `export.py`. That rewrites `bg`, `depth`, `walk`, `floor` and `scene.json` together, so they always stay in sync.
