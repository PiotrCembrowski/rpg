# Enemy animation inventory

The battle stage uses a side view. Each pose faces the victim and adjusts the weapon angle for formation depth. The overworld keeps its existing directional movement. The campaign has one hostile animal form, the werewolf.

| Enemy | Actions | What to watch for |
|---|---|---|
| Skeleton | Rusted Cut | Jaw rattle, pale sockets, shield counterweight, sweeping, raised, rising and thrusting sword paths |
| Revenant | Rusted Cut | Armoured lean and a longer blade with an overhead opener |
| Zombie | Rend, Frenzy | Drooping jaw and shoulders, sudden green claw stroke, second rake on a second damage event |
| Ghoul | Rend, Frenzy | Forward hunch and extended claws with a low follow-through |
| Drowned | Clutching Grasp, River Retch | Sinking stance, anchor swing, dripping hand, expanding ripples and turquoise cast |
| Drowned Fisherman | Gaff Hook, Haul the Net, Drowning Dirge | Cord and hook, spreading net and a water spell. The existing swap event drives the pull |
| Bandit | Cleave, Sundering Chop, Roar | Steel arcs, raised heavy windup and planted shout |
| Crossbow bandit | Bolt, Aimed Shot, Reload | Nocking hand, tensioned limbs, vibrating string, shot, kick and reload |
| Hooligan | Cudgel | Human swing cycle using the existing bandit painting and its painted blade |
| Brawler | Broken Bottle, Another Round | High swing, drinking gesture and a stagger when the rules roll one |
| Thief | Quick Cut, Pilfer, Lantern Flash, Hidden Blade | Close cuts, reaching thrust and lantern gesture. Mercy and escape retain their existing staging |
| Werewolf | Rake, Moon Frenzy | Opening howl, deep crouch, leap and double claw impact |
| Marine ghost | Undertow, Tidal Wave | Floating arm sweeps, sea-green spirals and rippling water |
| Wraith | Shadow Bolt, Soul Drain | Raised casting arm, violet filaments and gathering motes |
| Vampire | Blood Feast, Night Claws | Crimson afterimage, rapid crescent and returning droplets |
| Necromancer | Soul Drain, Death Knell | Staff and hand move independently. Opening seal, skull projectiles and a sigil under each area target |

## How a turn plays

The existing automatic turn pause supplies preparation and anticipation. The pose accelerates into contact, holds, follows through and returns to idle. Heavy attacks have a double chevron. Attack variation is local to each battle slot and consumes no combat random numbers. Special moves can lock a particular swing.

BattleState resolves the command once. BattleTimelines reads the resulting events to display HP, flashes, sound, recoil and particles. Melee contact is 170 ms after preparation. Crossbows release at 80 ms and land at 230 ms. Wraith and marine ghost spells arrive at 320 ms. A second hit against the same target lands 140 ms later. Area hits share a beat. Battle speed scales the action clock.

A guard rebounds the weapon. A redirected hit uses the defender's position and shield effect. Evasion sends the attack short or high. Interruptions replace the pose with a flinch and death releases it. These offsets never move combat slots or change range.

## Art and verification

- `godot/scenes/battle/enemies/anatomy.gd` registers cut lines and joints in painted atlas pixels. The two drowned share one painting, as do the bandit and hooligan. Cuts reuse nearby paint behind the original blades. Check seams when changing the atlas.
- `assault.gd` samples the pose and weapon edge on the same clock. It shares cached meshes, hero ribbon geometry code and halo textures. Water, seals and debris are drawn directly without persistent particle nodes. Low graphics reduces samples and removes afterimages. Motion off keeps the essential projectile.
- Arena surfaces include stone, wood, soil, grass and water. Existing contact effects handle armour, flesh, shields and wards.
- Run `sh godot/run_tests.sh -gselect=test_enemy_art` after import for the Ashford residents, catalog, simultaneous preparation, cut geometry, impact frames, redirection, death, evasion and interruption checks. Run `sh godot/run_tests.sh` for the whole suite.
