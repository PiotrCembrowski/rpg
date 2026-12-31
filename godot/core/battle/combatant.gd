class_name Combatant
extends RefCounted
## One fighter in a BattleState: a hero or an enemy.

var id: String = ""          # hero id, or the enemy's slot ("E_front_1")
var side: String = "hero"    # "hero" | "enemy"
var def_id: String = ""      # hero id or enemies.json key
var name: String = ""
var slot: String = ""
var order: int = 0           # stable tie-break in the turn order
var vital_bonus := 0
var bandage_left := 0
var max_hp: int = 1
var hp: int = 1
var attack: int = 0
var defense: int = 0
var woodland := false
var speed: float = 1.0
var faith_base: int = 0
var unholy: bool = false
var tags: Array = []         # "demon", "possessed", "human", "townsfolk", "bandit"
var weak: Array = []
var resist: Array = []
var xp: int = 0
var level: int = 1           # heroes: from GameState.party; stats already include its growth
var actions: Array = []      # enemy actions (enemies.json)
var skills: Array = []       # hero skills (skills.json)

## Resource (Resolve, Focus, Devotion, Guard) — heroes only.
var res_id: String = ""
var res: int = 0
var res_max: int = 0
var res_start_bonus: int = 0

## Status id -> data. Implemented: guard, braced, bracing, sacrament, burning,
## winding (Domination wind-up), dominated, divine_protection.
var statuses: Dictionary = {}
var timer: float = 0.0

## Faith stolen from this hero by Soul Drain, by drainer id.
var drained_by: Dictionary = {}
## On a drainer: Faith it holds, by hero id.
var stolen: Dictionary = {}

## Persistent hero values (GameState.party).
var corruption: int = 0
var battle_corruption: int = 0
var kinship_cap: int = 0
var relic_faith: int = 0
var immune: Array = []
var used_once: Dictionary = {}
## Enemies: AI hints from enemies.json ("ai"), and the last action used (noRepeat).
var ai: Dictionary = {}
var last_action: String = ""
## Enemies: turns left before an action with cooldownTurns may be chosen again (action id -> n).
var cooldowns: Dictionary = {}
## The Thief (enemies.json "flee" and "mercy" blocks; {} for every other enemy).
var flee: Dictionary = {}
var mercy: Dictionary = {}
## Consumables a Pilfer took from the bag, in order (returned on death or mercy, lost on escape).
var loot: Array[String] = []
## True once this enemy has begged for mercy (it does so once).
var begged: bool = false
## Out of the battle without dying: "" | "escaped" | "spared" | "ran" (Lose Heart) |
## "sent_home" (Lord's Command). Such a combatant is not alive() and gives no EXP.
var left: String = ""
## Enemies: passives by id (enemies.json "passives": gang_up, lose_heart, stagger).
var passives: Dictionary = {}
## Enemies: "back" when the enemy takes a back slot in a formation (enemies.json prefersRow).
var prefers_row: String = ""
## The battle turn number (BattleState.turn_count) of this combatant's current and previous
## turn; -1 before its first. Gang Up's "this round" is the time since its previous turn.
var last_turn: int = -1
var prev_turn: int = -1
## Enemies: an action its next turn must be (the crossbowman's Reload after an Aimed Shot).
var next_action: String = ""


func is_hero() -> bool:
	return side == "hero"


func alive() -> bool:
	return hp > 0 and left.is_empty()


func has_tag(t: String) -> bool:
	return tags.has(t)


func has_status(s: String) -> bool:
	return statuses.has(s)


func hp_ratio() -> float:
	return float(hp) / float(maxi(1, max_hp))


func drained_total() -> int:
	var n: int = 0
	for k: String in drained_by:
		n += int(drained_by[k])
	return n
