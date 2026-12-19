# The Ashen Vow, Godot 4.8 build: final report

The game is in `godot/` (res://). Milestones M0–M8 are done, plus levelling, consumables and the walkable world map
(W1–W5, which replaced the node-and-road world map). `GODOT_PROGRESS.md` has the
notes for each milestone; this report sums them up under the five headings the prompt asks for.

- Tests: `cd godot && ./run_tests.sh` gives **254 / 254** passing (GUT, headless).
- Exports: Windows, Linux, macOS and Web all export. `-- --verify-export` passes in the Linux release build and in
  the Web build. The flow New Game → prologue → town → world → battle → Morlaine E1 plays in the exported Linux build.

---

## 1. What was built, and where

### Autoloads (`core/autoload/`, in this order)

| Autoload | What it does |
|---|---|
| `Data` | Loads and validates every JSON file at boot through `FileAccess`. Errors name the file and field; debug builds show them on screen. Typed accessors. |
| `Settings` | `user://settings.cfg`: volumes, fullscreen, pixel scale, text speed. |
| `GameState` | Flags, inventory, visited, time, location, party, quests and the prologue's resolve. `to_dict()` / `from_dict()` (version 1). `rest_until_morning()`. |
| `SaveService` | Autosave plus slots 1–3, written atomically (`.tmp`, then rename). Meta per save: place, time, play time. |
| `Audio` | Hooks only: the Master / Music / SFX buses, `sfx`, `music` with a crossfade. A missing id is logged once. |
| `Router` | Places and fades. Autosaves on arrival. Owns the pause menu and quest log, on layer 40. |
| `Fx` | Bayer matrix, glow stamps, screen flash, seeded RNG for capture mode. Installs the UI symbol font. |
| `Debug` | F1 menu (teleport, flags, items, time, demo battle, prologue, overlays, encounters off) and F12 capture. |

### Pure logic (`core/`, no nodes)

| Folder | Contents |
|---|---|
| `data/` | One validator per data family: flat, baked, cutscene, manor, world and encounters, battle, quests. |
| `explore/` | Walk mask → nav grid, A* plus smoothing, flat-scene rules, the placeholder room generator. |
| `baked/` | Projection, depth rule, light tint, walk grid, depth.bin reader. |
| `rules/` | Lock rules, quest logic, the Morlaine graph, place targets (world spawns, legacy world nodes). |
| `world2/` | `World2Rules` (projection, click to floor, regions, triggers, spawns, encounter chance and clock, formation slots) and `World2Data` (validation of `world2.json`). |
| `battle/` | `BattleRules` (every formula), `BattleState` (CTB, skills, items, statuses, outcomes, events), `Combatant`, `EnemyAI`, `Progression` (EXP, levels, class growth, milestones). |
| `items/` | `ItemBook` (consumables: `items.json` identity merged with `balance.json` numbers, validation, effect text, icons), `ItemsModel` (what the Items screen shows). |
| `util/`, `ui/`, `heroes/` | JSON I/O, time of day, pixel scale, `ExportCheck`, menu navigation, `SymbolFont`, hero definitions, animation sets, `PartyModel` (what the Party screen shows). |

### Places (`scenes/`)

Each place extends `scenes/place.gd`, which provides a stage layer, a UI layer (10) and the save/pause hooks.

| Place | Where it lives |
|---|---|
| Boot | `boot/` |
| Title | `title/` (320×180 stage) |
| Flat scenes | `explore_flat/` (640×360: Undercroft, chapel square, the six Morlaine rooms) |
| Baked scenes | `explore_baked/` (Ashford and its seven interiors) |
| World map | `world2/` (`WorldScene`, a `BakedScene` on a 960×540 stage; HUD, location panel, full map, ambient) |
| Battle and Game Over | `battle/` |
| Morlaine placeholder rooms and map screen | `manor/` |
| Cutscene player and its commands | `cutscene/` |

Shared UI is in `scenes/ui/`:
- `PixelStage`, `Panel9`, `Modal`, `ChoiceList`, `ConfirmDialog`;
- `ExamineBox`, `LocationCard`, `DialogueView`, `Toast`, `InteractPrompt`;
- `SlotPicker`, `OptionsMenu`, `PauseMenu`, `QuestLog`;
- `WorldUI` (the map board frame, banners, info box) and `MapIcons`;
- `Cursors` and the debug menu.

### Other folders

| Folder | Contents |
|---|---|
| `shaders/` | Actor tint, contact shadow, spotlight, water shimmer, dither glow, battle sprite, screen flash, holy column, … |
| `ui/theme/` | `ashen_theme.tres` and the Pixelify and Jacquard font resources. |
| `tests/` | One GUT file per milestone, plus `test_saves.gd`. |
| `tests/tools/` | The scripted driver (`drive.gd`, `drive_runner.gd`). It is left out of exports. |
| `export_presets.cfg` | Windows Desktop, Linux, macOS and Web, each with `include_filter="*.json, *.bin"`. |

---

## 2. How to add a scene of each kind

Every data file is validated at boot. A mistake stops a debug build with an error naming the file and the field, so
run the game (or `./run_tests.sh`) after each edit.

### A flat scene (640×360, like the Undercroft or a Morlaine room)

1. Make `assets/scenes/flat/<id>/` with the layer PNGs, `walkmask.png` and `lightmap.png`.
   - These two files are data: they are imported Lossless and read with `load().get_image()`.
2. Write `scene.json` in the same folder, copying `undercroft/scene.json`. It has:
   - `id`, `name`, `subtitle`, `logicalSize`;
   - `layers`, `props` (each with a `baseY` for depth), `player`;
   - `hotspots` (polygon, examine text);
   - `lights`;
   - `exits`: polygon, `to`, `spawnPoint`, `label`, `locked`, and an optional `onLeave`;
   - optional `fx`.
   File names inside `scene.json` are relative to its folder.
3. Register it in `data/scenes.json` as `"<id>": {"kind": "flat", "json": "res://assets/scenes/flat/<id>/scene.json"}`.
   For a Morlaine room, also add `"manorNode": "<node>"`; `manor.json` already names the node.
4. Set where its exits lead. An exit's `to` is one of:
   - a scene id;
   - `"world"` with a `worldNode`;
   - a Morlaine node id.
   An exit's locks are lock texts from `data/design/locks.json`.
5. Check it:
   - capture: `--capture=<name> '--place={"scene":"<id>"}'`;
   - F1 → teleport.
   `test_every_data_file_validates` (M0) covers every scene in `scenes.json`. For a Morlaine room, the M4 tests also
   check reachability from E1 and that every exit has a door back.

### A baked scene (a 3D-rendered town or interior, like Ashford)

1. Render it with `handoff/tools/voxel_generator`. It writes:
   - the background (`bg.png` or `bg_chunks/`);
   - `depth.bin`, `walk.png`, `floor.png`;
   - `scene.json`: projection, world, lights, ambient, moon, `npcs`, `spawn`, `exits`, `chunks`.
2. Put the output in `assets/scenes/baked/<id>/`.
   - The `.bin` is packed into exports by the include filter.
   - Register the scene in `data/scenes.json` with `"kind": "baked"`.
3. Exits are rectangles. Each one uses one of:
   - `to: <scene id>` with `spawn`;
   - `to: "world"` with `worldSpawn` (a spawn id in `world2.json`).
   NPCs need a preset that has a line in `data/npc_lines.json`.
4. If it is a town on the world map, add a location with `enter.scene` (and `spawnFromGate`) to `world2.json`, and give its gate exits a `worldSpawn`.
5. Check the scene against the Python oracle:
   - `handoff/tools/preview_baked_bin.py`, then `compare_capture.py`;
   - see M5 in `GODOT_PROGRESS.md`.

### A world-map location

The map art is fixed; a location is a trigger on it.
1. Add it to `data/world2.json → locations`:
   - `id`, `name`, `subtitle`, `kind`, `icon`;
   - `trigger: {center: [x,y,z], radius}` in world units;
   - `labelScreen`: the banner point in map pixels;
   - then either `enter: {scene}` (plus `spawnFromGate` for a town), `enter: {manorNode}`, or `panel` (examine
     text, `rest`, `shop`).
2. A scene that leads back to the map needs a `returnSpawn` in `spawns`, and the scene's world exit must carry
   that `worldSpawn`.
3. If a quest points at it, use `marker: {"world": "<id>"}` in `data/design/quests.json`; the full map draws the
   route to it.
4. `tests/test_world2.gd` checks that every trigger and spawn is walkable and reachable with the step rules.

### A cutscene

1. Write `data/cutscenes/<id>.json` with:
   - `scene` (a flat scene id);
   - `marks` (named feet points);
   - `cast`;
   - `script`;
   - `afterControl` (who can be talked to afterwards).
2. The commands are: `black`, `place`, `move`, `fade_in`, `fade_out`, `caption`, `say`, `choice` (with flags),
   `spotlight`, `sfx`, `music`, `title_card`, `set_flag`, `quest`, `control`.
   - `move` waits unless `"wait": false`.
   - `CutsceneData` checks each command's fields and that every mark exists.
3. Start it with the target `{"scene": "<scene id>", "cutscene": "<id>"}` (Router or Debug), as New Game does.
   - Esc asks "Skip scene?".
   - Skipping applies the remaining side effects, so the end state matches watching. A unit test checks this for the
     prologue.
4. To add a new command, add one class in `scenes/cutscene/cutscene_commands.gd` and its field list in
   `core/data/cutscene_data.gd`.

### An encounter

1. Enemies are in `data/design/enemies.json`: stats, tags, weak/resist, actions with weights.
   - Their battle sprites and metadata are in `data/battle/sprites.json` and `assets/battle/`. The anchor must be
     [64,124].
2. Add the encounter to `data/battle/encounters.json → encounters`:
   `"<id>": {"name", "arena": "graveyard", "slots": {"E_front_1": "skeleton", …}}`.
   - The slots come from `formation.json`.
   - Add the id to `pools` under its danger. Danger N draws from the pools 1..N.
3. A new arena needs `assets/battle/arena/<arena>_bg.png` and `<arena>_fog.png`, plus an entry in
   `BattleData.ARENAS`.
4. To play it straight away: `Router.go({"battle": "<id>", "return": {"world": "ashford"}})`, or the F1 demo battle.

---

## 3. Visual checks

Each check compares a game capture with the reference image using `handoff/tools/compare_capture.py`. The
percentage is the share of pixels that differ by more than the tolerance.

| System | Check | Result | What the difference is |
|---|---|---|---|
| Pixel stage | Test pattern at 1920×1080, 1366×768, 2560×1440, 1280×720, 640×360 | Whole-number scale; 0 non-uniform pixel blocks | – |
| Title | Stage vs `title_scene_1920x1080.png` | **0 px** outside the text | – |
| Undercroft | vs reference, tol 24 | **0.01%** | Candle glow flicker |
| Prologue cast | vs `prologue_cast_1920x1080.png`, tol 24 | **1.06%** | The spec tints characters with the light map; the reference does not |
| Morlaine rooms (6) | hero hidden, tol 24 | **0.00%** each | With the hero shown: 0.48–0.63% (the hero and the move marker) |
| Baked interiors (7) | vs the Python oracle, two camera corners each | **0.00–0.07%** | Contact shadows the game depth-tests behind furniture |
| Ashford views | square, tavern, chapel, park, cemetery | **0.00–0.06%** vs the oracle; **0.00–0.81%** vs the supplied views | The supplied views add a baked moon shadow that the rules don't specify |
| Walkable world map, art only | 4 camera corners vs crops of `world2_art_3840x2160.png` (×2 nearest), tol 24 | **0.00%** each | – |
| Walkable world map, ambient on | camera (1440, 780), hero and HUD hidden | **1.05%** | Lamp glow flicker only |
| World silhouette | Aldric behind Saint Jude's tower, in the Splitwood | Dithered `#0E0C10` silhouette where hidden | – |
| Battle, command view | debug battle, no UI, vs `battle_command_1920x1080.png`, tol 8 | **0.45%** | Shadows: the spec's two ellipses vs the reference's single ellipse |
| Oath Strike at 360 ms | vs `battle_strike_1920x1080.png`, tol 8 | **1.60%** | 1.22% is the back skeleton, which the reference moved from its slot; the rest is shadows, sparks and arc edges |
| Sidebar: Profile, Map Local, Settings | vs `reference/sidebar/*`, tol 24; nav column and content panel only | nav **10.7–10.9%**, panel **8.9–10.3%** | Layout, boxes and art line up. The differences are text: body text is Pixelify where the reference uses Inter; the party state differs (the reference shows Aldric at level 3, 164 HP); there is no "CHAPTER I" line; and the world shows through the 0.74 dim |
| Thief: town, battle, mercy, altar | vs `reference/thief/*` (art previews, not game captures); see `reports/thief/` | Composition checked by eye; no pixel compare | The references are the artist's previews. The battle preview has 4 thieves on the graveyard without UI, and the town preview has no player. In the game, the town sprite, its lantern glow, the "!" and the battle sprite match the previews' art |
| Bandits and hooligans: road, brawl, Lord's Command, the gang outside the tavern | vs `reference/humans/*` (art previews, not game captures); see `reports/humans/` | Composition checked by eye; no pixel compare | The battle previews are the graveyard without UI (as the game's fallback arena is); the bandit preview has six bandits, more than any pool. The town preview packs the gang right beside the tavern door; in the game they stand at `standOffsets` moved at least 40 units clear of every exit, so they spread a little further down the street. Sprites, portraits and colours match the previews |

---

## 4. Assumptions and `TODO(design)`

Every one of these is also a `TODO(design)` comment or a `note` in the data file where it applies.

### Data and story

- `data/text.json` (new) holds every UI string.
- Data edits, each explained by a `note` in its file:
  - **Undercroft:** the exit `stairs_up` gets `chevron`.
  - **Chapel square:**
    - `road_to_manor` gets an `onLeave`: the "First light" caption, 06:00, and the companions leave;
    - `road_to_manor` leads into Ashford town (spawn `chapel_door`), not to the world map, as you asked after M8.
      The spec's flow sends it to the world map. Both ways out of the square now enter the town, and the world
      map is reached through the town's three gates;
    - story actors hide the painted figure props under Garron's mark.
  - **`manor.json`:**
    - the estate map rect;
    - a new edge G18–G4;
    - one-sided `lockedFrom` locks;
    - `restPoints` as data.
  - **Morlaine room effects:** `fx` blocks for the ballroom, library and chapel.
  - **`world.json`:**
    - banner positions taken from the board;
    - `iconsAt`;
    - the Undercroft label;
    - then the whole expanded map.
  - **New files:** `npc_lines.json` and `data/battle/encounters.json`.
- **Story placement:**
  - the prologue is at Ashford's chapel square;
  - Saint Jude's is the old church on the hill, with the Undercroft under its graveyard;
  - the prologue is not re-staged at the baked chapel.
- **Expanded map:**
  - Ashford stands where the concept says "Elderwood Village";
  - Morlaine House is at the end of the Hollow Ridge Path;
  - the seven new places have no scenes, so they offer Rest, Trade or Leave;
  - travel time is 360 px per hour;
  - the dangers of the new roads, and the scale bar's "4 leagues", are mine.
- Side quests start together with the main quest.
- A save with no place starts at the chapel square.

### Exploration

- **Flat scenes:**
  - the ballroom's midnight bob is 2 frames;
  - Morlaine map link letters show once both ends have been visited;
  - key items are picked up but open nothing, because no edge has an item lock;
  - the hedge maze's midnight shift does nothing yet.
- **Baked scenes:**
  - NPC lines are placeholders, one per preset;
  - talking needs the player to face the NPC within ±69°;
  - the camera follows 28 px above the feet;
  - light flicker is ±4%;
  - a click on an NPC walks up to them and talks;
  - path-finding is conservative: a cell is open only if the body fits at its centre;
  - the player is the Knight (Aldric's title-screen sprite) with his walk frames, not `player_aldric_idle.png`.
- **The Knight's walk** (asked for after M8):
  - 4 frames a direction at 8 frames a second, front, back and side, the west frames mirrored;
  - the diagonals use the side view;
  - when he stops he keeps facing the way he walked, except on the world map, where he turns to face us;
  - the frames come from `handoff/tools/hero_walk/make_aldric_walk.py`.
- **World map:**
  - 10 bats (the data wins over the spec's 8), at 0.25–0.6 rad/s;
  - encounters are picked uniformly from the pool, rolled at each leg's midpoint;
  - the info panel sits 56 px right of the node;
  - Trade has no shop yet;
  - no saving while travelling;
  - the token is the Knight at 1× on a gold ground ring, not the battle portrait in a pin; his walk cycle runs 1.5×
    faster than in town.

### Battle

- **Turn order and skills:**
  - every combatant starts with one full delay;
  - Pinning Shot's `delayTarget` adds 30% of the target's delay.
- **Statuses:**
  - Burning deals 8% of max HP a turn;
  - not yet in the rules: Curse of Decay, Nightmare, Blood Ritual, possession, enemy Corruption.
- **Damage and targeting:**
  - melee reaches the back row only once the front row has fallen, unless the skill has `anyRow`;
  - holy damage uses the magic formula times the holy weakness.
- **Unfinished skills and arcs:**
  - Exorcism has no 3-turn channel and needs a demon or possessed target, and none exist;
  - Aldric's arc A (Oathbound below 40%) and Malachai's Humility are not wired.
- **Outcomes:**
  - Last Sacrament's 20% can kill Malachai;
  - a hero who falls in a won battle gets up with 1 HP, and gets no HP from a level-up in that battle.
- **Menu:** up to two skills inline; more go in a "Rites" submenu.

### Levelling and the Party screen (asked for after M8)

- **Levels:**
  - 1–15;
  - EXP to the next level is 45 + 15·(level − 1), 1,995 in all;
  - every hero gets the battle's full EXP after a victory, knocked-out heroes too;
  - overflow carries, and EXP stops at 15.
- **Growth:**
  - HP, Attack and Defense add N·growth (N = level − 1) on top of `heroScaling`;
  - Speed, Faith and the ratings never change;
  - stats are never stored.
- **Classes:** they come from `heroes.json` → `class`, lower-cased, not from a `heroClass` block.
- **Milestones (3, 6, 9, 12, 15):**
  - only level 3 has rewards: Oath Strike 1.8 power, Pinning Shot 1 Focus, Sanctuary 2 Devotion, Reach Thrust
    1.5 power;
  - 6, 9, 12 and 15 are `{"todo": "design"}`;
  - a granted milestone is recorded even while it is a TODO, so its reward applies as soon as it is designed;
  - a `passive_cap` reward cannot lift Kinship past its `capMax` of 3.
- **Faith fix:** the status roll used faith.json's resist value as the chance to land, so high Faith was cursed more
  often. It now lands with 1 − resist.
- **Party screen:**
  - one hero at a time;
  - outside a fight every ally counts as standing, so Elira shows her Kinship bonus;
  - opened during a battle, it shows the party as saved, not the fight's live HP.
- **Saves:** version 2. Version 1 saves migrate: their summed `xp` is replayed through `Progression.add_xp`.
- **Numbers to playtest:**
  - a 3-enemy fight gives 36–66 EXP, about a level a fight early on;
  - the climb to 15 takes about 40 fights;
  - growth is linear.

### Consumables (asked for after levelling)

- **One item system, extended.** The game already had consumables (`items.json`), a pack in `GameState.inventory`
  and an Items command in battle. Those were kept and extended; no second system was added.
  - `items.json` holds each item's identity and look: id, name, description, icon, category, rarity, target and
    starting count;
  - `balance.json` → `consumables` holds every number: healing, Faith and resistance bonuses, duration,
    `removesStatus`, `corruptionReduction`, `revivePct`, `maxStack`, `usableInCombat`, `usableOutsideCombat`;
  - `ItemBook` merges the two and validates both at boot. The data check fails loudly on a missing or extra
    entry, an unknown key, rarity or status, a missing icon, `magicResistanceBonus` written as 15 instead of 0.15,
    a Holy Water `duration` other than `"battle"`, or a battle-long item marked usable outside battle;
  - effect text ("Restores 50 HP.") is built from the numbers, so no number is written twice.
- **Items:**

  | Item | Effect | Battle / outside | Rarity | Start |
  |---|---|---|---|---|
  | Health Potion | +50 HP | ✓ / ✓ | Common | 3 |
  | Greater Health Potion | +100 HP | ✓ / ✓ | Uncommon | 0 |
  | Holy Water | +3 Faith, +15 points magic resistance, until the battle ends | ✓ / — | Uncommon | 2 |
  | Greater Holy Water | +5 Faith, +25 points magic resistance, until the battle ends | ✓ / — | Rare | 0 |
  | Antidote | removes Poison only | ✓ / ✓ | Common | 1 |
  | Purification Elixir | −15 Corruption, never below 0 | ✓ / ✓ | Rare | 0 |
  | Smelling Salts (kept) | revives a fallen hero at 25% HP | ✓ / — | Uncommon | 1 |
  | Ashes of a Holy Martyr (kept, faith_system.md) | −25 Corruption | ✓ / ✓ | Rare | 0 |
- **Retired items.** `healing_draught` (60 HP) duplicated the Health Potion. `holy_water_vial`, an attack on an
  unholy foe, clashed with the new protective Holy Water, and Malachai's Holy Water rite already does that job.
  Both are gone. `formerIds` in `items.json` turns their saved counts into Health Potions and Holy Water on load.
- **Holy Water, temporary Faith and resistance** (revised by the updated Holy Water design, which replaced the 80%
  cap and the turn counts):
  - a dose sets the battle status `holy_water` {battle: true, faith, magic_resist, item}. It has no turn counter.
    `faith_base` and the ratings are never touched;
  - effective Faith is base + relics + passives + buffs (Divine Protection, then Holy Water) − Corruption −
    drained, floored at 0. The Party screen's Faith breakdown has a `holy_water` term;
  - magic resistance is `clamp(f/(f+12) + bonus, 0, 1)`. `f` is the effective Faith, which already includes the
    +3, and the bonus (0.15 = +15 points) is added once, after the Faith formula. There is no cap below 100%:
    `RESIST_CAP` is gone from faith.json, and the data check rejects it if it comes back. Faith alone never
    reaches 100%; with Holy Water it can (75% + 25% = 100%, 90% + 25% = 100%);
  - magic damage is `floor(base × (1 − resist × (1 − pierce)))`, at least 1, except that a hit at
    `resist × (1 − pierce) = 1` does **0**. Guard never turns that 0 into 1, a tether heals nothing, and the hit
    earns no "hit taken" resource (`TODO(design)`). Boss pierce still gets through 100%;
  - the classification is the action's own: enemy actions with `"magic": true` (Shadow Bolt, Soul Drain's hit)
    use it, `power` actions are physical whatever their effects look like. Soul Drain's Faith theft is not damage
    and still happens at 100%;
  - curses still roll `1 − clamp(0.50 + 0.07·(Faith − potency), 0.05, 0.95)`, so Holy Water helps there through
    its Faith only (+3 Faith = 21 points less chance to land). 100% magic resistance is not curse or status
    immunity;
  - doses never stack. A stronger dose (Greater over Holy Water) replaces the weaker one: +5, not +8. An equal or
    weaker dose is refused with "Holy Water is already active." and is not used up: `can_use_item` gives reason
    `holy_active`, the hero is not offered as a target, and a Holy Water row with nobody left to help is greyed
    with that message. Strength compares the resistance bonus, then the Faith bonus.
- **Duration:** until the battle ends. `pass_turn` never ticks it. `BattleState.end_battle()` removes every dose
  and runs as the outcome is set (win, loss, flight). `BattlePlace._exit_tree` calls it too, so an interrupted
  battle (a load, quitting to the title, a debug teleport) also cleans up. Statuses are never written back to the
  party or a save, and the next battle starts without it. A knocked-out hero loses it, as every status ends on
  death.
- **Targets:** an item only targets a hero it would help:
  - a potion: a living hero below max HP (restored = min(healing, max HP − HP), never a revive);
  - the Antidote: a poisoned hero;
  - an elixir: a hero with Corruption;
  - Holy Water: a living hero without an equal or stronger dose;
  - Smelling Salts: a fallen hero.
- **In battle:**
  - Items lists each battle-usable item held, with its icon, count and effect. An item that would help no one
    is greyed out;
  - Battle Items now go through `BattleState.can_use_item`: the battle not over, the item held, exactly one valid
    target. A rejected command uses nothing and spends no turn, and the battle loop asks again. Cancelling never
    reaches the rules;
  - an accepted item spends the turn like any action;
  - timed effects show above each party card: the status name with the turns left, or the Holy Water vial alone
    (it has no count).
- **Poison** is now a working status (it was a stub). It does 6% of max HP at the start of the victim's turn,
  like Burning. `TODO(design)`: no enemy inflicts it yet and its numbers are ours.
- **Bug fixed along the way:** the battle menu treated any target starting with `all` as "everyone", and `ally`
  does. So single-ally skills (Divine Protection, Holy Absolution, Last Sacrament, Brace) and items were cast on
  the whole party. Only `all_…` targets hit everyone now.
- **Outside battle:** Pause → Items (after Party) shows the pack grouped into Healing, Protection and
  Purification, each item with its icon, name, count, rarity, description, effect and where it can be used.
  Confirm picks a hero (only those it helps) and uses the item through `BattleState.use_outside`, the battle's
  own effect code, then writes HP, Corruption and the pack back. Battle-only items say so instead.
- **The pack:**
  - stacks stop at `maxStack` (20) in `GameState.give_item`, which returns how many fit;
  - empty stacks are removed;
  - key items have no limit.
- **Saves** keep the pack as before. Loading now replaces the starting pack instead of adding to it, which fixes
  a used-up starting stack coming back on load. Stacks are clamped on load. The save version is unchanged.
- **Icons:** 16×16 pixel art made by `handoff/tools/item_icons/make_item_icons.py` into `godot/assets/items/`,
  drawn at 2×, 3× and 6× with nearest filtering:
  - Health Potion: red glass, glowing;
  - Greater Health Potion: a gilded flask;
  - Holy Water: a blue-white vial with a gold cross;
  - Greater Holy Water: an ornate gold vial with a golden-white glow;
  - Antidote: a green bottle;
  - Purification Elixir: a pale violet and silver bottle;
  - Smelling Salts: an amber jar;
  - Ashes of a Holy Martyr: a gold reliquary.
- **Acquisition:** the game has no shop, loot table or battle drop yet. The world map's Trade action still says
  "nothing to sell". `TODO(design)`: once a shop or loot table exists, it should read `rarity`:
  - common: Health Potion, Antidote;
  - uncommon: Holy Water, Greater Health Potion;
  - rare: Greater Holy Water, Purification Elixir.

  Until then the starting pack and the debug menu are the only sources.
- **Name clash kept:** Malachai's rite `smite` is also called "Holy Water" (skills.json). It sits under Rites,
  the item under Items. `TODO(design)`: rename one if it confuses.

### World exploration (W1–W5)

- **Body radius:** the collision radius is min(radius, half a cell) = 2 units.
  - With the data's 3, the marsh and the Undercroft stairs are cut off, because their passages are one cell wide.
  - `World2Rules.body_radius` has a `TODO(design)`.
- **Step rule and A\*:** `AStarGrid2D` cannot forbid single edges.
  - A path that breaks the step rule is retried with the breaking cell made solid, up to a limit.
  - About 600 cliff edges in the map break the rule.
- **The prologue's `road_to_manor`:** it still leads into Ashford town at the chapel door, with "First light" and
  06:00, because you asked for that after M8.
  - The world prompt sends it to `new_game_after_prologue` (`ashford_gate_south`) on the map.
  - Leaving town by the south gate lands there, so the map flow is the same one step later.
- **Light glows:** the sizes are radius × 0.5 (outer) and × 0.25 (inner), at strength 0.10 (`TODO(design)`). Red
  lights (r > 1.8 g) pulse; the others flicker.
- **Formation slots:** wraiths go in the back row and the others in front, filling `E_front_1..` then `E_back_1..`
  (`TODO(design)`).
- **Map screen:**
  - region-name banners are not drawn, only discovered locations;
  - the info panel sits beside the banner;
  - Q toggles the legend;
  - "Travel here" is offered only at rest locations, as the prompt says.
- **HUD:** the region panel fades out while the location card shows, so the two are not stacked.
- **Pause menu:** a "World map" row, shown only on the world map.
- **Grid-blocked spots:** none. Every walkable cell is reachable from the Ashford east gate under the step rule
  (291,207 cells).
- **Known limits, as the prompt says:**
  - the walker is the handoff's placeholder sheet;
  - the art is night only and is not tinted by time;
  - footsteps are audio hooks with no sounds.

### Pause, quests and fonts (M8)

- The pause menu adds Quests to the spec's five rows, and Rest only at rest points.
- **Tab:** in flat scenes that have hotspots, Tab cycles them. There the quest log is on gamepad Y and in the pause
  menu.
- In a battle, the pause menu shows the last place's name.
- **Symbol font:**
  - the UI symbols the two fonts lack come from a pixel symbol font built in code;
  - ligatures are off.

### The Drowned (water handoff)

- **Delays:** grasped and ensnared delay by `delayPct` of the hero's own turn delay, not in ticks. This is the
  `delayTarget` convention; the time comes back when the hold ends early.
- **Re-grasping** a held hero renews the hold with no more delay (`TODO(design)`).
- **Night:** it is `time.nightHours`; the handoff's own `nightHours` was dropped.
- **Status numbers** live in `balance.json statuses`, so the data check can test them.
- **Sprites:** `sprites.json` needed a `targetBox` for both enemies (the data check asks for one).
- **Water battles** reuse the graveyard arena with a fog tint (`riverbank_tint`).
- The lurk signs and the ambush beat show at every ambient motion setting: they are gameplay warnings.
- **Balance:**
  - the Drowned are ×4.4 and the Fisherman ×2.5 (HP and Attack) to meet the win-rate targets at level 4;
  - they are now far stronger than the land enemies of the same danger;
  - XP stays at 14 / 24 (decided: the buff does not change levelling pace);
  - see `handoff/reports/water/drowned/BALANCE.md`.

### The in-game sidebar (sidebar handoff)

- **Input conflicts:**
  - X was free, so it joined `cancel` / `ui_cancel` and `menu_toggle`. Z joined `confirm`.
  - In exploration Esc now opens the sidebar. The pause menu (save, load, quests, old map) moved to
    `pause_menu`: P, or joy Back (button 4, removed from `map`).
  - M opens the Map on its World tab. The full world-map board is still in the pause menu.
- **Settings store:**
  - `Settings` is the single store (`user://settings.cfg`, version 2), with defaults from `sidebar.json`.
  - A version-1 file (0–10 volumes, a fullscreen flag) is converted.
  - An explicit `--resolution` on the command line (dev runs, captures) wins over the stored window mode.
- **Stats:** the Profile reads `BattleState.for_party`, the derivation a battle uses. There are no separate stat
  functions.
  - Faith is `current_faith`.
  - Corruption pips are corruption × 10 / `faith.json corruption.max`, rounded.
  - Speed's "Slowest / Fastest hero" is a comparison within the party.
- **Scales:** only whole-number scales are used.
  - Emblems and portraits are 2× (48 px), not 40, 44 or 56.
  - Frames are 1× nine-patches.
  - The chevron sits at 2× in a 26 px badge.
  - The World tab overview keeps the linear filter of the old overview screen.
- **Fonts:** Inter is not in the project, so body text is Pixelify at the prompt's sizes.
- **Brightness:** `self_modulate` on the pixel stage's display (the game view only), not a shader.
- **Battle animations Fast:** speeds the whole battle timeline ×1.6. There are no camera push-ins to skip.
- **Danger warnings Off:** skips the lurk signs and the ambush beat; the fight still happens
  (`TODO(design)`).
- **Chapter:** the game has no chapters; a `chapter` flag shows "CHAPTER N · NIGHT", otherwise only the time of
  day shows (`TODO(design)`).
- **World tab title:** "World Map · Discovered lands" (`TODO(design)`).
- **Language:** English only (`TODO(design)`).
- **Parts:** the parts are scripts with `class_name`, not `.tscn` files; the four top-level scenes are `.tscn`.
- **Morlaine House** has no local map. Its Map opens on World with Local greyed, and a House plan button opens
  the old manor map.

### The Thief (thief handoff)

- **Schema:**
  - `human: true` became `tags: ["human"]`.
  - The action targets `front_row_hero` and `back_row_hero` became `prefersFrontRow` and `prefersBackRow`. The
    target `hero` became the default, a single hero.
  - The handoff's "20 ticks" for `dazzled` became `delayPct: 20`, as with the Drowned's holds.
- **`unholy`:**
  - *Before:* it was already per enemy. Holy Water (`smite`, `onlyUnholy`) and Wrath of Heaven (`all_unholy`)
    only ever targeted unholy foes, and Oath Strike's `vsUndead` only applied to `unholy` targets. The game's
    Holy Water *items* are hero buffs and are not affected.
  - *After:* the same rules, plus three additions:
    - the menu says why ("No effect on the living.");
    - a `human` tag lets the Rite of Exorcism be tried on a living man. It finds nothing ("He is not
      possessed."), and the Devotion comes back but the turn is spent;
    - the undead are still never Exorcism targets.
- **Pilfer** never takes key items. The stolen-item icon is the item's own 16 px icon; no sack was needed.
- **Mercy:**
  - The choice is a two-row command menu, plus a dialogue box with his line.
  - Aldric's text is generic ("%s decides.").
  - Spared, he takes the candlestick back to the altar himself; the party never holds it.
- **Escape:** when the last thief escapes, the outcome is `escaped`. There is no victory panel and no fanfare.
  Heroes still level up from EXP for any thieves killed before he went.
- **Win rate in the simulation:** a win means the party is not defeated (see BALANCE.md).
- **Night index:**
  - It is 1 + the dawns passed since `prologue_done`. Time only passes on the world map and when resting, so
    `GameState.advance_hours` is where the 06:00 hook lives.
  - `groupByNight`'s last row holds for every later night.
- **Starting point:** he starts at the route point farthest from the player, so he is never on top of a door
  the party leaves by.
- **Altar:** the altar is a radius around a point in `town_thief.json`, because baked scenes have no hotspots.
  Its prompt takes priority over talking to the priest.
- **Quest rewards** (`reward.items`) now pay out when a quest completes, for every quest.
- **Key items:** they are not shown in the Items screen, as the manor's are not.
- `TODO(design)`:
  - the `ashford_street` arena (the graveyard stands in);
  - Aldric's arc reading `thief_spared` / `thief_killed`.

### Bandits and hooligans (humans handoff)

- **Schema:**
  - `human: true` became `tags: ["human", "bandit"]` or `["human", "townsfolk"]`.
  - The action targets `front_row_hero` and `back_row_hero` became `prefersFrontRow` and `prefersBackRow`;
    `hero` became the default. `windupTurns` became `windup` (the game's existing wind-up field); `anyRow`
    was dropped because enemies already reach any row.
  - The handoff's "15 ticks" for shaken became `delayPct: 15`, as with dazzled and the Drowned's holds.
  - Bleeding lives in `balance.json` `statuses`, with `dotPctMaxHp`, `turns` and `refreshOnReapply`.
- **Healing Draught:** the game has none, so the Health Potion and the Greater Health Potion remove bleeding.
- **Gang Up's "this round":** the hits since that hooligan's own previous turn.
  `TODO(design)`: a fixed round length if CTB rounds are ever defined.
- **Outcome `scattered`:** when the last townsman runs or is sent home: "The crowd scatters.", no victory panel,
  no fanfare, EXP only for those who fell.
- **Bandit intro line:** shown as a toast during the world-map ambush flash and as a gold log line when the
  battle opens; the battle banner is too narrow for a sentence.
- **Bandits and water:** the near-water drowned rule chooses first; the bandit rule applies to the rest.
- **Gang members** are not movement blockers (like the Thief); their stand points are shifted at least
  40 units from every exit so they never block a door.
- **Club raise:** the town sprite has one frame, so the raise moves the club's pixels up one row.
- **Hit sparks** follow the existing convention: on the enemy when he is hit.
- **Counters** (`townsfolk_sent_home`, `townsfolk_killed`) are flags, so saves keep them. There is no Faith or
  Corruption change.
- **Win rate in the simulation:** a win means the party is not defeated (see BALANCE.md).
- `TODO(design)`:
  - the `road` and `ashford_street` arenas (the graveyard stands in);
  - Aldric's arc reading `townsfolk_sent_home` / `townsfolk_killed` (and the Thief's `thief_spared` /
    `thief_killed`).

---

## 5. Legacy assets and rules not used

### Assets in the handoff that the game does not reference

- `assets/scenes/flat/chapel_square/stage_marks.json`: the prologue script carries the same marks in its own `marks`
  block.
- `assets/sprites/npc/npc_aldric.png` and `player_aldric_idle.png`: in Ashford, Aldric is drawn with his hero
  sprite and its walk frames.
- The first world map: its art and references moved to `reference/world/` when the expanded map replaced it.
- The node-and-road world map (`data/world.json`, `assets/world/`): kept on disk, but no scene, test or flow uses it
  since the walkable map (W1–W5). `world.json`'s data check is gone; `encounters.json` is still validated.

### Legacy rules or reference details not followed

- **Battle shadows:** the reference generator painted a single 0.24 ellipse, where the spec asks for two. The game
  follows the spec.
- **Oath Strike picture:** the reference moved the back skeleton out of its slot for that picture. The game keeps
  it in its slot.
- **Ashford views:** the supplied views have a baked moon cast-shadow behind each character. The runtime rules
  don't specify one, so it is not drawn.
- **Prologue cast:** the reference shows the characters untinted. The spec tints them with the light map, like the
  playable hero.
- **World map objective:** the reference board shows an outdated quest step. The data wins.
- **Legacy 2 (Undercroft):** "self-hosted @fontsource fonts or bitmap fonts". The project uses the TTFs as Godot
  font resources, with a code-built pixel fallback for symbols.
- **Legacy 5 §7 (audio):** only the hooks exist, because there are no assets: `dash`, `hit` and `hit_heavy`,
  `arrow_release`, `holy_chime`, `bone_shatter`, `wraith_hiss`, `menu_move`, `menu_confirm`, and the cutscene
  `sfx` and `music` ids.
- **Legacy 6 §8:** "replace the old Ashford, migrate old saves". It does not apply: the Godot build never had the
  old town.
- **Known gaps, left as hooks** (prompt §16):
  - walk cycles for the other heroes (Aldric has his), and attack cycles;
  - audio;
  - day and dusk art;
  - other arenas, bosses and the §5 casters;
  - milestone rewards past level 3, the shop (and any loot table for consumables), enemies that poison, and the
    Confession shrine;
  - side-quest content;
  - re-staging the prologue;
  - real art for the 53 placeholder Morlaine rooms.

---

## 6. Exported builds

- **Templates:** 4.8.stable (`~/.local/share/godot/export_templates/4.8.stable/`).
- **Outputs:** in `godot/export/`, which git ignores.

| Preset | Output | Checked |
|---|---|---|
| Linux | `TheAshenVow.x86_64` + `.pck` | `--verify-export` OK (35 JSON, 9 .bin, 36 data images, after W5). The full flow plays in the debug export via `--drive` (checked before W5). |
| Windows Desktop | `TheAshenVow.exe` + `.pck` (x86_64) | Exports without errors. Not run: there is no Windows machine here. |
| macOS | `TheAshenVow.zip` (universal, unsigned) | Exports without errors. Not run. It needs signing or notarising before distribution. |
| Web | `index.html` + `.wasm` + `.pck` (no threads, so no special headers are needed) | In headless Chromium: `--verify-export` OK, and the title screen renders. |
