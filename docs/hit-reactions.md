# Receiving damage in The Ashen Vow

## Player controls

In the in-game sidebar, open Settings. Under Display, set Blood intensity to zero to replace blood particles with dust. Screen shake controls directional camera movement. Under Gameplay, Damage flashes and Impact pauses can each be disabled. These options persist in the existing settings file. Low graphics reduces debris and mist. Ambient motion reduces secondary effects while keeping the main pose readable.

Below one quarter of maximum HP, a living party member leans forward, breathes heavily and lowers their equipment. Aldric's condition also affects the screen edges. Healing to at least a quarter removes these cues. They have no effect on turn timing or combat statistics.

## Tuning in Godot

Open `godot/scenes/battle/strikes/feedback.tres` in the Inspector. Receiving damage contains the thresholds as fractions of maximum HP and the pose durations in milliseconds. Damage lighting contains flash durations in seconds, intensity, outline and the enable switch.

| HP lost in one hit | Pose length | Base impact pause |
|---|---:|---:|
| Under 5% | 105 ms | 6 ms |
| 5% to under 15% | 168 ms | 30 ms |
| 15% to under 25% | 265 ms | 44 ms |
| 25% to under 40% | 395 ms | 68 ms |
| 40% and above | 555 ms | 74 ms |

Critical hits emphasize the recoil and use an 85 ms pause. A killing blow uses a 110 ms pause and hands off to the existing fallen hero or creature death sequence. The action clock scales with battle speed. The stage takes the longest simultaneous pause and shares the sound and camera impulse.

## Implementation

- `BattleTimelines._receive` reads each resolved event at contact. HP loss is capped by the difference between the last displayed HP and the event HP, including Last Sacrament and overkill. The rules engine owns damage. Periodic burning, poison and bleeding use particles and text without recoil, camera movement or a pause.
- `reactions/receiver.gd` manages a separate visual layer per actor. It converts the source-to-impact vector into the painted figure's local axes, keeping the weapon in its original hand. An arrow or bolt uses its launch point. The pose has no writes to combatant state, feet, attack offsets or targeting. Attacks, casting, stun and death take priority.
- `reactions/hero.gd` and `reactions/monster.gd` reuse the attack rigs' cut lines and joints. Torso, neck, weapon, cloth and leg movement use different timing curves. New hits preserve residual momentum. Each receiver owns its damage shader material.
- `strikes/contact.gd` selects the weapon, material and element. It draws up to four live bursts per target with bounded lifetimes and no individual particle nodes. Each combatant reuses one emitter. Ghosts release spectral motes, skeletons shed bone, the Drowned splash and a holy strike on a vampire burns to ash. The palette includes ice and lightning for explicitly tagged events. No attack, damage type, parry or vulnerability has been added to the rules.
- Floating numbers use Cinzel with separate lanes for overlapping strikes. Critical, blocked, elemental, hero damage and healing colors are set in `BattleUI.DamageNumber`.

## Verification

Run `sh godot/run_tests.sh -gselect=test_reactions` after importing the project. Run `sh godot/run_tests.sh` for the campaign, battle rules, animation and settings regression suite.

For visual checks, compare a skeleton and zombie in Ashford, then a Drowned at the waterfront, a forest crossbow hit and holy damage at the mansion. Check the same strike at normal and half playback speed. A frame-by-frame preview rendered on a software GPU does not establish a hardware frame-rate benchmark.
