class_name BattleRules
extends RefCounted
## The battle formulas (section 12.1), read from balance.json and faith.json.
## Pure: no nodes, no randomness of its own (callers pass rolls in).

var balance: Dictionary
var faith: Dictionary


func _init(balance_doc: Dictionary = {}, faith_doc: Dictionary = {}) -> void:
	balance = balance_doc
	faith = faith_doc


static func from_data() -> BattleRules:
	return BattleRules.new(Data.balance(), Data.faith())


# --- heroes ------------------------------------------------------------------

## Internal values from 1–10 ratings: HP 40 + 14r, Attack 6 + 4·str, Defense 4 + 3·def.
func hero_stats(ratings: Dictionary) -> Dictionary:
	return {
		"hp": 40 + 14 * int(ratings.get("hp", 1)),
		"attack": 6 + 4 * int(ratings.get("strength", 1)),
		"defense": 4 + 3 * int(ratings.get("defense", 1)),
		"speed": float(ratings.get("speed", 1)),
		"faith": int(ratings.get("faith", 0)),
	}


# --- turn order ----------------------------------------------------------------

## CTB delay: 100 / (4 + speed × 1.2), scaled by the action's delayMult.
func delay(speed: float, mult: float = 1.0) -> float:
	return 100.0 / (4.0 + speed * 1.2) * mult


func guard_delay_mult() -> float:
	return float(balance.get("turnOrder", {}).get("guardDelayMult", 0.8))


# --- damage --------------------------------------------------------------------

func variance_range() -> Vector2:
	var v: Array = balance.get("variance", [0.92, 1.08])
	return Vector2(float(v[0]), float(v[1]))


func crit_chance() -> float:
	return float(balance.get("crit", {}).get("chance", 0.05))


func crit_mult() -> float:
	return float(balance.get("crit", {}).get("mult", 1.5))


## "weak", "resist" or "normal" for a damage type against a target's lists.
static func affinity(type: String, weak: Array, resist: Array) -> String:
	if type.is_empty():
		return "normal"
	if weak.has(type):
		return "weak"
	if resist.has(type):
		return "resist"
	return "normal"


func affinity_mult(kind: String) -> float:
	return float(balance.get("weakness", {}).get(kind, 1.0))


## max(1, floor(attack × power × 30 / (30 + defense) × variance × weaknessMult × critMult)).
func physical_damage(attack: float, power: float, defense: float, variance: float,
		weakness_mult: float = 1.0, crit: float = 1.0) -> int:
	var raw: float = attack * power * 30.0 / (30.0 + defense) * variance * weakness_mult * crit
	return maxi(1, int(floor(raw + 1e-9)))


## Resistance to magic: clamp(faith / (faith + FAITH_K) + bonus, 0, 1). The Faith term is the
## base; `bonus` is a temporary modifier added after it (Holy Water: 0.15 means +15 percentage
## points, not ×1.15). Faith alone never reaches 1; with a bonus the sum can be exactly 100%.
func magic_resist(f: float, bonus: float = 0.0) -> float:
	var k: float = float(faith.get("FAITH_K", 12))
	var base: float = 0.0 if f <= 0.0 else f / (f + k)
	return clampf(base + maxf(0.0, bonus), 0.0, 1.0)


## floor(base × (1 − resist × (1 − pierce))), at least 1, resist as in magic_resist. When
## resist × (1 − pierce) reaches 1 (100% resistance, no pierce) the hit does no damage at all.
## Only hits classed as magical use this; physical hits never do, whatever their effects look like.
func magic_damage(base: float, f: float, pierce: float = 0.0, bonus: float = 0.0) -> int:
	var cut: float = magic_resist(f, bonus) * (1.0 - clampf(pierce, 0.0, 1.0))
	if cut >= 1.0 - 1e-9:
		return 0
	return maxi(1, int(floor(base * (1.0 - cut) + 1e-9)))


## clamp(0.50 + 0.07 × (faith − potency), 0.05, 0.95): the chance a target RESISTS a status
## (faith.json status; faith_system.md: Elira, Faith 3, vs a witch resists 22% of the time).
func status_resist(f: float, potency: float) -> float:
	var s: Dictionary = faith.get("status", {})
	var c: float = float(s.get("base", 0.5)) + float(s.get("step", 0.07)) * (f - potency)
	return clampf(c, float(s.get("min", 0.05)), float(s.get("max", 0.95)))


## The chance a status lands on a target with Faith f: 1 − status_resist.
func status_land_chance(f: float, potency: float) -> float:
	return 1.0 - status_resist(f, potency)


# --- corruption, flee -------------------------------------------------------------

## The Corruption band a value falls in: {from, to, name, faith, ...}.
func corruption_band(c: int) -> Dictionary:
	var cc: int = clampi(c, 0, 100)
	for b: Dictionary in faith.get("corruption", {}).get("bands", []):
		if cc >= int(b.get("from", 0)) and cc <= int(b.get("to", 0)):
			return b
	return {}


## Faith lost to Corruption (0, 1, 2 or 3).
func corruption_faith_penalty(c: int) -> int:
	return -int(corruption_band(c).get("faith", 0))


func flee_chance(party_avg_speed: float, enemy_avg_speed: float) -> float:
	return clampf(0.4 + 0.05 * (party_avg_speed - enemy_avg_speed), 0.0, 1.0)


# --- resources ----------------------------------------------------------------------

func resource_def(hero_id: String) -> Dictionary:
	return balance.get("resources", {}).get(hero_id, {})


func devotion_earn(deed: String) -> int:
	return int(faith.get("devotion", {}).get("earn", {}).get(deed, 0))


func passive(hero_id: String, passive_id: String) -> Dictionary:
	for p: Dictionary in faith.get("anchors", {}).get(hero_id, {}).get("passives", []):
		if p.get("id", "") == passive_id:
			return p
	return {}
