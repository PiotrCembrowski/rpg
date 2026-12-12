# Faith instead of Magic (design pillar)

Source: the design canvas, sheets 01–08. All numbers are also in `godot/data/design/faith.json`. If this text and the JSON disagree, the JSON wins.

## 1. Faith vs Magic

- **Magic** is power taken, stolen or bargained for. Witches, sorcerers, occultists, demons and corrupted beings use it. For the heroes it exists only as **forbidden items** that add Corruption.
- **Faith** is what a character holds on to that Hell cannot take. It is a permanent attribute: never spent, never mana.
- The heroes fight with weapons, military technique, divine rites (Malachai only) and Faith.
- Father Malachai is an exorcist and healer, **not a wizard**.

## 2. Attributes

There are five attributes: HP, Strength, Defense, Speed and Faith. Ratings run 1–10:

| Hero | HP | Strength | Defense | Speed | Faith | Anchor |
|---|---|---|---|---|---|---|
| Aldric (Warrior, Lord of Ashford) | 10 | 9 | 10 | 3 | 7 | his oath |
| Elira (Archer) | 4 | 7 | 3 | 10 | 3 | her companions |
| Father Malachai (Priest) | 5 | 2 | 4 | 4 | 10 | God |
| Garron (Spearman) | 8 | 8 | 7 | 6 | 6 | duty |

- HP, Strength, Defense and Speed scale to internal values (`balance.json`).
- Faith is used **directly** in the formulas below.
- Faith never affects physical damage. Defense does that.

## 3. Personal Faith anchors

- **Aldric: OATHBOUND.** Below 30% HP he is immune to Domination and gains +3 Faith.
- **Elira: KINSHIP.** +1 Faith per ally still standing. The cap starts at +1 and rises to +3 through her story.
- **Elira: CLEAR EYES.** Immune to Nightmare.
- **Malachai: DOUBT.** Some boss attacks lower Faith instead of HP. Below 5 Faith he earns no Devotion.
- **Garron: UNWAVERING.** Enemy effects never lower his Faith.
- **Garron: REACH.** Breaks Blood Ritual circles from range.
- **Garron and Divine Protection.** It gives him only +2 Faith, not +4.

## 4. Resistance

- **Magic damage:**
  - `resist = min(0.80, faith / (faith + 12))`
  - `damage = max(1, floor(base × (1 − resist × (1 − pierce))))`
  - `pierce` is 0 for normal enemies and about 0.5 for bosses.
- **Status effects:** `chance = clamp(0.50 + 0.07 × (faith − potency), 0.05, 0.95)`.
- **Potency:** lesser cultist 4, witch 7, demon lord 12, bosses 10–14.
- **Tiers:**

  | Faith | Tier |
  |---|---|
  | 0–2 | extremely vulnerable |
  | 3–4 | weak |
  | 5–6 | moderate |
  | 7–8 | strong |
  | 9–10 | exceptional |
  | 11+ | sanctified (items and buffs only) |

- No Faith value gives total immunity. Only specific relics make a hero immune to specific effects.

## 5. Enemy magic

Every spell has a role for Faith **and** a tactical answer.

- **Shadow Bolt.** Single-target magic damage. Answer: kill the caster, or use Divine Protection.
- **Infernal Flame.** Magic fire on a row, with Burning for 2 turns. Answer: spread the heroes across rows, or use Holy Absolution.
- **Curse of Decay.** −30% Defense for 3 turns. Answer: Holy Absolution, or the Blessed Iron Medallion.
- **Domination.** Controls a hero for 2 turns, after a visible 1-turn wind-up. Answer: interrupt it with a faster hero. Oathbound Aldric and the Relic of Saint Michael are immune.
- **Soul Drain.** Steals HP and 1 Faith per hit. Answer: kill the drainer and all the stolen Faith returns. Garron loses no Faith.
- **Corruption.** Adds lasting Corruption. Answer: Holy Absolution clears it during this battle; Confession clears it afterwards.
- **Blood Ritual.** A visible 3-turn channel. When it completes, it summons a demon or fully heals the enemies. Faith has no effect on it. Answer: a hero ends a turn inside the circle, Garron strikes it from reach, or you kill the channeler.
- **Nightmare.** The hero attacks random targets for 2 turns. Answer: Elira is immune, and a hit from an ally wakes the victim.

Enemy casters have low HP and Defense, so they are clear priority targets.

## 6. Devotion and Father Malachai

**Devotion** runs 0–10 and starts each battle at 2. It never regenerates on its own; Malachai earns it:

| Deed | Devotion |
|---|---|
| Prayer | +2 |
| Healing an ally | +1 |
| Taking a hit for an ally | +1 |
| A warded ally resisting a curse | +1 |
| Completing an exorcism | +3 |

**His rites:**

| Rite | Cost | Effect |
|---|---|---|
| Prayer | gives +2 | Spends his turn. |
| Prayer of Sanctuary | 3 | The party heals 25% of max HP. |
| Rite of Exorcism | 2 per turn, 3-turn channel | Frees a possessed human alive, for a better reward than a kill. Heavy divine damage to pure demons. Broken if he is Dominated or stunned. |
| Holy Absolution | 2 | Removes curses, possession, poison, Burning and this battle's Corruption. |
| Divine Protection | 2 | One ally gets +4 Faith for 3 turns. |
| Last Sacrament | 4, once per battle | The ally's next lethal blow leaves them at 1 HP. Malachai takes 20% of that blow. |
| Wrath of Heaven | 8, unlocked by his arc | Hits every **unholy** enemy. Humans are never harmed. |

**Visuals:** pale gold, ivory, thin rays, restrained particles and stillness. Never fireballs or wizard effects.

## 7. Corruption

Each hero has Corruption from 0 to 100, and it lasts between battles.

| Band | Range | Effect |
|---|---|---|
| Clean | 0–24 | No effect. |
| Tainted | 25–49 | −1 Faith. |
| Marked | 50–74 | −2 Faith. Enemy casters target this hero first. Dark dialogue opens. |
| Hollowing | 75–99 | −3 Faith. Holy healing works at −50%. The hero rolls a Domination check against itself each battle. |
| Fallen | 100 | Turns on the party for one battle. Saved by the Rite of Exorcism, the hero returns at 50. If killed, the hero is lost. |

- **How it rises:** forbidden items, enemy Corruption, blood pacts and dark dialogue choices.
- **How it falls:**
  - Confession at a shrine: −25, once per rest
  - Penance quests: −50
  - Ashes of a Holy Martyr: −25

## 8. Equipment

**Holy relics:**

| Relic | Effect |
|---|---|
| Rosary of the Martyrs | +2 Faith |
| Relic of Saint Michael | +1 Faith; immune to Domination |
| Blessed Iron Medallion | +1 Defense; immune to Curse of Decay |
| Scripture of the Last Confessor | Malachai only; +1 starting Devotion |
| Ashes of a Holy Martyr | Consumable; −25 Corruption |
| Ring of Divine Providence | Automatically resists the first status effect each battle |

**Forbidden items:**

| Item | Gives | Cost |
|---|---|---|
| Witchbone Blade | +4 Strength | +5 Corruption per battle |
| Pact-Signed Gauntlet | Revives at full HP once per battle | +15 Corruption per use |
| Eye of the Drowned Seer | Shows enemy intents 2 turns ahead | −2 Faith while worn |
| Bloodglass Vial | Full heal | +20 Corruption |

## 9. Faith progression

- Faith never grows from XP. It changes only through relics, Corruption and story choices.
- Each hero has one crisis with two playable outcomes (`faith.json → arcs`).
- Story events can set base Faith, raise the Kinship cap and unlock passives.

## 10. Philosophy

Faith is humanity's ability to withstand Hell. The heroes are ordinary mortals who survive through steel, discipline, sacrifice, courage and faith. Keep divine power and demonic magic clearly distinct in mechanics, visuals and text.
