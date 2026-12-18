class_name Combatant
extends RefCounted
## One fighter in a BattleState: a hero or an enemy.

var id: String = ""          # hero id, or the enemy's slot ("E_front_1")
var side: String = "hero"    # "hero" | "enemy"
var def_id: String = ""      # hero id or enemies.json key
var name: String = ""
var slot: String = ""
var order: int = 0           # stable tie-break in the turn order
var max_hp: int = 1
var hp: int = 1
var attack: int = 0
var defense: int = 0
var speed: float = 1.0
var faith_base: int = 0
var unholy: bool = false
var tags: Array = []         # "demon", "possessed", "human" … (none in the current data)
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


func is_hero() -> bool:
	return side == "hero"


func alive() -> bool:
	return hp > 0


func has_status(s: String) -> bool:
	return statuses.has(s)


func hp_ratio() -> float:
	return float(hp) / float(maxi(1, max_hp))


func drained_total() -> int:
	var n: int = 0
	for k: String in drained_by:
		n += int(drained_by[k])
	return n
