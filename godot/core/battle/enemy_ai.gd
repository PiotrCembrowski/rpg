class_name EnemyAI
extends RefCounted
## Enemy choices (section 12.1): a weighted random action from enemies.json; the target is
## the lowest-HP hero 30% of the time, otherwise any standing hero. Casters go for Marked
## heroes first (Corruption band "Marked" and worse: casterTargetPriority).
## Data hints: enemy "ai.focusLowestHpPct" (always the lowest current HP%: the Drowned swarm),
## action "prefersBackRow" (a back-row hero while one stands: Gaff Hook), action "noRepeat"
## (never twice in a row: Drowning Dirge), action "target" "row" (the fuller row).

const LOWEST_HP_CHANCE: float = 0.3


static func choose(s: BattleState, a: Combatant) -> Dictionary:
	if a.has_status("winding"):
		var w: Dictionary = a.statuses["winding"]
		var wt: Combatant = s.get_c(str(w.get("target", "")))
		if wt == null or not wt.alive():
			wt = pick_target(s, {}, s.heroes(true))
		return {"skill": str(w.get("action", "")), "targets": [wt.id] if wt != null else []}
	var choices: Array = a.actions
	if not a.last_action.is_empty():
		choices = a.actions.filter(func(x: Dictionary) -> bool:
			return not (bool(x.get("noRepeat", false)) and str(x.get("id", "")) == a.last_action))
	var act: Dictionary = pick_action(choices, s.rng)
	var heroes: Array[Combatant] = s.heroes(true)
	match str(act.get("target", "")):
		"all_heroes", "front_row":
			return {"skill": str(act.get("id", "")), "targets": []}
		"row":
			var f: Array[Combatant] = s.row_of(true)
			var b: Array[Combatant] = s.row_of(false)
			heroes = f if f.size() >= b.size() else b
	if bool(act.get("prefersBackRow", false)):
		var back: Array[Combatant] = []
		for h: Combatant in heroes:
			if not s.is_front(h):
				back.append(h)
		if not back.is_empty():
			heroes = back
	var t: Combatant = pick_target(s, act, heroes, bool(a.ai.get("focusLowestHpPct", false)))
	return {"skill": str(act.get("id", "")), "targets": [t.id] if t != null else []}


static func pick_action(actions: Array, rng: RandomNumberGenerator) -> Dictionary:
	if actions.is_empty():
		return {}
	var total: float = 0.0
	for x: Dictionary in actions:
		total += float(x.get("weight", 1))
	var r: float = rng.randf() * total
	for x: Dictionary in actions:
		r -= float(x.get("weight", 1))
		if r < 0.0:
			return x
	return actions[actions.size() - 1]


static func pick_target(s: BattleState, act: Dictionary, heroes: Array[Combatant], focus_low_pct: bool = false) -> Combatant:
	if heroes.is_empty():
		return null
	if focus_low_pct:
		var lowest: Combatant = heroes[0]
		for h: Combatant in heroes:
			if h.hp_ratio() < lowest.hp_ratio() - 1e-9:
				lowest = h
		return lowest
	var pool: Array[Combatant] = heroes
	if bool(act.get("magic", false)):
		var marked: Array[Combatant] = []
		for h: Combatant in heroes:
			if bool(s.rules.corruption_band(h.corruption + h.battle_corruption).get("casterTargetPriority", false)):
				marked.append(h)
		if not marked.is_empty():
			pool = marked
	if s.rng.randf() < LOWEST_HP_CHANCE:
		var low: Combatant = pool[0]
		for h: Combatant in pool:
			if h.hp < low.hp:
				low = h
		return low
	return pool[s.rng.randi_range(0, pool.size() - 1)]
