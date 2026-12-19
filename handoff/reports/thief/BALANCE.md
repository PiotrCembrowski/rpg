# The Thief — balance

Simulation: `godot/tests/tools/sim_thief.gd` (not part of the suite):

```
godot --headless --path . -s addons/gut/gut_cmdln.gd -gtest=res://tests/tools/sim_thief.gd -gexit
```

The setup:
- party levels 2, 3 and 4, at full HP, with the new-game bag (so Pilfer has something to take);
- the heroes use no items;
- 500 battles for each pairing of level and group size (1, 2 or 3 thieves);
- the player policy is sim_drowned's, with two changes: Elira's Pinning Shot targets a thief winding up Smoke and Run, and Malachai prays instead of throwing Holy Water, which has no target among the living;
- when a thief begs, the answer is a coin flip between Spare and Finish.

**A win means the party is not defeated.** The thieves can fall, be spared or run. "Ended escaped" counts battles where the last thief got away: no victory screen, and his items are lost.

## Numbers changed (enemies.json, `thief`)

| field | handoff | now | why |
|---|---|---|---|
| hp | 48 | **384** | At 48 HP a single thief died in half a round at every level. Now a fight takes about 3 rounds. The flee threshold (35%) and mercy threshold (20%) end fights early, so HP lengthens them only so far. |
| attack | 18 | **120** | The thieves spend many turns stealing, winding up and begging, so their attacks need weight. At attack 18 even three thieves never brought the party below 85% HP. |
| actions.pilfer.weight | 2 | **1** | With weight 2, Pilfer happened in about 68% of one-thief fights. Weight 1 brings that to about 44%. |

Unchanged: defense 10, speed 8, faith 2, xp 12, and every other action number.

## Results (N = 500 each)

| party | thieves | win | rounds | HP left | fights with a Pilfer | steals per fight | ended escaped |
|---|---|---|---|---|---|---|---|
| L2 | 1 | 100.0% | 3.5 | 87% | 44.4% | 0.44 | 4.0% |
| L2 | 2 | 97.2% | 4.8 | 65% | 91.8% | 1.27 | 37.0% |
| L2 | 3 | 73.0% | 4.3 | 37% | 93.0% | 2.05 | 40.4% |
| L3 | 1 | 100.0% | 3.0 | 88% | 43.8% | 0.44 | 1.6% |
| L3 | 2 | 99.8% | 5.2 | 74% | 87.0% | 1.24 | 18.8% |
| **L3** | **3** | **86.4%** | 5.4 | 51% | 97.0% | 2.14 | 30.0% |
| L4 | 1 | 100.0% | 2.9 | 88% | 43.6% | 0.44 | 0.6% |
| L4 | 2 | 99.8% | 5.2 | 76% | 85.6% | 1.21 | 16.0% |
| L4 | 3 | 92.0% | 5.6 | 57% | 98.2% | 2.15 | 29.8% |

A round is one turn for every hero (hero turns ÷ party size).

## Against the targets

- **One thief: about 98% wins in 3–5 rounds.** Met: 100% at every level, in 3.5, 3.0 and 2.9 rounds. Level 4 lands at the bottom edge because a stronger party reaches the flee and mercy thresholds sooner.
- **Three thieves at level 3: 85–95% wins.** Met: 86.4%. Level 4 gives 92.0%. Level 2 gives 73%, but three thieves only come from night 3 onward (groupByNight `"3": [2, 3]`).
- **Pilfer in about half the fights.** Met for a single thief: 44%. Night 1 always brings one thief. Larger groups pilfer in nearly every fight, since there are more thief turns.
