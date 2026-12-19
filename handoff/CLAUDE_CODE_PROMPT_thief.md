# Task: the Thief — a human enemy in Ashford at night (Godot 4.8)

You are working in the existing **Godot 4.8 / GDScript** project of THE ASHEN VOW. Read the existing code first and extend it in the same style. Never hardcode numbers that belong in the JSON files.

**What already exists:**

- Ashford and its baked town scene: `assets/scenes/baked/ashford/scene.json`, with `spawn`, `exits`, `walk` grid, `npcs` and depth-tested actors.
- `GameState` with `time_hours` / `time_of_day()`, flags, the party and the bag.
- The CTB battle system, with enemy actions, statuses and the Faith rules.
- Quests (`quests.json`, quest log, markers), and the levelling and save systems.
- Possibly the sidebar menu and the drowned-encounter work, if those prompts were done.

**The goal:** the Thief is the first **human** enemy, and he lives **inside Ashford** rather than on the world map.

- At night he slips between back doors with a shuttered lantern.
- He sees Aldric and runs for a gate, or Aldric catches him and the party fights him.
- In battle he is fast, steals from the bag, dazzles, stabs the back row and tries to escape with the loot.
- At low HP he begs, and Aldric, as his lord, chooses: **spare him or finish it**.
- He carries the **chapel's silver candlestick**, which starts a small side quest to put it back.

The design is the sheet "Enemy · The Thief" on the Characters page of the design canvas; a copy is in `reference/thief/thief_enemy_sheet.png`.

Implement it. Don't just describe it.

---

## 0. What is in this handoff

```
godot/assets/battle/sprites/thief.png         128x128, anchor [64,124], faces right (like every enemy)
godot/assets/battle/portraits/thief.png       24x24 turn-order portrait
godot/assets/sprites/npc/npc_thief.png        35x65 town sprite, lantern shut (sneaking)
godot/assets/sprites/npc/npc_thief_lantern.png 35x65 town sprite, lantern open (spotted / fleeing)
godot/data/design/enemies_thief.json          stats, actions, flee and mercy rules        -> merge into enemies.json
godot/data/design/statuses_thief.json         "dazzled"                                   -> merge into your status data
godot/data/design/battle_sprite_thief.json    sprite metadata                              -> merge into data/battle/sprites.json
godot/data/design/town_thief.json             when he appears, route, speeds, vision, gates, group size, loot
godot/data/design/quest_stolen_silver.json    the side quest                               -> append to quests.json
reference/thief/  thief_enemy_sheet.png, thief_battle_sprite_x4.png, thief_battle_preview.png, thief_town_preview.png
tools/            sprites.py (thief()), engine.py (new materials soot/silver), thief_town.py — regenerate the art
```

Import all PNGs Lossless, no mipmaps, Nearest filter, like the other sprites.

---

## 1. Merge the data (adapt it to the real schema)

- **Merge** `enemies_thief.json`, `statuses_thief.json` and `battle_sprite_thief.json` into the real files. If a field name differs in the real schema, rename it to match the project. Don't add a second schema.
- **Human, not undead.**
  - `unholy: false` must mean that holy-only effects do nothing to him: Holy Water, the Vial of Holy Water, Wrath of Heaven, Oath Strike's `vsUndead` bonus.
  - **Check how the battle code reads `unholy` and `onlyUnholy` today.** If it assumes every enemy is undead, fix that in one place.
  - In the target menu, holy-only skills show as unavailable against him, with the reason "No effect on the living".
  - The Rite of Exorcism does nothing to a human who isn't possessed: show "He is not possessed" and refund the cost.
- **Balance.** The stats (HP 48, ATK 18, DEF 10, SPD 8, EXP 12) are a starting point between skeleton and ghoul.
  - Run the existing balance simulation, or a simple one: a party at level 2–4 against 1, 2 and 3 thieves.
  - Targets:
    - one thief: about 98% wins in 3–5 rounds
    - three thieves at level 3: 85–95% wins
    - at least one Pilfer in about half the fights
  - Adjust only the JSON, and report what you changed.

---

## 2. Battle behaviour

Implement the actions through the existing enemy-action system. Add new mechanics only where one is missing.

- **Quick Cut** (weight 3): slash, 0.8×, at a front-row hero.
- **Pilfer** (weight 2): slash, 0.4×.
  - Takes **one random consumable** from the party bag; count down its stack by one.
  - He holds at most 2 stolen items (`maxCarried`). With an empty bag, or with 2 items already held, Pilfer becomes a Quick Cut.
  - Show the stolen item's icon (or a small sack icon) floating above his sprite, and print "The Thief takes a Healing Draught!".
- **Lantern Flash** (weight 1, cooldown 2 of his turns): applies **dazzled** to one hero.
  - Dazzled delays the hero's next turn by 20 ticks and ends after that turn.
  - It is physical, so Faith doesn't resist it.
  - Effect: a 2-frame warm flash on the target (`#F2B65A`, Bayer-dithered, never a smooth fade).
- **Hidden Blade** (weight 1): pierce, 1.0×, at a **back-row** hero (Elira or Malachai, whoever is alive in the back row). Garron's **Brace** (`protectAlly`) intercepts it like any other attack.
- **Smoke and Run** (the `flee` block):
  - **When he starts:** at the start of his turn, if he holds stolen loot or is at or below 35% HP, he spends that turn on a **one-turn wind-up**. It shows the tell line from the data and a "fleeing" icon on him and in the turn order.
  - **Breaking it:** anything with `interruptsChannel` (Elira's Pinning Shot), stun or domination breaks the wind-up. He loses the turn and may try again later.
  - **Escaping:** if the wind-up survives to the end of his **next** turn, he leaves the battle in a puff of 1-px smoke. The items he holds are **lost** (removed for good, not returned), and he gives no EXP.
  - **Ending the battle:** if he was the last enemy, the battle ends with "The Thief escaped" and no victory fanfare. Other enemies keep fighting.
- **Mercy** (the `mercy` block):
  - **When:** at the start of his turn, at or below 20% HP, he **begs instead of acting**. This takes priority over fleeing and happens **once per thief**.
  - **The beat:** the battle pauses. He drops his knife (sprite nudge: 2 px down, knife pixels hidden if easy; otherwise just the pose nudge), and a dialogue box shows his line.
  - **The choice:** from Aldric if he is standing, otherwise from the first standing hero, with Aldric's text kept generic.
    - **"Spare him":** he leaves the battle; every item he stole is returned to the bag; he gives no EXP. Add `thief_spared` +1 in GameState and set `candlestick_returned_by_thief` (see section 4).
    - **"Finish it":** he dies with the normal death animation and EXP. Add `thief_killed` +1.
  - Neither choice changes Faith or Corruption now. The two counters are a hook for Aldric's arc later. Note this in your summary.
- **Defeat:** when he dies, the items he holds go back to the bag; print "Recovered: …".
- **Battle start:** if the party caught him unseen (section 3), every hero gets their first turn before any enemy. Use the existing "ambush" or first-strike mechanic if there is one; otherwise move the heroes' first-turn ticks ahead of every enemy. Show "Ambush!" in the encounter banner.
- **Arena:** the graveyard arena for now, with the encounter's arena id set to `"ashford_street"` and falling back to the graveyard when that arena doesn't exist yet. Leave a TODO for a town-street arena.

---

## 3. The Thief in Ashford (town map)

This is a **new kind of actor**: an NPC that moves, sees and can be chased. Build it as `TownThief` (a scene plus a script), placed by the Ashford scene when the rules in `town_thief.json` allow.

**When he appears:**

- In Ashford only, only when `time_of_day()` is `night` or `midnight`, and only after the prologue has ended. Use the flag the prologue sets when it ends; fill `afterFlag` in the JSON with it.
- Not while the flag `thief_gone_tonight` is set. Clear that flag when the time passes 06:00.
- He appears at most once per night, and not again that night after a fight with him has ended in any way.

**Patrol:**

- He walks the route `storeroom_door → cottage_door → library_door → storeroom_door` (spawn keys in the Ashford `scene.json`), using the scene's walk grid and pathfinding (the same AStarGrid2D setup the player uses).
- He waits 2–4 s at each point.
- His speed is `patrol × Aldric's walk speed`.
- He uses `npc_thief.png`. Bob 1 px every 0.25 s while moving, and flip horizontally when moving left. It's a single-frame sprite like the other townsfolk.
- He is a depth-tested actor exactly like the other NPCs.

**Vision:**

- A cone of `coneDeg` (100°) and `rangeUnits` (384 units = 12 m) in the direction he walks.
- It is blocked by walls: do a line check on the walk grid, and a blocked cell blocks sight.
- If Aldric is inside it, the Thief is **spotted**:
  - swap to `npc_thief_lantern.png`
  - show a 1-frame "!" above him
  - run to the nearest gate in `escapeGates` at `flee × Aldric's walk speed`

  Aldric's run (Shift) must be faster than this, so a chase can be won. Check the real speeds, and adjust `flee` if it isn't.
- **Reaching a gate:** he vanishes, and a short line appears: "He's gone into the dark." Set `thief_gone_tonight`.

**Catching him:**

- Aldric touches him: distance ≤ `catchRadiusUnits`, the same check other encounters use.
  - If the Thief hadn't spotted Aldric yet, it is an **ambush** (section 2).
  - If he was fleeing, it is a normal start.
- **The battle group:** the number of thieves comes from `groupByNight`, where the night index counts from the night after the prologue (1 = the first). Pick a random size in the [min, max] range.
- **After the battle,** whatever the result, set `thief_gone_tonight`.

**A visible tell:** while sneaking, his lantern shows only a thin warm slit; that pixel line is in the sprite. Players should learn to spot it.

- If the project has a way to add small light sprites to actors (the watchman's lantern), give the Thief a faint warm glow on the ground: radius about 10 px, alpha ≤ 0.35, Bayer-dithered.
- When spotted, make the glow a little bigger.

**Never** let him walk through closed doors, into interiors, or into the chapel square during the prologue.

---

## 4. The stolen candlestick — side quest "The Stolen Silver"

**The key item:**

- Add `chapel_silver_candlestick` ("Silver Candlestick", the desc in `town_thief.json`) to the key items, wherever the project keeps them. The handoff notes say `manor.json → keyItems`; if that's still the only place, add a general key-item list instead of putting a town item in the manor file.
- The **first** time a thief is defeated **or** spared, the party gets the candlestick. A battle message says "Found: Silver Candlestick". Only one exists; later thieves don't drop it.

**The quest:**

- Append `quest_stolen_silver.json` to `quests.json`. It starts when the candlestick is in the bag.
- **Returning it:** a new hotspot on the **chapel altar** in the chapel interior, using the existing hotspot system. With the candlestick:
  - remove the item
  - set `candlestick_returned`
  - show Father Malachai's line from the quest reward
  - give the reward: 2 Vials of Holy Water
  - complete the quest
- If Malachai isn't in the party, the line still plays, as a voice from the sacristy. Write it so it reads naturally.
- **If the thief was spared** and the candlestick came back that way, the same altar beat plays the first time the party enters the chapel. In it, the candlestick is already back on the altar, and Malachai says: "Someone returned it in the night. Mercy has strange ways of paying its debts."

---

## 5. Debug, save and tests

**Debug (F1 menu):**

- spawn the Thief at his first route point
- start a thief battle (1, 2 or 3 thieves)
- force mercy
- show his vision cone and route

**Save:**

- **Save these:** the flags and counters (`thief_gone_tonight`, `thief_spared`, `thief_killed`, `candlestick_returned`, `candlestick_returned_by_thief`), the night index, the quest state and the key item.
- **Don't save** the Thief's position mid-patrol. He restarts at the first route point on load.

**Tests** (the project's existing test setup):

- **Holy effects:** Holy Water, Wrath of Heaven and the Oath Strike undead bonus don't affect him, and the Exorcism refund works.
- **Pilfer:** it takes one consumable, falls back to a cut with an empty bag, and stops at 2 held items.
- **Defeat:** it returns the held items.
- **Escape:** it loses the items and gives no EXP.
- **Flee:** the wind-up starts with loot or at ≤35% HP, and Pinning Shot breaks it.
- **Mercy:** it fires once, at ≤20% HP, before fleeing. Spare returns the items and gives no EXP; Finish gives EXP.
- **Dazzled:** it delays by 20 ticks; Faith doesn't change that.
- **Appearance:** he appears only at night after the prologue, never twice in one night, and `thief_gone_tonight` clears after 06:00.
- **Vision:** it is blocked by a wall cell, and there is a clear line on open ground.
- **Ambush:** catching him unseen gives every hero the first turn.
- **The candlestick:** it drops once; returning it completes the quest and gives 2 Vials of Holy Water.
- **Balance:** the simulation report from section 1.

**Visual check** — screenshots, compared with `reference/thief/`:

- the Thief sneaking by the market at night
- the moment he is spotted
- a battle against three thieves with a stolen-item icon over one, and the "fleeing" tell
- the mercy choice box
- the altar beat

Finish with a short summary:

- what you added
- the numbers you changed
- how `unholy` was handled before and after
- anything you adapted because the real code differed from this prompt
- the TODOs (street arena, Aldric's arc hook)
