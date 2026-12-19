class_name EnemyAI
extends RefCounted
## Enemy choices (section 12.1): a weighted random action from enemies.json; the target is
## the lowest-HP hero 30% of the time, otherwise any standing hero. Casters go for Marked
## heroes first (Corruption band "Marked" and worse: casterTargetPriority).
## Data hints: enemy "ai.focusLowestHpPct" (always the lowest current HP%: the Drowned swarm),
## action "prefersBackRow" (a back-row hero while one stands: Gaff Hook), action "noRepeat"
## (never twice in a row: Drowning Dirge), action "target" "row" (the fuller row).
## The Thief: begs once at or below mercy.belowHpPct (before anything else); otherwise runs
## (Smoke and Run) while holding loot or at or below flee.belowHpPct, and keeps running once
## the wind-up is on; "prefersFrontRow" (Quick Cut) like prefersBackRow; an action with
## cooldownTurns waits that many of his turns before it can be chosen again.

const LOWEST_HP_CHANCE: float = 0.3


static func choose(s: BattleState, a: Combatant) -> Dictionary:
	if wants_mercy(a):
		return {"skill": BattleState.BEG, "targets": []}
	if wants_to_flee(a):
		return {"skill": BattleState.SMOKE_AND_RUN, "targets": []}
	if a.has_status("winding"):
		var w: Dictionary = a.statuses["winding"]
		var wt: Combatant = s.get_c(str(w.get("target", "")))
		if wt == null or not wt.alive():
			wt = pick_target(s, {}, s.heroes(true))
		return {"skill": str(w.get("action", "")), "targets": [wt.id] if wt != null else []}
	var choices: Array = a.actions.filter(func(x: Dictionary) -> bool:
		return int(a.cooldowns.get(str(x.get("id", "")), 0)) <= 0)
	if not a.last_action.is_empty():
		choices = choices.filter(func(x: Dictionary) -> bool:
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
	for want_front: bool in [true, false]:
		if not bool(act.get("prefersFrontRow" if want_front else "prefersBackRow", false)):
			continue
		var row: Array[Combatant] = []
		for h: Combatant in heroes:
			if s.is_front(h) == want_front:
				row.append(h)
		if not row.is_empty():
			heroes = row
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


## Mercy: once, at the start of his turn, at or below mercy.belowHpPct.
static func wants_mercy(a: Combatant) -> bool:
	return not a.mercy.is_empty() and not a.begged and a.alive() \
		and a.hp_ratio() <= float(a.mercy.get("belowHpPct", 0.0)) + 1e-9


## Smoke and Run: the wind-up is on, or he holds loot, or he is at or below flee.belowHpPct.
static func wants_to_flee(a: Combatant) -> bool:
	if a.flee.is_empty() or not a.alive():
		return false
	if a.has_status("fleeing"):
		return true
	if bool(a.flee.get("whenHoldingLoot", false)) and not a.loot.is_empty():
		return true
	return a.hp_ratio() <= float(a.flee.get("belowHpPct", 0.0)) + 1e-9
