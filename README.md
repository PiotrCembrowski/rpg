# The Ashen Vow

Pixel-art RPG. TypeScript + plain Canvas 2D, built with Vite, tested with Vitest. No game engine.

```bash
npm install
npm run dev        # http://localhost:5173
npm test           # unit tests
npm run lint
npm run typecheck
npm run build      # typecheck + production build into dist/
```

`?still` in the URL turns off the ambient ash/embers (so do OS "reduce motion" settings).
That makes the canvas match `docs/reference/` exactly.

## Rendering rules

- Logical resolution **320×180**. Scenes draw into a 320×180 back buffer at whole-pixel
  positions only. Sprites are never scaled by fractions or rotated.
- The buffer is copied to the visible canvas at the **largest whole-number scale that fits**
  the window in *device* pixels (1920×1080 → 6×). Smoothing is off. The rest is letterboxed
  in `#0B0A0D`. Options → Pixel scale can force 2×–6×. A forced scale that doesn't fit is
  clamped down to the largest one that does.
- Text and menus are a DOM overlay laid exactly over the canvas, so menu items are real
  `<button>`s. The overlay sizes everything in logical pixels via the CSS variable `--px`.
- Fonts (Jacquard 24, Pixelify Sans) are self-hosted from `@fontsource/*`. No runtime
  request to Google Fonts.

## Layout

```
assets/                      art + data (paths in heroes.json are relative to its folder)
  sprites/heroes/            aldric/elira/malachai/garron.png, heroes_sheet.png, heroes.json
  ui/title_bg.png
docs/reference/              title_scene_320x180.png / _1920x1080.png (for visual checks)
src/
  engine/                    framework-free plumbing
    scale.ts                 integer scale + letterbox maths
    display.ts               back buffer, scaled canvas, DOM overlay
    input.ts                 keyboard (arrows/WASD/Enter/Space/Esc/Backspace) + gamepad → actions
    scene.ts, loop.ts, fullscreen.ts, assets.ts
  game/
    heroes/                  typed hero data parsed from heroes.json; sprite anchor/animations
    save/SaveService.ts      localStorage `ashenVow.save.v1`, hasSave()/load()/save()
    settings/                localStorage `ashenVow.settings.v1`
    title/                   backdrop (bg + heroes + shadows) and ambient particles
    ui/                      MenuModel (pure navigation), MenuView (buttons), ConfirmDialog
    scenes/                  TitleScene, OptionsScene, PartyScene (placeholder first scene)
```

## Heroes

`assets/sprites/heroes/heroes.json` is the single source of truth. On load it is validated
into a `HeroDefinition`: `id, name, class, stats {hp, strength, defense, speed, faith},
faithAnchor, passives[]`. Stats are relative 1–10 ratings. A future balancing layer scales
hp/strength/defense/speed, while Faith feeds the resistance formulas directly. **Faith
replaces Magic**: the parser rejects any `magic` stat. Passives are stored as text only;
there is no combat system yet.

Sprites are anchored bottom-centre, with the feet on `feetRow` (60). Each hero has an
`animations` map, which holds only `idle` for now. Asking for `walk` or `attack` falls back
to `idle`, so new animation rows in the sheet won't change any callers.
