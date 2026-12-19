# Task: Bandits and Hooligans — four human enemies (Godot 4.8)

You are working in the existing **Godot 4.8 / GDScript** project of THE ASHEN VOW. Read the existing code first and extend it in the same style. Never hardcode numbers that belong in the JSON files.

**What already exists:**

- The CTB battle system, with enemy actions, statuses, the Faith rules and the battle presentation.
- The explorable world map: `world2.json`, with regions, danger, encounter rolls and the walk grid with terrain classes.
- The Ashford town scene, with NPCs and depth-tested actors.
- `GameState`, with time of day, flags, the party and the bag.
- Probably **the Thief** (`CLAUDE_CODE_PROMPT_thief.md`), if that prompt was done first. It introduced human enemies, the `unholy:false` handling, a moving town actor (`TownThief`) and the night index. **Reuse all of that.** If it wasn't done, build the pieces this prompt needs (sections 1 and 4), in a way the Thief can reuse later.

**The goal:** four new **human** enemies.

| Group | Enemies | Where |
|---|---|---|
| **Bandits** | Road Bandit (axe brute), Bandit Crossbowman | the world map's **roads** |
| **Hooligans** | Hooligan (club), Tavern Brawler (broken bottle) | gangs outside the tavern in **Ashford at night** |

The hooligans are Aldric's own townsfolk, so:

- they can be **talked down** before a fight
- Aldric gets a battle command, **Lord's Command**, to send the beaten ones home

The design is the sheet "Enemies · Bandits & hooligans" on the Characters page of the design canvas; a copy is in `reference/humans/enemy_sheet_bandits_hooligans.png`.

Implement it. Don't just describe it.

---

## 0. What is in this handoff

```
godot/assets/battle/sprites/bandit.png, bandit_crossbow.png, hooligan.png, brawler.png   128x128, anchor [64,124], face right
godot/assets/battle/portraits/  the same four, 24x24
godot/assets/sprites/npc/npc_hooligan.png, npc_brawler.png    town sprites, ~37x65, same style as the Ashford NPCs
godot/data/design/enemies_humans.json        the four enemies                              -> merge into enemies.json
godot/data/design/statuses_humans.json       shaken, bleeding                              -> merge into your status data
godot/data/design/battle_sprites_humans.json sprite metadata                               -> merge into data/battle/sprites.json
godot/data/design/skill_lords_command.json   Aldric's new command                          -> merge into skills.json -> aldric
godot/data/design/encounters_bandits.json    road encounters                               -> merge into world2.json -> encounters.bandits
godot/data/design/town_hooligans.json        gangs in Ashford
reference/humans/   enemy sheet, battle previews (road ambush, tavern brawl), town preview outside the Ashen Cup
tools/              sprites.py (bandit, bandit_crossbow, hooligan, brawler), engine.py (new materials), hooligans_town.py
```

Import all PNGs Lossless, no mipmaps, Nearest filter, like the other sprites.

---

## 1. Merge the data (adapt it to the real schema)

- **Merge** every `*_humans.json` file and the skill file into the real data. If a field name differs in the real schema, rename it to match the project; never add a second schema.
- **Holy-only effects** do nothing to humans (`unholy:false`).
  - If the Thief prompt already handled this, check that it covers these four as well.
  - If it didn't, make it work in one place: Holy Water, the Vial of Holy Water, Wrath of Heaven and Oath Strike's undead bonus don't affect them. Holy-only skills show as unavailable against them, with "No effect on the living". The Rite of Exorcism refunds its cost with "He is not possessed".
- **Tags.** Add the `tags` field to enemies if it doesn't exist. `townsfolk` is what Lord's Command and the hooligan rules look for; `bandit` is for later.
- **Balance.** The stats are starting points. Run a balance simulation (the existing one, or a simple one) and report the results:

  | Party level | Fight | Target win rate |
  |---|---|---|
  | 3 | danger-2 bandit group | 85–95% |
  | 3 | three hooligans | ~98% |
  | 4 | danger-3 bandit group | 65–85% |

  Adjust only the JSON, and report what you changed.

---

## 2. Battle behaviour

Implement through the existing enemy-action system. Add a new mechanic only where none exists.

### Road Bandit

- **Cleave** (weight 3): slash, 1.1×, at a front-row hero.
- **Sundering Chop** (weight 2): a **one-turn wind-up**, using the same wind-up mechanic as the Thief's Smoke and Run or Wrath-style channels.
  - The tell line and a "wind-up" icon show on him and in the turn order.
  - Next turn: a 1.6× slash that **breaks Guard**. The target's Guard ends and the damage isn't halved.
  - Anything with `interruptsChannel` (Pinning Shot), stun or domination breaks the wind-up.
- **Roar** (weight 1, cooldown 3): applies **shaken** to one hero. Shaken delays that hero's next turn by 15 ticks. It is physical, so Faith doesn't resist it.

### Bandit Crossbowman

- He **prefers the back row**: put him in an `E_back_*` slot when the encounter is built.
- **Bolt** (weight 3): pierce, 1.0×, at any hero, front or back row.
- **Aimed Shot** (weight 2): a one-turn wind-up that **locks a back-row target**.
  - The tell names the hero: "The crossbowman takes aim at Malachai...", with a red crosshair glyph over that hero.
  - Next turn: a 1.7× pierce at that target.
  - Garron's **Brace** intercepts it, like any attack.
  - Pinning Shot, stun or domination breaks the wind-up.
  - After the shot, his next turn is always **Reload**: he does nothing, with the line "…cranks his crossbow".

### Hooligan

- **Cudgel** (weight 3): blunt, 1.0×, at a front-row hero.
- **Gang Up** (passive): +50% damage if another hooligan already hit the same hero this round.
  - The enemy AI should also **prefer the hero another hooligan already hit this round**, so they swarm one target.
- **Lose Heart** (passive): once half or more of the `townsfolk` in the battle are down or gone, each one left has a 30% chance at the start of his turn to **run away**.
  - Use the escape presentation from the Thief if it exists; otherwise make a short exit to the left with a 1-px dust puff.
  - Runners give no EXP and count as sent home (section 3).

### Tavern Brawler

- **Broken Bottle** (weight 3): slash, 1.0×. 30% chance to apply **bleeding**.
  - Bleeding: lose 5% of max HP at the end of the hero's own turn, for 3 turns.
  - It is physical. Reapplying it refreshes the duration; it doesn't stack.
  - **Add `bleeding` to Holy Absolution's cleanse list**, and let a Healing Draught clear it.
- **Another Round** (weight 2): once per battle, only when below 70% HP. He drinks, heals 20% of max HP, and his next hit does +30%.
- **Stagger** (passive): each action has a 15% chance to fail, with the line "…stumbles and nearly falls over". The turn is spent.

### Status icons and presentation

- **Icons** for shaken (shout), bleeding (drop), wind-up, the aim crosshair and "+30% next hit", in the existing status-icon style.
- **Hit and death:**
  - `blood_small` is the generic hit spark; reuse the Thief's if it exists.
  - `glass_spark` is the same spark, but in `#4A8A5C` / `#9ACAA8`.
  - `collapse` is the human death: the sprite drops 6 px over 0.4 s, then a Bayer fade. No dissolving or ash; they are not undead.

---

## 3. Lord's Command (Aldric)

- Add the `lords_command` skill to Aldric's list. It is **visible only when at least one `townsfolk` enemy is in the battle**.
- **Cost and targets:** 1 Resolve, aimed at all enemies, but it only affects `townsfolk`.
- **What it does:**
  - Aldric's line in the battle message box.
  - A short gold banner effect (`command_banner`): a 2-frame gold flash on Aldric, and a pixel-text "!" over each affected enemy.
  - Every `townsfolk` enemy **at or below 50% HP drops his weapon and leaves**: no EXP, and counted as **sent home**.
  - Those above 50% are unaffected; it isn't a free win.
  - If no enemies are left, the battle ends with "The crowd scatters." and no victory fanfare. Drops and EXP come only from those defeated.
- **Counters in GameState:** `townsfolk_sent_home` and `townsfolk_killed`. Hooligans and brawlers killed in battle count as killed. Runners (Lose Heart) and Lord's Command count as sent home.
  - These counters, with the Thief's `thief_spared` and `thief_killed`, are the hook for Aldric's arc later.
  - Don't change Faith or Corruption now; note it in your summary.
- **Pauses after Lord's Command:** the presentation shouldn't leave long pauses: walk-offs play in parallel, no longer than 0.6 s in total.

---

## 4. Bandits on the world map roads

Extend the existing world-map encounter roll; don't build a second encounter system. Use `encounters.bandits` from `encounters_bandits.json`.

**When a roll fires:**

1. If Aldric stands on a **road or paved cell** (walk class 1 or 6), the region is not in `noRegions`, and the region's danger is at least 1:
   - with probability `share[time_of_day]` (45% by day, down to 20% at midnight: the dead rule the night), the encounter is a **bandit group** from `pools[danger]`
   - otherwise, the normal pool
2. Off the roads, bandits never appear.
3. If the drowned-encounter rules from the water prompt also apply (near water), choose in this order: first the near-water rule, then the bandit rule on whatever is left. Report which you implemented.

**The bandit encounter banner:** one random line from `intro`, in the existing banner style.

**Arena:** the graveyard arena for now. Set the encounter's arena id to `"road"`, falling back to the graveyard when it doesn't exist. Leave a TODO for a road arena.

---

## 5. Hooligan gangs in Ashford

A small group of NPC actors, placed by the Ashford scene when the rules in `town_hooligans.json` allow it.

**When they appear:**

- In Ashford, `night` or `midnight` only, from **night 2** after the prologue (use the night index the Thief introduced, or add one: night 1 is the night after the prologue).
- Once per night, and not while `hooligans_gone_tonight` is set. That flag clears after 06:00.
- Fill `afterFlag` in the JSON with the real flag the prologue sets when it ends.

**Who and where:**

- The gang comes from `gangByNight`. For night 4 and later, choose randomly from the listed options.
- They stand at `standOffsets` from the `tavern_door` spawn (outside the Ashen Cup).
- Each uses its town sprite, as a depth-tested actor like the other NPCs.
- Idle: each bobs 1 px on its own random 0.6–0.9 s cycle; hooligans also raise their club 1 px every few seconds.
- Flip the sprite so each faces Aldric when he is within `warnUnits`.

**Approach rules (distances in Ashford world units; 32 = 1 m):**

| Distance / action | What happens |
|---|---|
| within `warnUnits` (6 m) | One of them barks a random line from `barks`, as an overhead speech bubble in the existing style, once every 4 s at most. |
| within `chargeUnits` (3.5 m), **or** running (Shift) within `warnUnits` | They **charge**: walk to Aldric at `chargeSpeedMult` × his walk speed, using the walk grid. Contact starts a battle with the whole gang. The banner says "Brawl!". |
| Talk (the Talk button) within `talkUnits`, facing one of them, before they charge | Dialogue (below). |

**The talk dialogue:**

1. They recognise him: the `recognise` line.
2. Choice: **"Go home, all of you. That is an order."**
   - If the gang has **no brawler**, they leave. Show `sentHomeLine`, then they walk off toward the nearest gate and vanish; add the whole gang to `townsfolk_sent_home`.
   - If there **is a brawler**, he refuses with `refuseLine`, and the fight starts.
3. Choice: **"Have it your way."** The fight starts.

**After any outcome,** set `hooligans_gone_tonight`.

**Battle setup:** hooligans fill the front slots first. The brawler goes to a back slot if there is room, otherwise the front. The arena id is `"ashford_street"`, falling back to the graveyard.

**Never:**

- They don't block doors or the path into the tavern permanently: if they would, shift them along the street.
- They never appear during the prologue or any cutscene.
- They never enter interiors.

---

## 6. Debug, save and tests

**Debug (F1 menu):**

- start a battle with any group from the pools
- spawn the hooligan gang
- force the brawler's stumble
- show the road cells where bandits can appear

**Save:** `hooligans_gone_tonight`, `townsfolk_sent_home`, `townsfolk_killed`. Don't save the gang's positions.

**Tests (the project's existing test setup):**

- **Holy effects:** holy-only effects don't affect any of the four.
- **Sundering Chop:** it winds up, breaks Guard, and Pinning Shot cancels it.
- **Aimed Shot:** it locks its target, Brace intercepts it, and Reload follows.
- **Shaken and bleeding:**
  - Shaken delays by 15 ticks.
  - Bleeding ticks 3 times, refreshes when reapplied, and is cleansed by Absolution and the Healing Draught.
- **Gang Up:** the +50% applies only after another hooligan's hit that round.
- **Lose Heart:** it starts at half the townsfolk down; runners give no EXP.
- **Another Round:** it fires once, below 70% HP, and the +30% is consumed by the next hit.
- **Stagger:** a seeded test that about 15% of actions stumble.
- **Lord's Command:**
  - It is hidden without townsfolk.
  - It sends home only those at or below 50% HP, and updates the counters.
  - A battle won only by sending everyone home gives no EXP and doesn't crash the results screen.
- **Bandit rolls:** they happen only on road or paved cells, in allowed regions, at the right share for the time of day (10,000 seeded rolls, within ±2%).
- **Hooligans:**
  - They appear only at night from night 2, once per night, and the flag clears after 06:00.
  - Bark, charge and talk trigger at the right distances, and running triggers the charge.
  - Talking them down works without a brawler; with a brawler it leads to the fight.
- **Balance:** the simulation report from section 1.

**Visual check** — screenshots, compared with `reference/humans/`:

- a road ambush with the Sundering Chop tell and an Aimed Shot crosshair on Malachai
- a tavern brawl with bleeding on a hero
- Lord's Command sending two hooligans home
- the gang outside the Ashen Cup, with a bark bubble
- the talk choice

Finish with a short summary:

- what you added
- numbers you changed
- how you combined the bandit rule with any existing near-water rule
- anything you adapted because the real code differed from this prompt
- the TODOs: road and street arenas, Aldric's arc hook
