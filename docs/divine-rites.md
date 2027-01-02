# Divine rites in Godot 4.8

Malachai's Holy Water costs 1 Devotion and strikes one undead enemy. The inventory items Holy Water and Greater Holy Water bless one ally for the battle. Only the item action spends a flask. To see the offensive splash, choose Malachai's skill in a battle against the dead.

| Action | Visual cue |
| --- | --- |
| Holy Water skill | A glass flask arcs from the hand, breaks into luminous droplets and reveals a cross and flames. |
| Holy Water items | Water and light spiral around the ally. The greater blessing leaves more gold sparks. |
| Wrath of Heaven | Wings open behind Malachai. Feather trails converge on the victims as shafts of light descend. |
| Rite of Exorcism | Illuminated lettering and a cross frame a shadow drawn out of the victim. A surviving victim regains its shadow. |
| Prayer | A narrow shaft of light gathers around Malachai. |
| Prayer of Sanctuary | Rose windows unfold beneath the party as gold threads and feathers rise and fall. |
| Holy Absolution | A blue and gold wave carries away dark wisps. |
| Divine Protection | Folded wings reveal stained glass. A strike lights the glass while the Faith bonus lasts. |
| Last Sacrament | Three strands join caster and recipient. A cross marks the blessing. |

## Timing and ownership

BattleState resolves gameplay once. BattleTimelines reads the resulting events. The flask leaves the hand at 240 ms and lands at 400 ms. Healing numbers follow at 420 ms. The actor returns to idle after 950–1000 ms, while sparks and ash can continue into the next action. Fast mode scales both clocks.

A positive holy hit must lower displayed HP on an unholy enemy to start fire. The fire follows the eyes, chest and hands through the idle, reaction and attack poses. Each enemy owns a separate shader material. Repeated hits restart one emitter. A lethal holy event followed by death enables the directional ash dissolve. A later mundane killing blow uses the ordinary death sequence. The effects never award loot, advance a turn or deal damage.

The arena uses painted backgrounds. Two additive light pools per cast brighten the scenery, with moving highlights on water and temporary shading on nearby figures. Lights use stage coordinates and cannot cast shadows behind individual painted objects.

## Tuning

Open `godot/effects/divine/sacred.tres` in the Inspector. Durations use seconds and illumination radius uses stage pixels. Defaults give a 0.3-second ignition, 3.5-second surviving burn and 1.8-second fatal dissolve. Adjust flame height, intensity, core, gold and ember colors, bloom, smoke and lighting here.

Graphics controls flame detail, feathers, smoke and particle counts. Large groups share a reduced brightness budget. Damage flashes and Ambient motion reduce brightness and movement independently. Setting bloom to zero removes the soft light pools.

## Verification

Run `sh run_tests.sh -gselect=test_divine` from the Godot directory. The fixtures cover a lethal impact, ward lifetime, flask consumption, a human Exorcism refund and groups of 3, 5, 10 and 15 undead. Extra actors are confined to tests. The campaign has no demon or possessed target for successful Exorcism yet. The preview gives a vampire a demon tag for that one shot.
