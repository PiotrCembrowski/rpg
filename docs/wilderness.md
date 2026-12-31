# Wilderness encounters

Travel distance drives random encounters on the atlas. Both keyboard movement and automatic routes count actual ground distance. A step is the same 14 units used for recovery. The party gets 20 safe steps after combat, enough to regain up to 10 HP per living injured hero. Risk then rises to 75% for 40 steps and reaches the normal rate on step 61. After 150 and 200 steps it rises to 125% and 150%. At 250 steps the next eligible hostile check forces an encounter. Roads and bridge crossings are exempt from the guarantee. The bridge still has its own roll per crossing.

The map saves partial steps, accumulated probability, protection, the last formation and the random stream. The warning can be skipped with Confirm or Escape. Danger Warnings in Settings controls whether the warning appears.

## Tuning in Godot

Open `godot/wilderness/balance.tres` in the Inspector. The global multiplier of 4.4 acts on the chance of avoiding a fight over a given distance. The measured change in fight count is much smaller because of the mandatory safe period. Reducing the multiplier to 1.6 would miss the rate target. The one-step check interval supports longer intervals by combining each step's survival probability. The original terrain weights and water rules in `godot/data/world2.json` remain the baseline. Use the terrain, region and time dictionaries for additional adjustments. Danger-zero locations stay safe even by water.

Each forest group key is a space-separated list of enemy IDs. Its value is a relative weight. Ordinary wolves are absent from the roster, so the existing human and undead groups share their weight. The werewolf remains a boss. The five size bands start at levels 1, 3, 5, 8 and 11. The formation grid has four enemy slots. The early water and road pools limit reinforcements below level 5. The ordinary bandit overrides apply only to random encounters in woodland terrain and woodland regions, including roads there. No base enemy definition or reward changes.

## Reproducing the balance comparison

Run from the imported Godot 4.8 project directory.

```sh
godot --headless -- --drive=res://tests/tools/profile_wilderness.gd
sh run_tests.sh -gselect=test_wilderness
```

The seeded profile samples the shipped navigation grid every step on a 983-step circuit from Ashford through Splitwood, Stonebridge, Morlaine, Ironspine, Greenholt and the marsh. It repeats the route 100 times with the day clock running. The baseline uses the original 48-unit roll and estimates six seconds of cooldown at terrain walking speed. The new simulation uses the live journey rules. Both include bridge checks. The results describe this route and walking speed.

| 98,300 steps, level 3 formations | Original | Revised |
|---|---:|---:|
| Fights | 1,542 | 2,471 |
| Fights per 1,000 steps | 15.69 | 25.14 |
| Steps per fight | 63.75 | 39.78 |
| Immediate formation repeats | 9.73% | 5.67% |
| Third or later identical group in a row | 11 | 0 |
| XP available per 1,000 steps if every battle is won | 604 | 813 |

The first ten circuits were also replayed with the battle rules, carrying HP, potions, healing and level gains between fights. Each circuit starts with a fresh level 3 party and ends on defeat or arrival. Enemy groups are fixed from the level 3 sample for this comparison. The simulated party uses skills and does not stop at inns or shops. It completed 0 of 10 original circuits and 8 of 10 revised circuits. Across the steps actually survived, earned XP rose from 426 to 801 per 1,000 steps. The original party often died before reaching later regions, so that comparison includes different route coverage. Both earned zero silver because random fights do not pay a fixed currency reward.

The separate combat comparison starts each fight at full health with three health potions. Heroes use basic attacks and offer a potion at or below 35% HP. The same 300 seeds per level face two axe bandits with the existing enemy AI. Duration is measured in combatant turns. Net HP loss counts the whole party after in-fight healing.

| Metric | Level 1 original | Level 1 revised | Level 3 original | Level 3 revised |
|---|---:|---:|---:|---:|
| Party wins | 285 | 300 | 300 | 300 |
| Turns | 44.53 | 32.52 | 39.04 | 28.91 |
| Net HP lost | 263.16 | 135.13 | 219.42 | 131.13 |
| Potions used | 2.52 | 1.11 | 2.08 | 0.80 |
