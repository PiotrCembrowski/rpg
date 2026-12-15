# Task: add the four pixel-art heroes and the title screen to THE ASHEN VOW

You are working in the existing game repository. Implement the four playable heroes (pixel-art sprites + data) and the opening/title screen with **New Game**, **Load Game** and **Options**.

The art and data are in this handoff folder. Copy them into the repo's asset folder (follow its existing layout); do not redraw or "clean up" the pixels.

```
ashen-vow-handoff/
  assets/sprites/heroes/aldric.png      40×64, transparent
  assets/sprites/heroes/elira.png       40×64
  assets/sprites/heroes/malachai.png    40×64
  assets/sprites/heroes/garron.png      40×64
  assets/sprites/heroes/heroes_sheet.png 160×64 (same four, left→right: aldric, elira, malachai, garron)
  assets/sprites/heroes/heroes.json     stats, Faith anchors, passives, sheet frames, title-screen positions
  assets/ui/title_bg.png                320×180 title background (no heroes)
  reference/title_scene_320x180.png     background + heroes composited — what the screen must look like
  reference/title_scene_1920x1080.png   the same at 6× for checking
```

## 0. Before writing code

1. Inspect the repo: engine/framework (Phaser, PixiJS, plain Canvas, React + Canvas, …), language, build tool, scene/state system, existing asset loader, input handling, save system, settings storage. Write a short plan of where each piece goes.
2. Follow the repo's existing conventions. Use TypeScript if the project does. Don't add a new engine or big dependencies.
3. If the project already defines heroes, classes or a Magic attribute, list the conflicts and resolve them toward this spec (Faith replaces Magic — see the master prompt section "FAITH INSTEAD OF MAGIC").

## 1. Pixel-perfect rendering (applies to everything below)

- Logical resolution **320×180**. Scale to the window by the **largest whole number** that fits (1080p → 6×), letterbox the rest with `#0B0A0D`.
- Nearest-neighbour everywhere: disable image smoothing (`ctx.imageSmoothingEnabled = false`, Phaser `pixelArt: true` / `roundPixels: true`, Pixi `SCALE_MODES.NEAREST`, CSS `image-rendering: pixelated`).
- Positions snap to whole logical pixels. Never scale sprites by fractions; never rotate them.

## 2. Heroes

1. Load the four sprites (individual PNGs or `heroes_sheet.png` with the frames in `heroes.json` — pick whichever fits the loader).
2. Create a typed hero definition from `heroes.json`: `id, name, class, stats {hp, strength, defense, speed, faith}, faithAnchor, passives[]`. Stats are relative 1–10 ratings: keep them as the base values and let the existing balancing layer scale HP/Strength/Defense/Speed. **Faith is used directly** by the resistance formulas.
3. Sprite anchor: bottom-centre, feet on row 60 of 64 (`feetRow`). All four share one ground line.
4. Only static front-facing frames exist now. Structure the code so idle/walk/attack frames can be added later as extra sheet rows without changing callers (e.g. an `animations` map with a single `idle` frame for now).
5. Don't implement combat or Faith passives beyond storing them on the hero, unless the repo already has a combat system that needs them — then add the data fields and leave a clear TODO.

## 3. Title screen

Reference: `reference/title_scene_320x180.png`. Layout in logical pixels (multiply by the scale):

**Scene**
- Draw `title_bg.png` at (0,0).
- Draw the heroes in this order (later = in front), top-left positions: Elira (156,112), Aldric (188,112), Father Malachai (222,112), Garron (256,112).
- Under each hero two shadow rows in `#080706`: a 24×2 rect at (x+8, y+61) and a 30×1 rect at (x+5, y+62).
- Ambient motion (subtle, optional but wanted): 40–60 ash pixels drifting slowly down-left (`#4A4641`, `#5E5A55`) and a few ember pixels drifting up (`#D9694F`, `#B5473A`), wrapping around. Integer positions only. No other animation.

**Text** (left side, over the dark sky)
- Title "The Ashen" / "Vow" on two lines, font **Jacquard 24**, colour `#ECE4D3`, hard drop shadow offset 1 logical px right and down in `#3E1E1A`. Left edge x=22, top y=25, about 28 logical px per line. If the engine draws text into the pixel buffer, render at whole-pixel sizes only; otherwise use a DOM/UI overlay scaled with the canvas.
- Tagline under it: "STEEL · SACRIFICE · FAITH", **Pixelify Sans**, wide letter spacing, `#C9A961`, about 4 logical px tall.
- Self-host the fonts (e.g. `@fontsource/jacquard-24`, `@fontsource/pixelify-sans`) or bitmap fonts; no runtime Google Fonts request.

**Menu** (x=22, starting y≈107, ~13 logical px between items, Pixelify Sans ~9 logical px tall)
- Items: **New Game**, **Load Game**, **Options**.
- Selected item: `#D8BC78` with a small gold pixel cross cursor (5×7: vertical bar + bar on row 2) to its left. Unselected: `#A89F8E`. Disabled: `#5E5A55`, skipped by keyboard navigation.
- Input: ↑/↓ and W/S move, Enter/Space confirm, mouse hover selects and click confirms, gamepad d-pad + A if the repo supports gamepads. Wrap around at the ends.
- **New Game** → start the game's first scene (if there is none yet, a placeholder scene that shows the four heroes and "Back" to return). If a save exists, ask "Start a new game? Your current progress will not be deleted." only if the save system overwrites slots — otherwise just start.
- **Load Game** → disabled when no save exists (check the repo's save system; if none exists, create a tiny `SaveService` with `hasSave()` backed by `localStorage` key `ashenVow.save.v1`). When enabled, open the load screen or load the latest slot.
- **Options** → an options screen in the same style with: Music volume, SFX volume (0–10 steps), Fullscreen on/off, Pixel scale (Auto / 2× / 3× / 4× / 5× / 6×), Back. Persist to `localStorage` key `ashenVow.settings.v1` (or the repo's settings system). Esc/Backspace = Back.

**Footer**
- Bottom-left (x=23, y≈171): version from `package.json`, `#6E6A64`, tiny pixel font.
- Top-right: "↑ ↓ choose · Enter confirm" hint, `#6E6A64`. Hide it on touch devices.

**Accessibility**
- Menu reachable by keyboard only. If a DOM overlay is used, menu items are real `<button>`s with visible focus.

## 4. Acceptance checklist

- [ ] At 1920×1080 the title screen matches `reference/title_scene_1920x1080.png` pixel for pixel in the scene (text aside), with no blurred or half pixels.
- [ ] At other window sizes the scale is a whole number and the image is letterboxed, never stretched.
- [ ] All three menu items work with keyboard and mouse; Load Game is disabled with no save.
- [ ] Options persist across reloads.
- [ ] Hero data loads from `heroes.json`; no Magic attribute anywhere for heroes.
- [ ] No new lint/type errors; existing tests still pass. Add unit tests for: menu navigation (skip disabled, wrap), `hasSave()`, settings persistence, integer scale calculation.

When done, summarise what you changed, where the files went, and anything you couldn't do or had to assume.
