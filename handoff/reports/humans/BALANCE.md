# Bandits and hooligans — balance

Simulation: `godot/tests/tools/sim_humans.gd` (not part of the suite):

```
godot --headless --path . -s addons/gut/gut_cmdln.gd -gtest=res://tests/tools/sim_humans.gd -gexit
```

`SIM_N` sets the battles per row (default 400). `SIM_SCALE` scales numbers for a sweep, for example
`SIM_SCALE=bandit.hp=1.2,bandit_crossbow.aimed_shot.power=0.8`.

The setup:
- party levels 2, 3 and 4, at full HP, with no items used;
- bandit groups drawn from `world2.json` `encounters.bandits.pools[danger]`;
- gangs from `town_hooligans.json`;
- the player policy is sim_thief's plain one, with three additions:
  - Elira's Pinning Shot targets an enemy that is winding up (Sundering Chop, Aimed Shot);
  - Aldric gives Lord's Command once two townsmen are at or below half HP, or when the last one is;
  - Malachai uses Absolution on a bleeding hero.

**A win means the party is not defeated.** Townsmen can fall, run (Lose Heart) or be sent home.

## Targets (prompt §1)

| fight | target | result (N = 500) |
|---|---|---|
| L3, danger-2 bandit group | 85–95% | **90.6%** |
| L3, three hooligans | ~98% | **97.8%** |
| L4, danger-3 bandit group | 65–85% | **71.8%** |

## Numbers changed (`enemies.json`)

With the handoff's numbers every fight was won 100% of the time in 1–3 rounds; the humans died before a
wind-up could land. A sweep over HP and attack multipliers settled on HP ×4 and attack ×3.5 for all four,
which hits all three targets at once. No other number changed.

| enemy | field | handoff | now |
|---|---|---|---|
| `bandit` | hp | 72 | **288** |
| `bandit` | attack | 26 | **91** |
| `bandit_crossbow` | hp | 44 | **176** |
| `bandit_crossbow` | attack | 24 | **84** |
| `hooligan` | hp | 40 | **160** |
| `hooligan` | attack | 20 | **70** |
| `brawler` | hp | 64 | **256** |
| `brawler` | attack | 22 | **77** |

Unchanged: defense, speed, faith, xp, action powers and weights, cooldowns, Gang Up's +50%, Lose Heart's 30%,
Stagger's 15%, Broken Bottle's 30% bleed, Another Round's 20% heal and +30%, shaken (15% of a turn) and
bleeding (5% of max HP for 3 turns).

## Results (N = 500 each)

| party | fight | win | rounds | HP left | heroes down | wind-ups | pins | stumbles | Gang Ups | ran | sent home |
|---|---|---|---|---|---|---|---|---|---|---|---|
| L2 | bandits, danger 1 | 99.6% | 6.0 | 76% | 0.23 | 2.60 | 2.06 | – | – | – | – |
| L2 | bandits, danger 2 | 66.4% | 6.7 | 36% | 1.97 | 4.96 | 2.36 | – | – | – | – |
| L2 | bandits, danger 3 | 12.2% | 6.1 | 6% | 3.66 | 7.08 | 3.21 | – | – | – | – |
| L2 | hooligans ×2 (night 2) | 100.0% | 2.8 | 74% | 0.55 | – | – | – | 2.01 | 0.46 | 0.29 |
| L2 | hooligans ×3 | 71.8% | 4.2 | 24% | 2.44 | – | – | – | 7.75 | 0.48 | 0.08 |
| L2 | 2 hooligans + brawler | 99.8% | 5.5 | 64% | 0.64 | – | – | 0.57 | 1.74 | – | 0.73 |
| L3 | bandits, danger 1 | 100.0% | 5.4 | 82% | 0.05 | 2.31 | 2.10 | – | – | – | – |
| **L3** | **bandits, danger 2** | **90.6%** | 6.7 | 60% | 0.97 | 4.42 | 2.88 | – | – | – | – |
| L3 | bandits, danger 3 | 58.2% | 8.0 | 36% | 2.10 | 7.70 | 5.12 | – | – | – | – |
| L3 | hooligans ×2 (night 2) | 100.0% | 2.4 | 86% | 0.02 | – | – | – | 1.07 | 0.38 | 0.16 |
| **L3** | **hooligans ×3** | **97.8%** | 4.0 | 49% | 1.12 | – | – | – | 6.19 | 0.45 | 0.30 |
| L3 | 2 hooligans + brawler | 100.0% | 4.9 | 80% | 0.15 | – | – | 0.43 | 1.06 | – | 0.47 |
| L4 | bandits, danger 1 | 100.0% | 5.2 | 83% | 0.03 | 2.17 | 1.98 | – | – | – | – |
| L4 | bandits, danger 2 | 96.2% | 6.5 | 68% | 0.67 | 4.17 | 2.82 | – | – | – | – |
| **L4** | **bandits, danger 3** | **71.8%** | 8.2 | 48% | 1.55 | 7.22 | 4.92 | – | – | – | – |
| L4 | hooligans ×2 (night 2) | 100.0% | 2.3 | 87% | 0.00 | – | – | – | 1.00 | 0.32 | 0.30 |
| L4 | hooligans ×3 | 99.8% | 3.9 | 57% | 0.76 | – | – | – | 5.90 | 0.37 | 0.30 |
| L4 | 2 hooligans + brawler | 100.0% | 4.6 | 83% | 0.04 | – | – | 0.39 | 1.00 | – | 0.46 |

Per-fight averages. "Wind-ups" counts Sundering Chop and Aimed Shot wind-ups; "pins" the ones Elira broke.

Notes:
- A party at level 2 should avoid danger-3 roads (12%). That matches the world map's danger shading.
- Three hooligans are harder than two plus the brawler: the brawler is slow (speed 3), stumbles, and spends a
  turn on Another Round, while a third hooligan adds Gang Up hits.
