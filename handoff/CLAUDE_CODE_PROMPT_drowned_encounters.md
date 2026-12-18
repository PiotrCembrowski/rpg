# Task: the Drowned — more fights near water (Godot 4.8)

You are working in the existing **Godot 4.8 / GDScript** project of THE ASHEN VOW. The explorable world map (`world2.json`, its regions, danger levels and encounter pools), the CTB battle system, the Faith system and the levelling system from the earlier prompts are already in place.

**The goal:** water on the world map is dangerous. Close to the lake, the rivers and the marsh, fights happen **more often**, and most of them are against **the Drowned**:

- villagers and fishermen the water took, risen as zombies
- grey-green and bloated
- weed in their hair
- dripping

Two new enemies, their skills and statuses, the encounter rules, a small ambush beat and the battle presentation.

Implement it. Don't just describe it. Read the existing encounter, battle and data code first, then extend it in the same style. Never hardcode numbers that belong in the JSON files.

---

## 0. What is in this handoff

```
godot/assets/battle/sprites/drowned.png, drowned_fisherman.png    128x128, anchor [64,124], face right (like every enemy)
godot/assets/battle/portraits/drowned.png, drowned_fisherman.png  24x24 turn-order portraits
godot/assets/world2/near_water.png        1024x1024 L8: cells to the nearest water (cap 255); same grid as walk.png (cell = 4 world units)
godot/assets/world2/near_water_kind.png   1024x1024 L8: nearest water type: 1 lake, 2 river, 3 marsh, 0 none
godot/data/design/enemies_drowned.json    the two enemies -> merge into enemies.json
godot/data/design/statuses_drowned.json   grasped, ensnared, dirge, pull_to_front -> merge into your status data
godot/data/design/encounters_water.json   the near-water rules and pools -> merge into world2.json "encounters.water"
godot/data/design/battle_sprites_drowned.json  sprite metadata -> merge into the battle sprites.json
reference/water/drowned_enemies_x3.png, drowned_in_battle_preview.png, near_water_zone_debug.png
```

Import both grid PNGs as **Lossless, no mipmaps, no filter**. Read them as `Image` data, not as textures.

---

## 1. Merge the data (adapt it to the real schema)

- Open the real `enemies.json`, the status data, `sprites.json` and `world2.json`. The handoff files follow the design files as I last saw them. If a field name differs in the real files (for example `atk` instead of `attack`, or how actions and weights are written), **rename the field to match the project**. Don't add a second schema.
- The stats are tuned to sit between skeleton (hp 56) and ghoul, and below the wraith:
  - The Drowned is a common foe, xp 14.
  - The Drowned Fisherman is a dangerous one, xp 24, and appears from danger 2.
  - **Check them against `balance.json` and the levelling curve.** If your hero numbers at level 3–6 make them clearly too weak or too strong, adjust them and say what you changed and why.
- **Damage types.** Both are `unholy` (holy damage and Malachai's holy skills work on them as on other undead), weak to holy, and resist pierce: arrows and spears go through waterlogged flesh. The Drowned is also weak to blunt.
  - If the game has no blunt type, keep only what exists and note it.
  - The resist on pierce matters: Elira and Garron are weaker here, Aldric and Malachai stronger. Don't remove it.

---

## 2. Skills and statuses

Implement the actions through the existing enemy-action system. Add new mechanics only where one is missing.

### The Drowned

- **Clutching Grasp** (weight 3): blunt, 0.8× damage. 60% chance to apply **grasped**: the hero's next turn is delayed by 25 CTB ticks. It is a physical status, so Faith doesn't resist it. It ends when the Drowned that grasped dies, or after the hero's next turn.
- **River Retch** (weight 1): 0.55× blunt damage to the whole front row.

### The Drowned Fisherman

- **Gaff Hook** (weight 3): pierce, 1.1×. It can target **any row**. It **pulls the target forward**: a back-row hero swaps places with the front-row hero in the same slot. The swap does no damage.
  - If the game has no rows, make it target the hero with the lowest defense and add *grasped* instead. Note this.
- **Haul the Net** (weight 2): 0.4× blunt to one row. 45% chance per hero to apply **ensnared**: next turn delayed by 40 ticks, and the hero cannot guard an ally.
  - **Cutting free:** any ally can spend their action to remove *ensnared* from one hero ("Cut Free" appears in the action menu only while someone is ensnared).
  - Elira and Garron carry blades: for them it is a free action, once per battle each.
- **Drowning Dirge** (weight 1): a **magic** status against all heroes, potency 5, using the **existing Faith resist formula** in `faith.json`. Each hero who fails gains +4 Corruption.
  - Holy Absolution (or your equivalent cleanse) removes it as it removes other corruption.
  - This is the one place where Faith protects against the Drowned. Keep it so.

### AI

- Use action weights, but:
  - The Drowned prefers the hero with the lowest current HP%.
  - The Fisherman uses Gaff Hook on a back-row hero when one is alive, and doesn't cast the Dirge twice in a row.
- **Several Drowned focusing on one hero is intended.** It is their identity: they swarm.

---

## 3. More fights near water

Encounters come from the existing step/distance roll in the world-map controller. Extend that roll; don't build a second encounter system.

1. **Look up the water.**
   - `near = near_water.get_pixel(cx, cy).r8` and `kind = near_water_kind.get_pixel(cx, cy).r8`, with the walk-grid cell under Aldric.
   - Cache both `Image`s once in `WorldScene`.
2. **The near-water zone is `near ≤ nearWaterCells` (10 cells ≈ 40 world units).** The marsh interior counts too: marsh water is walkable and its distance is 0.
3. **Chance:**
   - Inside the zone, multiply the region's encounter chance by `chanceMult` (2.2).
   - At night (in-game hours `nightHours`) multiply by `nightMult` (1.4) as well.
   - At night, regions with danger 0 near water act as danger 1. The safe meadows by the lake are not safe after dark.
4. **Never inside safe places.** Keep every existing no-encounter rule: town, chapel, inside location triggers, the first steps after a fight, the cutscene lock and so on. Water doesn't override them.
5. **Choosing the fight.** When an encounter fires inside the zone:
   - With probability `drownedShare[kind]` (lake .70, river .75, marsh .90), pick a group from `encounters.water.pools[danger]`.
   - Otherwise use the region's normal pool.
   - Danger is the region's danger (raised to 1 at night as above), clamped to 1–3.
6. **Bridge ambush.**
   - The first time Aldric steps onto bridge cells (walk class 5) during one crossing, roll `bridgeAmbush.perCrossing` (5% by day, 12% at night).
   - On a hit, a drowned group attacks: they climb up from under the bridge.
   - Only one roll per crossing: reset when he leaves bridge cells.
7. **Save and load.** Nothing new to save except the settings. The encounter step counter already exists.

Expose `nearWaterCells`, `chanceMult`, `nightMult` and the shares in the **F1 debug menu**. Add a debug overlay that tints the near-water zone, matching `reference/water/near_water_zone_debug.png`.

---

## 4. Warnings and the ambush beat (world map)

The player should **feel** the danger before the fight:

- **Lurking.** At night, every 4–9 s, if Aldric is within the zone, show a small sign in water pixels within 120 px of him:
  - ripple rings, and sometimes a pale 3-pixel hand that rises 2 px and sinks
  - use the `PixelParticles` node from the living-water prompt if it exists; otherwise draw it with `draw_rect` the same way
  - no sound needed; if the project has an ambient-sound bus, add a soft splash
- **Ambush beat** before a drowned battle (0.9 s, skippable with confirm):
  1. Aldric stops.
  2. In the nearest water within 6 cells (or under the bridge), splash pixels, 2–3 hands breaking the surface, and rings.
  3. One intro line from `intro.lines`, in the existing message-box style.
  4. The usual battle transition.
- If the water is out of view, skip the visual and keep the line.

---

## 5. Battle presentation

- **Arena:** there is no riverbank arena art yet.
  - Use the **graveyard arena** with `fogColor` `#4A5A58` (green-grey).
  - Add slow **drip particles**: 1 px `#6A8A88` falling from each drowned sprite's lower half, 2 per second per enemy.
  - Make it a variant (`riverbank_tint`) so a real arena can replace it later.
- **Sprites:** merge `battle_sprites_drowned.json` into `sprites.json`. They face right like all enemies, anchor [64,124], with no floating bob. The Drowned shuffle: 1 px sway on a 1.2 s loop.
- **Hit and death.**
  - On hit: a spray of 6–10 water pixels.
  - On death (`collapse_splash`): the body sinks 8 px over 0.5 s while fading with Bayer dithering, and a puddle ring expands under it.
- **Status icons** for grasped (hand), ensnared (net) and dirge (use the curse icon if one exists). Show them in the turn order and above the hero, like the existing statuses.
- **Bestiary / codex** (if the game has one): add both, with one line each:
  - "The water keeps what it takes. Lately it has begun to give it back."
  - "He still hauls his net. Now he fishes for the living."

---

## 6. Tests and acceptance

- **Unit tests** (the project's existing test setup):
  - zone lookup at known cells: a lake shore cell, a far meadow cell, a marsh cell and a bridge cell, taken from the debug image
  - chance multipliers by day and at night
  - pool choice frequencies over 10,000 rolls, within ±2% of the shares
  - the bridge roll fires only once per crossing
  - safe places never fire
  - grasped and ensnared delay the turn by the right number of ticks and end correctly
  - Cut Free (including the once-per-battle free action)
  - Gaff Hook's swap
  - the Dirge uses the Faith formula, and Corruption rises only on a failed resist
- **Balance check:** simulate 500 battles of a level-4 party against each danger-2 and danger-3 drowned group with the game's auto-battle or a simple AI. Report:
  - win rate
  - average turns
  - HP left
  - the hit and miss rates on grasped and ensnared

  The target is a win rate of 85–95% at level 4 for danger 2, and 65–85% for danger 3. Adjust within the JSON if you're outside these, and report the changes.
- **Visual report:** screenshots of
  - the night lurk sign by the lake
  - the ambush beat at a river
  - a battle with three Drowned and a Fisherman, with ensnared and grasped icons visible
  - the death splash
  - the debug zone overlay

Finish with a short summary: what changed, numbers you adjusted, and anything you had to adapt because the real code differed from this prompt.
