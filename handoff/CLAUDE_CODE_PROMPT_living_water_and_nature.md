# Task: living water, grass and trees on the world map (Godot 4.8)

You are working in the existing **Godot 4.8 / GDScript** project of THE ASHEN VOW, on the explorable **expanded world map** (`WorldScene`, `res://data/world2.json`). It was built from `CLAUDE_CODE_PROMPT_godot.md` and `CLAUDE_CODE_PROMPT_world_explore.md`.

**The goal:** the map art is painted (baked), so today its water stands still and its grass and trees look flat. Make the water **move** and look rich, and give the grass, fields, reeds and trees **life and texture**. It must stay **pixel art**:

- whole map pixels
- stepped animation
- dithered, not smooth
- night-dark, never glowing

Implement it in the project. Don't just describe it. Read the existing world-map code first and follow its conventions.

---

## 0. What is in this handoff

```
godot/assets/world2/fx_chunks/fx_{row}_{col}.png   effect maps, 512 px tiles aligned 1:1 with bg_chunks/bg_{row}_{col}.png
reference/water/fx_classes_and_flow_debug.png      what each map pixel is (colours below) + river flow arrows
reference/water/world2_art_3840x2160.png           the art without effects
tools/export_fx2.py                                how the maps were made (regenerate after any art change)
```

**`fx` pixel encoding (RGBA8, import Lossless, no mipmaps, Nearest):**

| Channel | Meaning |
|---|---|
| **R = surface class** | 0 none · 1 grass · 2 tree foliage · 3 lake · 4 river · 5 marsh water · 6 waterfall · 7 foam (unused for now) · 8 reeds · 9 lily pads · 10 field crops |
| **G = flow** | Rivers and waterfalls: screen-space direction, 0–255 → 0–2π (0 = +x, 64 = down the screen). Waterfalls are 64. |
| **B = distance** | Water: pixels to the nearest shore × 8 (cap 31 px). Foliage: pixels to the leaf edge × 16 (cap 15 px). Otherwise 0. |
| **A** | 255 |

Debug colours in the reference: grass light green, foliage dark green, lake blue, river cyan with arrows, marsh purple, waterfall white, reeds olive, lily teal, crops ochre.

---

## 1. Rules for every effect

1. **Pixel art only.**
   - Effects change whole map pixels.
   - Sampling offsets are whole pixels (±1, ±2).
   - Transparency is done with the 4×4 Bayer matrix (`Fx`), never smooth alpha.
   - No blur, no bloom, no sub-pixel motion.
2. **Stepped time.** Quantise animation time to **12 steps per second** (`t = floor(TIME * 12.0) / 12.0`). The water and grass then move like hand-animated pixel art, not like a video.
3. **Colours come from the art.**
   - An effect may brighten or darken the existing pixel, or move it towards a colour taken from the art's own palette: water highlight `#9AB0C4`, foam `#C4D0DA`, moonlit leaf `#4A6A5A`, grass tip `#5E7A4A`, flower white `#C8C8B8`, flower gold `#C9A961`.
   - **Hard limit: at most +28 brightness on a pixel, never more.** It is night. Effects are reflections of moonlight, not light sources.
4. **Background only.** The effects are part of the background. Characters, the depth test and the walk grid are unchanged.
5. **Settings → "Ambient motion": Full / Reduced / Off.**
   - Reduced: wind and water at half amplitude, no particles.
   - Off: the static art.
   - This is for players sensitive to motion. Save it with the other settings.
6. **Performance.**
   - Shader work runs on the GPU only, with no per-frame CPU work per pixel.
   - Particles are capped (section 5).
   - 60 fps on a mid-range laptop while walking.

---

## 2. One shader for the background: `world_fx.gdshader`

Give every background chunk `Sprite2D` a `ShaderMaterial` with `world_fx.gdshader`:

- Uniforms: `fx_tex` (the matching fx chunk), `wind_dir` (vec2), `wind_strength`, `motion_level` (0 / 0.5 / 1) and `chunk_origin` (the chunk's map position, so patterns stay continuous across tiles).
- Work in **map-pixel coordinates**: `p = chunk_origin + floor(UV * chunk_size)`. All noise is computed from `p`, so nothing seams at chunk edges.
- For offset sampling, read the neighbour pixel's colour with `texture(TEXTURE, uv + offset / chunk_size)`. **Only use it if the neighbour has the same fx class**, so silhouettes never smear.
- Near a chunk edge the neighbour may sit in the next chunk. Clamp the offset so it stays inside the chunk; a 1 px pattern difference at a chunk border is acceptable.
- Share one value-noise and hash function in a `.gdshaderinc`.

### 2.1 Rivers (class 4): flowing

- **Flow frame.** `f` is the unit vector from G. `u = dot(p, f)` (along the flow), `v = dot(p, perp(f))` (across).
- **Moving ripples:**
  - `r = noise(vec2(u * 0.18 - t * speed, v * 0.55))` with `speed` 5–7 px/s. Faster where the shore is close and the river is narrow (B small), slower in wide water.
  - Where `r > 0.72`: highlight. Mix 30–45% towards `#9AB0C4`, Bayer-dithered.
  - Where `r < 0.25`: darken by 10–14.
  - The result is short streaks stretched along the flow that slide downstream.
- **Wobble.** Shift the sample by `round(sin(v * 0.9 + t * 4.0))` px across the flow, only where B ≥ 2 px. The baked reflections then shimmer.
- **Banks.** Where B ≤ 1 px, add foam flecks: hashed pixels that appear and drift downstream, 1 in 6 of the bank pixels lit at a time.
- **Under bridges** the river keeps flowing: nothing special is needed, because bridge pixels are class 0.

### 2.2 Lake (class 3): wind on still water

- **Two crossing ripple sets** of short horizontal dashes (iso water reads as horizontal):
  - Set A: `noise(vec2(p.x * 0.12 + t * 0.8, p.y * 0.45))`.
  - Set B: `noise(vec2(p.x * 0.09 - t * 0.5, p.y * 0.38 + t * 0.2))`.
  - Light the pixels where either set passes 0.78, by +14 to +22 with the cool tint, and darken where either drops below 0.2.
- **Reflections of lights** (baked bright pixels in water, luminance > 0.45): break them up. Sample ±1 px horizontally, using a per-row phase that changes 4 times a second, so the reflection columns sparkle and waver.
- **Lapping shore.** Where B ≤ 2 px, a 1 px light line in `#9AB0C4` at 35% pulses in and out every 2.4 s, offset along the shore by noise so it never pulses all at once.
- **Moon path.** In the lake area directly below the moon, sparkle single pixels: up to 0.8% lit at once, each for 2–3 steps.

### 2.3 Marsh water (class 5): almost still, wrong

- Slow-drifting scum: a low-frequency noise moving at 0.6 px/s, darkening by 8 and greening slightly.
- No ripples except around particles (bubbles, section 5).
- Every 6–10 s, a slow dark swell crosses the marsh: a large noise band darkening by 10 as it passes.

### 2.4 Waterfalls (class 6) and their pools

- **Scroll the falling water down the screen.**
  - Sample the art at `p - vec2(0, mod(t * 48, 12))`, wrapping within the waterfall pixels. If the sampled pixel isn't class 6, use the pixel's own colour.
  - Add white streaks: hashed columns lit for 3–6 px, moving down at 60 px/s.
- **At the foot** (the lowest waterfall pixels of each column, and water pixels within 6 px below them): churning foam. A hashed pattern in `#C4D0DA` at 40–60%, re-rolled every step.
- **Spray particles** come from section 5.

### 2.5 Reeds (class 8) and lily pads (class 9)

- **Reeds sway** with the wind: sample offset `round(wind_strength * sin(p.x * 0.6 + t * 3.0 + gust(p)))` px horizontally, max ±1. Only use it if the source pixel is also class 8.
- **Lily pads:** a gentle brightness bob of ±6, phase from the hash of their pixel.

### 2.6 Grass (class 1): texture and wind

**Static enrichment** (fixed per pixel, from the hash of `p`):

- About 18% of pixels are "blade tips": +8 brightness towards `#5E7A4A`. About 10% are "blade roots": −8.
- Cluster them into 1×2 vertical tufts: a tip pixel above a root pixel.
- Flowers, only in open meadows: away from forest (the nearby fx is mostly class 1 within 6 px), not on roads, and only in low-frequency noise patches. At most 1 pixel in 250, `#C8C8B8` or `#C9A961`, at 70% so they stay night-dark.

**Wind:**

- A global gust field is a low-frequency noise moving with `wind_dir` at 14 px/s: `gust(p) = noise(p * 0.012 - wind_dir * t * 14)`.
- Where `gust > 0.6`, blade tips brighten a further +10 and shift sideways by 1 px, sampling only grass. This is a visible wave rolling across the meadows.
- Elsewhere, no movement.

### 2.7 Field crops (class 10)

- The same gust field, stronger: the crop rows brighten +14 and shift 1 px.
- The waves follow the furrow direction, so sample the shift along the field's long axis. Use x, since all fields are aligned to x.

### 2.8 Tree foliage (class 2): texture, moonlit edges, wind

**Static enrichment:**

- **Leaf clusters:** a hashed 2×2 cell pattern. Each cell gets a random brightness of −8, 0 or +6, so canopies read as clumps of leaves instead of flat colour.
- **Moonlit rims:** pixels at the leaf edge (B ≤ 1) whose pixel **above** is not foliage get +10 towards `#4A6A5A`. These are the moonlit crowns. Pixels at the edge whose pixel **below** is not foliage get −10, the shaded undersides.

**Wind:**

- Canopy interiors (B ≥ 2 px): where the gust passes, sample offset ±1 px horizontally from foliage-only sources, so crowns ripple as the wind crosses the forest.
- Edges (B < 2) never shift, so silhouettes stay stable against the depth map.
- **Rustle:** 1 in 40 interior pixels toggle −6/+6 every 3 steps while the gust is over them.
- **Autumn trees** keep their colour. Their leaves also feed the falling-leaf particles (section 5).

---

## 3. Wind

A `Wind` autoload or a node in `WorldScene`:

- `wind_dir`: a mostly west → east vector that drifts ±25° over minutes.
- `wind_strength`: 0.3–1.0, with gusts every 8–20 s.

It feeds the shader uniforms and the particles. The baked chimney smoke can't move, but the optional extra smoke puffs and the falling leaves follow the wind.

---

## 4. Character and water

When Aldric (or any actor) walks on a bridge or wades in the marsh:

- **Marsh:** the existing wading cut is kept. Add expanding ripple rings at his feet: 2 px rings in `#9AB0C4` at 50%, growing for 0.6 s, one every 0.4 s while moving.
- **Near rivers and the lake:** nothing changes. Characters never stand on water.

---

## 5. Pixel particles: a `PixelParticles` node in the stage

Draw whole pixels with `draw_rect(Rect2(x, y, 1, 1))` at integer positions. Don't use `GPUParticles2D` here: the Compatibility renderer and pixel snapping make it unreliable for 1-pixel art. Spawn only inside the camera view plus a 32 px margin. **Global cap: 400 live particles.**

| Effect | Where | Look |
|---|---|---|
| Waterfall spray | foot of each waterfall (class 6 bottom pixels) | 8–14 pixels `#C4D0DA` arcing up 4–10 px and falling, life 0.6 s; plus a 1-pixel mist pixel drifting up 12 px, Bayer-faded |
| Marsh bubbles | random marsh-water pixels near the camera, 2–3 per second | a 1 px dot that becomes a 3 px ring and vanishes (0.5 s) |
| River debris | on rivers, 1 per 3 s per visible river | a 1–2 px dark leaf or twig drifting along the flow at the river speed, until it leaves the water |
| Falling leaves | from autumn and leaf trees inside the view, 1 per 2 s | 1 px `#9A7034` or `#46683A` falling 20–40 px with wind drift and a 1 px zig-zag |
| Fireflies | at night, within 40 px of water or forest edges, max 20 | 1 px `#E8D890` blinking (on 0.3 s, off 1–3 s), drifting slowly |
| Moths | around warm lights in view, max 3 per light | 1 px circling the light at 6–10 px radius |

---

## 6. Debug and checks

- **F1 debug menu:**
  - toggle each effect group (water, grass, trees, particles)
  - show the fx classes in their debug colours
  - freeze time
- **Capture mode:** effects frozen at `t = 0`. In that state, set Off must match `world2_art_3840x2160.png` exactly, and Full at `t = 0` may differ only on fx pixels.
- **Tests (pure logic or shader-free where possible):**
  - fx chunk loading and alignment, by sampling known pixels from `fx_classes_and_flow_debug.png` positions
  - stepped time
  - the "Ambient motion" setting persists
  - particle cap
  - particles spawn only inside the view margin
- **Visual report:** for each, include 3 captures 1/12 s apart and a short GIF if your tooling allows:
  - the Stonebridge, river and lake
  - the west waterfalls and gorge
  - the marsh with Aldric wading
  - a meadow and the forest edge in a gust

---

## 7. Later (don't do now; leave a hook)

The same `world_fx` approach should later cover Ashford town (its river and ponds) and its interiors. That needs fx maps for those scenes, made by a version of `tools/export_fx2.py` run on their renders. Make the shader and the particle node reusable for that: the scene only supplies the fx chunks.
