# Task: rebuild the battle screen of THE ASHEN VOW with the grim battle art

## Goal

The current battle screen puts flat, front-facing sprites in two lines with HP cards underneath. It looks like a toy. Rebuild its **presentation** so it matches `reference/battle_command_1920x1080.png` and `reference/battle_strike_1920x1080.png`:
- the two sides face each other in fighting stances, in staggered rows with depth
- the art is grim: realistic proportions, worn materials, moonlight, fog, and undead that glow
- the interface reads at a glance: a turn-order bar, target brackets, a command menu next to the active hero, party cards
- actions land: a dash, a hit flash, a slash arc, damage numbers, a short screen shake

Keep the existing battle **rules** (turn order, damage, Faith/Resolve/Devotion/Focus/Guard resources, weaknesses). This task replaces what the battle looks like and how actions are played on screen. It does not change the maths.

This builds on the earlier handoffs: a 640×360 logical resolution scaled by whole numbers only (3× at 1080p), nearest-neighbour sampling, and the project fonts Pixelify Sans and Jacquard 24. If any of these are missing, build the minimum needed first and say so.

## Handoff contents

```
battle/arena/graveyard_bg.png      640×360 backdrop, already colour-graded (sky, moon, chapel ruin, fence, headstones, ground)
battle/arena/graveyard_fog.png     640×360 RGBA fog overlay, drawn IN FRONT of the fighters
battle/arena/vignette.png          640×360 RGBA black vignette, drawn last before the UI
battle/arena/formation.json        slot positions (feet points), the demo encounter, Oath Strike demo numbers
battle/sprites/*.png               128×128 battle sprites: aldric, aldric_strike, elira, malachai, garron, skeleton, wraith, ghoul
battle/sprites/sprites.json        per sprite: anchor, facing, bounds, targetBox, light points, ground light, portrait crop, shadow width
battle/portraits/*.png             24×24 portraits for the turn bar and party cards
reference/battle_command_1920x1080.png   target look: command phase (art only, no UI)
reference/battle_strike_1920x1080.png    target look: Oath Strike connecting (art and VFX, no UI)
reference/sprite_lineup_x3.png           all seven combatants side by side
tools/engine.py, sprites.py, compose.py, arena_src.png   the Python generator that made the art (see section 9)
```

Copy the assets into the repo's asset folders following its conventions. **Do not edit, recolour, filter or resample the pixel art.** The new sprites replace the old 64×96 battle sprites. Any code that assumes the old size must read the sizes from `sprites.json`.

## 0. Before writing code

Inspect the repo and find:
- the battle scene and its state machine (turns, commands, targeting)
- how sprites are drawn and scaled
- the UI layer (canvas, DOM or engine UI)
- input handling
- fonts and audio

Write a short plan that maps each section below onto the existing code. Reuse what exists, follow the repo's conventions, and use TypeScript if the project does. If the existing battle draws placeholder rectangles or front-facing sprites, replace that rendering path; don't keep both.

## 1. Rendering rules (non-negotiable)

- Draw the arena and the combatants into a **640×360 offscreen buffer**, then scale it up by a whole number with nearest-neighbour sampling (`imageSmoothingEnabled = false` or the engine's equivalent). Letterbox if the window is not an exact multiple.
- Every sprite position is rounded to **whole logical pixels** before drawing. Tweens can run in floats, but the draw position is `Math.round`.
- Never rotate, scale or blur a sprite. Mirroring is not needed: heroes already face left and the undead face right.
- Effects that brighten (glows, flashes) are added in logical pixels with the Bayer dither described below. Don't use soft CSS or WebGL blur glows; they break the pixel look.

### Layer order, back to front

1. `graveyard_bg.png`
2. **Ground lights** (section 4): the wraith's cold pool and the crucifix's warm pool
3. **Contact shadows**, one per combatant: two ellipses centred on the feet point. The inner one is `shadowWidth × 7`, colour `rgba(2,3,4,0.67)`. The outer one is `(shadowWidth+12) × 11`, colour `rgba(2,3,4,0.24)`. The inner ellipse spans y−4 to y+3.
4. **Afterimages** (only during dashes)
5. **Combatants**, sorted by feet y and then by x (ascending). Each one is drawn at `(slot.x − 64, slot.y − 124)`; the anchor in `sprites.json` is `[64,124]`.
6. **Sprite glows** (section 4)
7. **VFX in front of the fighters**: slash arcs, sparks, holy light
8. `graveyard_fog.png`
9. `vignette.png`
10. **Screen flash**, if any
11. **UI**: drawn at output resolution so the text stays crisp (section 6)

The **screen shake** offsets layers 1 to 10 together, by whole logical pixels. The UI never shakes.

## 2. Staging (`formation.json`)

- Enemies stand on the left and face right; heroes stand on the right and face left. Nobody faces the camera.
- Each side has 4 slots in two staggered rows. The front row sits lower on screen (y≈306–308) and the back row higher (y≈268–276).
- Default hero slots: Aldric front-left, Garron front-right, Elira back-left, Malachai back-right.
- The demo encounter is: wraith, skeleton, ghoul, skeleton. Use it for a debug battle you can launch from the title screen's Options or a dev key.
- For encounters with fewer than 4 enemies, fill the front slots first. If an encounter needs more slots, add them to `formation.json` (the same pattern, 40–50 px apart) rather than squeezing sprites together.

## 3. Idle life (no new frames needed)

- Each hero bobs 1 px down and back every 1.2 s, with the phase offset per hero so they don't move in sync.
- The skeletons sway 1 px sideways on a 1.6 s cycle.
- The ghoul bobs 1 px down and back every 0.9 s; it should feel twitchy.
- The wraith floats: `y offset = round(2·sin(t·1.7))`. Its shadow shrinks by 4 px at the top of the float.
- Light flicker: each skeleton's ember eyes multiply their `k` by a random value in 0.7–1.0, changing every 120–200 ms. The crucifix pulses `k` between 0.75 and 1.0 every 2.4 s. The wraith pulses its `k` between 0.8 and 1.0.
- A dead combatant doesn't idle.

## 4. Lights and glows (`sprites.json`)

Bayer 4×4 matrix (divide by 16): `[[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]]`. `B(x,y)` is the matrix value at `(x mod 4, y mod 4)` in screen logical pixels.

**Sprite glow.** For each entry in `lights`, where `(x,y)` is sprite-local, so the world position is `slot + (x−64, y−124)`:
```
d  = distance(pixel, light)
g  = clamp(1 − d/(r·2.2), 0, 1)² · k · 0.55
gq = floor(g·5 + B) / 5
rgb += color · gq · 0.45            (additive, clamp at 255)
```
Apply this over every pixel in the bounding square, including the ground and the background. That's how the wraith's hand lights the grass. Precompute one stamp per light and redraw it only when `k` changes. A 128×128 additive stamp per light is cheap.

**Ground light**, with `groundLight {dx, dy, w, color, k}` centred at `feet + (dx, dy)`:
```
d  = sqrt(((x−cx)/w)² + ((y−cy)/(w·0.28))²)
g  = clamp(1 − d, 0, 1)^1.5 · k
gq = floor(g·4 + B) / 4
rgb += color · gq · 0.35
```
This is drawn under the shadows and the combatants. Hide a combatant's lights and ground light when it dies.

## 5. Action presentation

Build a small **timeline player** for actions: a list of steps with durations, like the cutscene system. Each command (Attack, skills, Items) maps to a timeline. All timings are in ms.

### Oath Strike (Aldric's signature skill; the numbers come from `oath_strike_demo`)

1. **Banner** (0–500): a top-centre banner reading "Oath Strike" in Jacquard 24, colour `#F0DCA0`. It sits on a dark band with gold top and bottom rules (3 px at 1080p) and fades in over 120 ms.
2. **Dash** (150–330): Aldric moves from his slot to `strike_at`. Use ease-in quad for the first half and a linear rush for the second. Every 60 ms, drop an **afterimage**: the sprite's silhouette filled with `rgb(90,100,140)` at alpha 40, then 22, then fading out over 200 ms.
3. **Swap** at 330: draw `aldric_strike.png` instead of `aldric.png`.
4. **Impact** at 340:
   - **Hit-stop:** freeze all motion for 90 ms.
   - The target flashes as a **white silhouette** (all opaque pixels become #FFFFFF) for 2 frames, then shows normally for 2 frames, then white for 2 more.
   - The target is knocked back by `target_nudge`, −12 px, and eases back over 250 ms.
   - **Screen shake:** 2 px, random direction, 6 steps over 180 ms.
   - **Screen flash:** an additive radial glow centred on the arc centre (rx 120, ry 90), strength 0.22, fading over 200 ms.
5. **Slash arc** (340–600): three concentric arcs around `(cx,cy)` with radii 50/46/55 and widths 3/2/1, coloured `#FFF6D6`, `#E8C878` and `#C9A961` (alpha 160 on the last). They sweep clockwise from 120° to 300°, drawn as 1 px logical lines. Add 30 spark pixels and 6 bone-shard pixels that fly outward with gravity and fade out over 400 ms.
6. **Damage number** (360–1100): see the next section.
7. **Return** (700–1000): hold the strike frame until 700 ms, swap back to `aldric.png`, and walk back to the slot with ease-out.

### Generic attacks and hits

- **Melee heroes** (Aldric's Attack, Garron): use the same dash → impact → return pattern without the banner. Garron's lunge is short: 40 px, then back.
- **Elira:** the arrow is a 1 px line with a 3 px head. It travels from her draw hand (sprite-local x 46, y 40) to the targetBox centre in 180 ms, then the impact plays.
- **Malachai's holy skills:** the crucifix light's `k` ramps to 2.0. Then a dithered warm column (`#E8B860`) falls onto the target from above, followed by the impact. Undead hit by a holy skill flash gold-white instead of white.
- **Enemies attacking:** skeletons and the ghoul lunge right 30 px. The wraith glides without a walk bob and its fingers' light brightens; the hit hero flashes in a cold tint `#9FD0F4`.
- **Damage numbers:** Pixelify Sans Bold at 1080p, 44 px. Colours: white for normal damage, `#F0A050` for weakness hits, grey `#8C8780` for resisted hits, green `#6EC07A` for heals. Use a 3 px `#08080F` outline (4-way text shadow). The number pops from scale 1.4 to 1.0 in 120 ms, rises 24 px over 700 ms, then fades. A tag above it ("WEAK!" or "RESIST") is 28 px, letter-spaced 0.12 em, rotated −4°. Place the number at the top-centre of the target's `targetBox`.
- **Death:** the target flashes white once. Then it dissolves over 600 ms: drop pixels using the Bayer threshold rising from 0 to 1, darkest first. Skeletons also spray 8 bone-shard pixels. The wraith fades upward instead (the threshold rises from the bottom row). The combatant's lights die with it.

## 6. Interface (exact values at 1920×1080; divide by 3 for logical pixels)

Fonts: Pixelify Sans for all UI text, Jacquard 24 for banners. The palette:
- background panels: `rgba(18,16,24,.94)` → `rgba(10,9,14,.94)`
- panel border: `#2E2A36`
- gold: `#C9A961`; light gold: `#E8D49A`
- enemy red: `#B5473A`
- text: ivory `#ECE4D3`, `#C8BFAE` and `#8C8780`

**Turn order bar** (top-left at 36,28):
- A panel with the label "TURN" (20 px, letter-spacing 0.2 em, `#A89F8E`).
- The current actor's portrait is 84×84 with a 3 px gold border and a gold glow.
- Next comes a 2 px divider.
- The upcoming turns follow as 56×56 portraits: heroes framed in `#8E6F34`, enemies in `#B5473A`.
- Draw portraits at a whole-number scale from the 24×24 files (3× gives 72; centre it in the frame).
- When a turn ends, the strip slides one slot left in 200 ms.

**Battle log line** (40,142, 20 px, `#C8BFAE`, 2 px dark shadow): for example "Aldric's turn. Choose a command." or "Aldric: **Oath Strike!** The skeleton shatters." with the skill name in light gold.

**Command menu**, shown beside the active hero; for Aldric it sits at 840,250, width 400:
- a header with the name in light gold (24 px) and a subtitle on the right in `#8C8780` (for example "Lord of Ashford")
- the rows: Attack, the signature skill with its cost on the right, Guard, Items (count on the right), and Flee (dimmed when you can't flee)
- the highlighted row has a light-gold → gold gradient background, dark text and a ▶ marker
- under the menu, a one-line description box, for example "A sworn blow. Heavy damage to one foe, +50% against the undead."
- for the other heroes, put the menu to the left of their sprite, clamped to the screen

**Active-hero marker** (drawn in logical pixels as part of layer 3, under the sprite): a dotted gold ring `#C9A961` around the active hero's feet, with radii 26×7. It is made of 2×1 px dots every 12°, rotating 12° every 150 ms. It appears in the command reference image.

**Targeting:**
- Four corner brackets (22×22, 5 px `#E8D49A` strokes) around the target's `targetBox`, with 4 px of padding. They pulse 2 px in and out every 0.8 s.
- Above the brackets: the target's name (22 px bold), then weakness tags (for example a `WEAK · HOLY` chip with a `#8E6F34` background and dark text), then a 180×10 HP bar in `#C8463A`.
- Left and right move between targets in the same team; switching snaps the brackets over 100 ms.

**Party cards**, along the bottom (36 px margins, 18 px gaps, flexible widths, bottom 26):
- Each card holds a 78×78 portrait, the name and "Faith N" on the right, an HP bar (green `#6EC07A`, current/max) and a resource row of pips:
  - Aldric: **Resolve** (gold, 5)
  - Elira: **Focus** (green `#7AB06A`, 4)
  - Malachai: **Devotion** (ivory `#E8D9AE`, 10 narrow pips)
  - Garron: **Guard**
- The active hero's card lifts 14 px with a gold border and glow; the other cards have a `#2E2A36` border.
- HP changes animate over 400 ms, with a white "lost" segment that drains after a 300 ms delay.

## 7. Audio hooks (optional assets)

Call `sfx(id)` at: dash, impact (`hit_heavy`), arrow release, holy chime, bone shatter, wraith hiss, and menu move and confirm. If an asset is missing, do nothing and log it once.

## 8. Acceptance checklist

- [ ] With the debug battle open and no UI, a 1920×1080 screenshot matches `reference/battle_command_1920x1080.png`: the same positions, glows, fog and vignette. Small pixel differences from dithering are fine.
- [ ] Triggering Oath Strike and pausing at 360 ms matches `reference/battle_strike_1920x1080.png` closely, apart from the UI.
- [ ] No blurred or filtered pixels at 1×, 2× or 3×; no sprite at a fractional position.
- [ ] The heroes face left and the undead face right; the draw order is correct where sprites overlap.
- [ ] The ember eyes flicker, the crucifix pulses, the wraith floats, and nothing idles in sync.
- [ ] Every command plays a readable action: anticipation, impact (hit-stop, flash, shake), number, recovery.
- [ ] The UI is crisp at 1080p, and the menu, brackets and cards follow section 6.
- [ ] The battle rules are unchanged: existing tests pass, and a full fight against the demo encounter can be won and lost.

When done, report what you changed, where each section lives in the code, and anything you couldn't match.

## 9. The generator (`tools/`), for future art only

`tools/` holds the Python that produced every sprite (`engine.py` is a part-based shading engine; `sprites.py` has one function per pose; `compose.py` builds the reference scenes). It needs Python 3 with numpy, scipy and Pillow. Running `python compose.py` from `tools/` rebuilds the sprites and the scenes.

- It is not part of the game build. Don't port it or call it at runtime.
- To make **new poses or animation frames** (idle breathing, attack wind-ups, hit reactions, death) that match the style, copy a pose function in `sprites.py`, change the joint coordinates and render it. Keep the 128×128 canvas and the `[64,124]` anchor.
- If you add frames, extend `sprites.json` with a `frames` list per sprite, and have the renderer play them instead of the idle bob.
