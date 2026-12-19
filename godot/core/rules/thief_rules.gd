class_name ThiefRules
extends RefCounted
## The Thief in Ashford at night (town_thief.json): when he walks, what he sees, how many come
## to the fight, and what a battle with him leaves behind (flags, counters, the candlestick).
## Pure rules over GameState-like values; the town actor and the battle call these.

const DEF_ID: String = "thief"
const FLAG_GONE: String = "thief_gone_tonight"
## Dawns (06:00) passed since the prologue: the night index is this + 1.
const FLAG_DAWNS: String = "thief_dawns"
## Set once the first thief has been dealt with: the candlestick exists only once.
const FLAG_CANDLESTICK: String = "candlestick_found"
const FLAG_RETURNED_BY_THIEF: String = "candlestick_returned_by_thief"
const FLAG_RETURNED: String = "candlestick_returned"
## Hooks for Aldric's arc: how often he chose mercy, how often the blade.
const COUNT_SPARED: String = "thief_spared"
const COUNT_KILLED: String = "thief_killed"


static func cfg() -> Dictionary:
	return Data.doc("town_thief")


static func key_item() -> String:
	return str(cfg().get("loot", {}).get("keyItem", {}).get("id", "chapel_silver_candlestick"))


## He walks this scene at this hour: Ashford, at night or midnight, after the prologue, and
## not again on a night that already ended with him.
static func can_appear(scene_id: String, hours: float, flags: Dictionary, c: Dictionary = {}) -> bool:
	if c.is_empty():
		c = cfg()
	if scene_id != str(c.get("scene", "ashford")):
		return false
	var ap: Dictionary = c.get("appears", {})
	if not (ap.get("timeOfDay", []) as Array).has(TimeOfDay.phase(hours)):
		return false
	if not _truthy(flags.get(str(ap.get("afterFlag", "prologue_done")), false)):
		return false
	return not _truthy(flags.get(str(ap.get("notWhileFlag", FLAG_GONE)), false))


static func _truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_NIL:
			return false
	return true


## 1 on the prologue night, then one more for every dawn since.
static func night_index(flags: Dictionary) -> int:
	return 1 + int(flags.get(FLAG_DAWNS, 0))


## How many thieves come to the fight on this night: groupByNight[min, max], the last row
## holding for every later night.
static func group_size(night: int, rng: RandomNumberGenerator, c: Dictionary = {}) -> int:
	if c.is_empty():
		c = cfg()
	var g: Dictionary = c.get("groupByNight", {})
	var best: int = 0
	var range_: Array = [1, 1]
	for k: String in g:
		var n: int = int(k)
		if n <= night and n >= best:
			best = n
			range_ = g[k]
	return rng.randi_range(int(range_[0]), int(range_[1]))


## Dawns (the clock passing 06:00) between `before` and `before + h` hours.
static func dawns_between(before: float, h: float) -> int:
	if h <= 0.0:
		return 0
	return int(floor((before + h - 6.0) / 24.0)) - int(floor((before - 6.0) / 24.0))


## GameState.advance_hours: at 06:00 the night is over: he may walk again the next night,
## and the night index moves on (only once the prologue has happened).
static func on_time_passed(flags: Dictionary, before: float, h: float) -> void:
	var n: int = dawns_between(before, h)
	if n <= 0:
		return
	flags.erase(FLAG_GONE)
	if _truthy(flags.get(str(cfg().get("appears", {}).get("afterFlag", "prologue_done")), false)):
		flags[FLAG_DAWNS] = int(flags.get(FLAG_DAWNS, 0)) + n


## He sees `to` from `from` looking along `facing`: within range, inside the cone, and no wall
## cell on the line between (a walk-grid line check).
static func sees(from: Vector2, facing: Vector2, to: Vector2, grid: BakedRules.WalkGrid, c: Dictionary = {}) -> bool:
	if c.is_empty():
		c = cfg()
	var v: Dictionary = c.get("vision", {})
	var d: Vector2 = to - from
	if d.length() > float(v.get("rangeUnits", 384)):
		return false
	if d.length() > 0.001 and facing.length() > 0.001:
		var half: float = deg_to_rad(float(v.get("coneDeg", 100)) / 2.0)
		if absf(facing.angle_to(d)) > half:
			return false
	if bool(v.get("blockedByWalls", true)) and grid != null:
		return line_clear(from, to, grid)
	return true


## No unwalkable (wall) cell on the segment, sampled at half a cell.
static func line_clear(a: Vector2, b: Vector2, grid: BakedRules.WalkGrid) -> bool:
	var n: int = maxi(1, ceili(a.distance_to(b) / (grid.cell / 2.0)))
	for k: int in n + 1:
		var p: Vector2 = a.lerp(b, float(k) / n)
		if not grid.walkable_at(p.x, p.y):
			return false
	return true


## After any battle with thieves: he is gone for the night, the mercy counters move, and the
## first thief dealt with yields the candlestick (killed: it is found on him; spared: he takes
## it back to the altar himself). Returns the lines to show ("Found: Silver Candlestick").
static func after_battle(state: BattleState, gs: Node) -> Array[String]:
	var lines: Array[String] = []
	var thieves: Array[Combatant] = []
	for e: Combatant in state.enemies():
		if e.def_id == DEF_ID:
			thieves.append(e)
	if thieves.is_empty():
		return lines
	var flags: Dictionary = gs.flags
	flags[FLAG_GONE] = true
	var killed: bool = false
	var spared: bool = false
	for t: Combatant in thieves:
		if t.left == "spared":
			spared = true
			flags[COUNT_SPARED] = int(flags.get(COUNT_SPARED, 0)) + 1
		elif t.left.is_empty() and t.hp <= 0:
			killed = true
			if t.begged:
				# "Finish it": counted for Aldric's arc. TODO(design): Aldric's arc reads these.
				flags[COUNT_KILLED] = int(flags.get(COUNT_KILLED, 0)) + 1
	if not _truthy(flags.get(FLAG_CANDLESTICK, false)) and (killed or spared):
		flags[FLAG_CANDLESTICK] = true
		if killed:
			gs.give_item(key_item(), 1)
			lines.append(str(cfg().get("loot", {}).get("keyItem", {}).get("foundLine", "Found: Silver Candlestick")))
		else:
			flags[FLAG_RETURNED_BY_THIEF] = true
	QuestLogic.refresh(gs)
	gs.changed.emit()
	return lines


## The altar in the chapel: the candlestick goes back. Returns the line to show, or "".
## `priest_here`: Father Malachai stands in the chapel (else a voice from the sacristy).
static func return_candlestick(gs: Node, priest_here: bool) -> String:
	var alt: Dictionary = cfg().get("altar", {})
	var line: String = ""
	if gs.has_item(key_item()):
		gs.give_item(key_item(), -1)
		line = str(alt.get("linePriest" if priest_here else "lineSacristy", ""))
	elif _truthy(gs.flags.get(FLAG_RETURNED_BY_THIEF, false)) and not _truthy(gs.flags.get(FLAG_RETURNED, false)):
		line = str(alt.get("lineReturnedByThief" if priest_here else "lineReturnedByThiefSacristy", ""))
		# The quest never started (no candlestick in the bag): start it so it can finish.
		var q: Dictionary = gs.quests.get("q_stolen_silver", {})
		if not q.is_empty() and str(q.get("state", "")) == "inactive":
			q["state"] = "active"
	else:
		return ""
	gs.set_flag(FLAG_RETURNED)
	return line
