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
  `SIM_SCALE="drowned.hp=2,drowned_fisherman.attack=1.5"` to try numbers without editing JSON.

## Results with the handoff numbers (unchanged)

Party at level 4: Aldric 216 HP, Elira 117, Malachai 137, Garron 182.

| danger | formation | win | turns | HP left | grasped | ensnared | Dirge lands |
|---|---|---|---|---|---|---|---|
| 2 | drowned, drowned, ghoul | 100% | 12.0 | 92% | 206/358 (58%) | – | – |
| 2 | fisherman, drowned | 100% | 9.6 | 96% | 33/56 (59%) | 273/570 (48%) | 218/560 (39%) |
| 2 | drowned ×3 | 100% | 10.0 | 98% | 460/760 (61%) | – | – |
| 3 | fisherman, drowned, drowned | 100% | 13.9 | 94% | 420/712 (59%) | 254/582 (44%) | 229/552 (41%) |
| 3 | fisherman ×2 | 100% | 13.5 | 94% | – | 469/1042 (45%) | 410/1032 (40%) |
| 3 | drowned, drowned, wraith | 100% | 12.6 | 94% | 218/358 (61%) | – | – |
| 3 | fisherman, drowned, ghoul, drowned | 100% | 19.6 | 86% | 406/713 (57%) | 248/558 (44%) | 198/512 (39%) |

- Grasped lands about 60% and ensnared about 45%, as in `balance.json`.
- The Dirge (potency 5, the Faith formula) lands on about 40% of hero rolls.
- Cut Free was used 154–289 times per 500 battles in the Fisherman groups.

**Land pools for comparison** (same party, same policy):

- danger 2: skeleton+ghoul 100% / 94% HP; ghoul×2 100% / 94%; skeleton×2+ghoul 100% / 89%;
- danger 3: ghoul+wraith 100% / 93%; skeleton+ghoul+wraith 100% / 89%; wraith×2 100% / 93%.

Even a level-1 party wins every land and water group (76–97% HP left).

## Why the numbers were not changed

The prompt's targets are 85–95% wins at danger 2 and 65–85% at danger 3. They cannot be reached by tuning the
two Drowned enemies without making them far stronger than everything else in the same pools. Scaling the
Drowned and the Fisherman's HP and Attack together:

| scale | danger 2 | danger 3 |
|---|---|---|
| ×2 | 100% | 100% |
| ×2.5 | 100% | 100% |
| ×3 | 100% | 97.1% (fisherman+drowned+ghoul+drowned 89%) |
| ×4 | 99.7% | 48.8% |
| ×5 | 48.7% | 23.6% |

- There is no single scale with danger 2 in 85–95% and danger 3 in 65–85%: the curve falls off a cliff
  between ×4 and ×5.
- Any scale near the bands makes a Drowned 4–5× a ghoul (about 300 HP next to 80).
- In this build a random fight costs HP that carries over (`write_back`); it is not a single-battle threat.
  The level-4 party's derived stats (`balance.json` levelling) outclass every current random encounter.
- Hitting single-battle win-rate targets is a game-wide pacing decision: enemy stats per danger, or levelling
  growth. It belongs to a design pass across every pool, not to two new enemies.

`# TODO(design)` in `sim_drowned.gd`: decide whether random encounters should threaten a full-HP party. Until
then the Drowned keep the handoff's numbers, which sit next to the ghoul and the skeleton.
