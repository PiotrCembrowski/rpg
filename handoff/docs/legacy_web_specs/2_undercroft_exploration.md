# Task: build the isometric exploration scene system and the first scene, "The Undercroft"

THE ASHEN VOW's exploration uses **pre-rendered, angled (isometric-style) pixel-art scenes**: a painted background, separate depth-sorted props, a foreground layer, click-to-move on a walkable mask, and "examine" text boxes on hotspots. Think Baldur's Gate / Icewind Dale-style presentation, but in pixel art.

This **replaces the earlier top-down JRPG field map** (Ashford, 16 px tiles). Don't implement that design. Ashford will be redrawn later in this style and will use the same system.

**Only one hero walks in exploration scenes** (Aldric by default). The full party appears only in cutscenes.

## Handoff contents

```
ashen-vow-undercroft-handoff/
  assets/scenes/undercroft/
    bg.png          640×360  background: cave, rocks, floor, props baked in (no webs, no hero)
    statue.png      cut-out of the statue (+ pedestal) for depth sorting, placed at x,y in scene.json
    altar.png       cut-out of the candle altar, same idea
    fg_webs.png     640×360 RGBA foreground: spider webs, silk veils, hanging cocoons — drawn ABOVE actors
    walkmask.png    640×360 1-bit: white = walkable (feet position), black = blocked
    lightmap.png    640×360 grey: baked light level, used to tint actors so they sit in the scene
    scene.json      props, player start, hotspots + examine texts, light/particle data, UI colours
  assets/sprites/heroes/aldric.png   40×64 hero sprite (feet on row 60, centred)
  reference/undercroft_mockup_640x360.png    how the finished frame should look (hero at start, move marker)
  reference/undercroft_mockup_1920x1080.png  the same at 3×
```

Copy the assets into the repo's asset folder following its layout. **Do not edit, filter or resample the pixels.**

## 0. Before writing code

1. Inspect the repo: engine (Phaser / PixiJS / Canvas / React + Canvas…), language, scene/state management, asset loading, input, existing title screen and hero data (`heroes.json` from the previous handoff, if it's there).
2. Write a short plan: which modules you'll add, where, and how they hook into the existing title screen → New Game flow.
3. Follow the repo's conventions; TypeScript if the project uses it; no new engine or heavy dependencies.

## 1. Resolution and pixel-perfect rendering

- **Logical resolution: 640×360** for the whole game. Scale by the largest whole number that fits (1080p → 3×, 1440p → 4×), letterbox with `#050505`. Never stretch or use fractional scales.
- The existing title screen was designed at 320×180: draw it at exactly 2× inside 640×360 (nearest-neighbour), so nothing about it changes visually.
- Nearest-neighbour everywhere (`imageSmoothingEnabled = false`, Phaser `pixelArt: true` + `roundPixels`, Pixi `NEAREST`, CSS `image-rendering: pixelated`). All draw positions are rounded to whole logical pixels.

## 2. Scene system (data-driven)

Create a generic `ExplorationScene` that loads any `scene.json` with this shape (see the real file):

- `layers.background`, `layers.foreground`, `layers.walkMask`, `layers.lightMap`
- `props[]`: `{ id, sprite, x, y, baseY }` — sprite drawn at (x, y); `baseY` is the y used for depth sorting
- `player`: `{ hero, start {x, y}, facing }` — positions are the **feet** point
- `hotspots[]`: `{ id, polygon[[x,y]…], interactPoint[x,y], examine }`
- `lights`: candle flame points, candle glow, moonbeam polygon
- `exits[]` (empty for now — leave the hook in; add a debug key to return to the title screen)
- `ui`: selection circle and move-marker colours

**Draw order each frame**
1. `bg.png`
2. Props and actors sorted by feet / `baseY` (lower on screen = drawn later). The hero must be hidden behind the statue when standing north of it, and in front of it when south of it.
3. `fg_webs.png` (always over the hero)
4. Ambient effects (section 5)
5. UI: selection circle is drawn **under** the hero (before step 2 for that actor); move marker, examine box and location card on top of everything.

The camera is fixed for this scene (scene = screen). Structure it so larger scenes can scroll later: a camera that follows the hero and clamps to scene bounds.

## 3. Hero and movement

- Hero sprite from `heroes.json` / `aldric.png`, anchored at the feet (bottom-centre, row 60 of 64), placed at `player.start`.
- **Tint the hero by the light map**: sample `lightmap.png` at the feet, map 0–255 to a brightness factor clamped to 0.55–1.1, and multiply the sprite colour by it (cache per frame; use a tint, never a blur).
- **Selection circle** under the hero: ellipse 36×13 logical px centred on the feet, 1 px outline `#C9A961` with a 1 px inner ring `#786439`, no fill.
- **Click to move** (left click on the floor):
  - Build a nav grid from `walkmask.png` with 4 px cells (a cell is walkable if all its pixels are white).
  - A\* with 8 directions, then smooth the path (string-pulling / line-of-sight checks against the mask).
  - If the clicked point is blocked, use the nearest walkable cell.
  - Speed about 60 logical px/s; positions are fractional internally and rounded when drawn.
- **Move marker** at the destination: four small gold `#C9A961` triangles pointing inward around a dark `#786439` ellipse ring 28×14 (see the reference). It disappears on arrival or when a new order is given.
- Keyboard / gamepad: arrows / WASD / left stick move directly in 8 directions, with collision against the mask (slide along edges).
- Animation: only one front-facing frame exists now. Build an animation-set structure for **8 directions × idle/walk** that falls back to the single frame when a direction is missing, so new sprites can be dropped in later without code changes.

## 4. Hotspots and examine text

- Hover over a hotspot polygon: change the cursor to an "examine" cursor (a small pixel eye or magnifier, drawn in the same palette).
- Left click a hotspot: walk to its `interactPoint`, face it, then show the examine box.
- **Examine box**: anchored above the hotspot's top edge, kept fully on screen. Background `rgba(10,9,8,0.84)`, 1 px border `#4A4128` with a 1 px `#0A0908` outer line, a 4×4 gold `#C9A961` square in the top-left corner, padding ~5 px, max width ~200 logical px. Text in **Pixelify Sans** (self-hosted) at ~8 logical px, colour `#DDD5C4`, word-wrapped. Text appears instantly. Stays until the player clicks, moves or presses Esc, or after 8 seconds.
- Keyboard: Tab cycles hotspots (highlighting each with a 1 px gold outline of its polygon), Enter/E examines.

## 5. Ambient effects (subtle — no new art needed)

- **Candles**: at each `lights.candles` point, flicker the flame pixel between `#F0D080`, `#E09A6A` and `#D9694F` at irregular 8–12 Hz. Pulse a soft additive glow at `candleGlow` (radius ±3 px, quantized in 2 px steps, dithered edge — no smooth gradients).
- **Moonbeam dust**: 20–30 single pixels `#C8C8BE` drifting slowly down-right inside `lights.moonbeam.polygon`, fading at its edges, integer positions.
- **Webs**: every 4–6 seconds, shift a few random strand pixels in `fg_webs.png` by 1 px for 2–3 frames (a breath of air). Optional; skip if costly.

## 6. Scene entry and UI

- On entering, show the **location card** top-left (x=12, y=10 logical): "The Undercroft" in **Jacquard 24** (~16 logical px), and below it "BENEATH ASHFORD'S GRAVEYARD" in Pixelify Sans (~6 logical px, tracked out, `#A89F8E`), on the same dark box style as the examine box. Fade in over 0.4 s, hold 3 s, fade out.
- Fonts are self-hosted (`@fontsource/jacquard-24`, `@fontsource/pixelify-sans`) or converted to bitmap fonts. If text renders into the pixel buffer, use whole-pixel sizes only.
- Hook it up: the title screen's **New Game** starts this scene (placeholder until the real opening exists).

## 7. Acceptance checklist

- [ ] At 1920×1080, with the hero at the start and a move order to (520, 300), the frame matches `reference/undercroft_mockup_1920x1080.png`, apart from dust motes, flicker and the UI text.
- [ ] Integer scaling only, letterboxed; no blurred or half pixels anywhere.
- [ ] The hero can't enter the statue, altar, rocks or chasm, and stops at the nearest walkable point when clicking there.
- [ ] The hero is hidden behind the statue when north of it; webs always draw over him.
- [ ] The hero is visibly darker in the shadows and brighter in the moonbeam or candlelight.
- [ ] All four hotspots show the exact `examine` texts from `scene.json`, by mouse and by keyboard.
- [ ] New Game → Undercroft works; the debug key returns to the title.
- [ ] Unit tests: nav grid built from the mask, A\* + smoothing (no path through blocked cells), nearest-walkable fallback, depth sort by baseY, point-in-polygon hotspot test, examine box stays on screen at all four edges.
- [ ] No new lint or type errors; existing tests pass.

When done, summarise the files added and changed, how to add a new scene (which files and which `scene.json` fields), and anything you skipped or assumed.
