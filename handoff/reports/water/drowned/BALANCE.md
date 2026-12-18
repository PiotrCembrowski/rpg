# The Drowned: balance simulation

`godot/tests/tools/sim_drowned.gd` (not in the suite: no `test_` prefix). Run from `godot/`:

```
godot --headless --path . -s addons/gut/gut_cmdln.gd -gtest=res://tests/tools/sim_drowned.gd -gexit
```

- 500 battles per formation, seeds 1000–1499, real `BattleState` rules, level-4 party
  (Progression `add_xp` from level 1, milestones granted), full HP, no items.
- Player policy:
  - a free Cut Free first;
  - Malachai: Sanctuary when anyone is under 50% HP, Absolution on a Dirge victim, else Holy Water, else Prayer;
  - Aldric: Oath Strike; Elira: Volley with two or more foes; Garron: Reach Thrust;
  - otherwise Attack.
- Enemies use `EnemyAI`.
- `turns` counts every actor's turn, heroes and enemies.
- Environment knobs: `SIM_N`, `SIM_LEVEL`, `SIM_LAND=1` (the land pools), and
  `SIM_SCALE="drowned.hp=2,drowned_fisherman.attack=1.5"` to try numbers without editing JSON, `SIM_DANGERS=1,2,3`.

## Numbers adjusted (enemies.json)

| enemy | HP | Attack | Defense / speed / XP |
|---|---|---|---|
| Drowned | 64 → **282** (×4.4) | 20 → **88** (×4.4) | unchanged (14 / 4 / 14) |
| Drowned Fisherman | 92 → **230** (×2.5) | 26 → **65** (×2.5) | unchanged (18 / 5 / 24) |

The handoff numbers won every group 100% (below). The buff was chosen by a grid search over separate Drowned and
Fisherman scales (HP and Attack together; splitting them was no better). The Fisherman gets less, because
ensnare, the Gaff and the Dirge already make him the multiplier in mixed groups.

## Results with the new numbers (level 4, 500 battles each)

| danger | formation | win | turns | HP left | grasped | ensnared | Dirge lands |
|---|---|---|---|---|---|---|---|
| 2 | drowned, drowned, ghoul | 100% | 34.0 | 55% | 1729/2855 (61%) | – | – |
| 2 | fisherman, drowned | 100% | 29.8 | 65% | 907/1552 (58%) | 331/742 (45%) | 247/625 (40%) |
| 2 | drowned ×3 | 72.2% | 51.3 | 25% | 2986/5027 (59%) | – | – |
| **2** | **all** | **90.7%** | | | | | |
| 3 | fisherman, drowned, drowned | 52.6% | 44.3 | 33% | 2778/4665 (60%) | 354/734 (48%) | 251/627 (40%) |
| 3 | fisherman ×2 | 100% | 31.7 | 76% | – | 1213/2621 (46%) | 926/2321 (40%) |
| 3 | drowned, drowned, wraith | 99.8% | 35.1 | 52% | 1755/2959 (59%) | – | – |
| 3 | fisherman, drowned, ghoul, drowned | 26.6% | 44.2 | 30% | 2844/4724 (60%) | 500/1075 (47%) | 334/886 (38%) |
| **3** | **all** | **69.8%** | | | | | |

- Targets: danger 2 85–95% → **90.7%**; danger 3 65–85% → **69.8%**.
- HP left is the mean over won battles, as a share of the party's total. Turns count every actor.
- Cut Free was used 199–661 times per 500 battles in the Fisherman groups.

**Caveats:**

- The pool average is in the band, but single groups spread widely (26.6% to 100%).
- Damage variance is only ±8%, so results jump at stat thresholds: Drowned ×4.35 gives danger 2 95.8%, and
  ×4.5 gives 79.1%. Small later changes to hero stats can move these numbers a lot. Re-run the sim after any
  levelling or skill change.
- The Drowned are now far above the land enemies of the same danger (a ghoul has 80 HP and 26 Attack). XP is
  unchanged (14 / 24); raising it is a levelling-pace decision (`TODO(design)`).

**Other levels** (200 battles each; danger 1 is what a danger-0 shore becomes at night):

| level | danger 1 | danger 2 | danger 3 | note |
|---|---|---|---|---|
| 1 | 100% (48–84% HP left) | 59.8% | 38.4% | drowned ×3 0% |
| 2 | 100% | 65.7% | 45.2% | drowned ×3 0% |
| 3 | 100% | 72.2% | 60.8% | drowned ×3 16.5% |
| 4 | – | 90.7% | 69.8% | (500 battles) |
| 5 | 100% | 99.3% | 81.9% | |

## Before: the handoff numbers (level 4, 500 battles)

- Every group won 100% of the time, with 86–98% HP left.
- The land pools for comparison won 100% too, with 89–94% HP left.
