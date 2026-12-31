extends Node
## Autoload `GameState`: everything a save holds.

signal changed

## 2: party entries carry level, xp and milestones_granted (levelling). Version 1 saves
## are migrated on load (from_dict).
const VERSION: int = 2
const OLDEST_VERSION: int = 1

var wilderness: Dictionary = {}
var flags: Dictionary[String, Variant] = {}
var inventory: Dictionary[String, int] = {}
var visited: Dictionary[String, bool] = {}
var time_hours: float = 22.0
var play_seconds: float = 0.0
## {kind, scene_id, position (Vector2 flat / Vector3 baked), world_node, manor_node, road}
var location: Dictionary = {}
var party: Dictionary[String, Dictionary] = {}
## quest id -> {state: "inactive"|"active"|"done", steps: {step id: "todo"|"done"}}
var quests: Dictionary[String, Dictionary] = {}
var aldric_resolve: String = ""
## The sidebar's remembered state (saved; older saves get defaults on load):
## seen_levels {hero: level last shown on the Profile page}, notified_levels {hero: level last
## announced by a rail notice}, seen_quest_step ("quest:step" when Map was last opened),
## map_markers {map id: [x, y] map-image px}, sidebar_last_panel, map_tab.
var ui: Dictionary = {}
## Set while a cutscene or battle runs; it blocks manual saves.
var busy_reason: String = ""


func _ready() -> void:
	reset()


func _process(delta: float) -> void:
	play_seconds += delta
	if location.get("kind") == "battle" or Router.current_target.has("battle") or Router.busy:
		return
	for id: String in party:
		var hero := party[id]
		if not hero.has("dressing"):
			continue
		var d: Dictionary = hero.dressing
		var before := ceili(d.seconds)
		d.seconds = maxf(0.0,d.seconds-delta)
		var ticks := before-ceili(d.seconds)
		if ticks > 0:
			var dose := ceili(float(d.amount)*ticks/before)
			d.amount -= dose
			var h := BattleState.for_party(party).get_c(id)
			if h.alive():
				hero.hp = -1 if h.hp+dose >= h.max_hp else h.hp+dose
			if hero.hp == -1:
				hero.erase("walk_distance")
			if d.seconds <= 0 or hero.hp == -1:
				hero.erase("dressing")
			changed.emit()


func reset() -> void:
	wilderness = {}
	flags = {}
	inventory = {}
	visited = {}
	time_hours = 22.0
	play_seconds = 0.0
	location = {}
	quests = {}
	aldric_resolve = ""
	ui = {}
	party = {}
	var lv: Dictionary = Data.balance().get("leveling", {})
	for id: String in Data.hero_ids():
		party[id] = {
			"level": int(lv.get("startingLevel", 1)),
			"xp": int(lv.get("startingXp", 0)),  # EXP into the current level
			"milestones_granted": [],  # milestone levels whose rewards this hero has
			"hp": -1,  # -1 = full; the battle layer fills it from the HP formula
			"faith_base": int(Data.hero(id).get("stats", {}).get("faith", 0)),
			"kinship_cap": 1 if id == "elira" else 0,
			"corruption": 0,
			"unlocked": [],
			"equipment": [],
		}
	for c: Dictionary in Data.items().get("consumables", []):
		var n: int = int(c.get("start", 0))
		if n > 0:
			inventory[c["id"]] = n
	for q: Dictionary in Data.quests():
		var steps: Dictionary = {}
		for s: Dictionary in q.get("steps", []):
			steps[s["id"]] = "todo"
		quests[q["id"]] = {"state": "inactive", "steps": steps}
	ui = ui_defaults()
	changed.emit()


## The sidebar's state for the party and quests as they stand now: nothing unseen.
func ui_defaults() -> Dictionary:
	var levels: Dictionary = {}
	for id: String in party:
		levels[id] = int(party[id].get("level", 1))
	return {"seen_levels": levels, "notified_levels": levels.duplicate(), "seen_quest_step": QuestLogic.objective_key(self),
		"map_markers": {}, "sidebar_last_panel": "profile", "map_tab": "local"}


## Fills missing keys of the ui section (an older save, a new hero) without touching the rest.
func _normalise_ui(raw: Variant) -> void:
	var d: Dictionary = ui_defaults()
	if raw is Dictionary:
		for k: String in raw:
			d[k] = raw[k]
	for k: String in ["seen_levels", "notified_levels"]:
		var m: Dictionary = d[k] if d[k] is Dictionary else {}
		for id: String in party:
			m[id] = int(m.get(id, party[id].get("level", 1)))
		d[k] = m
	if not (d["map_markers"] is Dictionary):
		d["map_markers"] = {}
	ui = d


# --- flags, items, time ----------------------------------------------------

func flag(id: String) -> bool:
	var v: Variant = flags.get(id, false)
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_STRING:
			return not (v as String).is_empty()
		TYPE_NIL:
			return false
	return true


func set_flag(id: String, value: Variant = true) -> void:
	flags[id] = value
	QuestLogic.refresh(self)
	changed.emit()


## World-map locations found on foot (flags["discovered"]: a list of location ids).
func is_discovered(id: String) -> bool:
	var v: Variant = flags.get("discovered", [])
	return v is Array and (v as Array).has(id)


## True the first time.
func discover(id: String) -> bool:
	if is_discovered(id):
		return false
	var list: Array = (flags.get("discovered", []) as Array).duplicate() if flags.get("discovered") is Array else []
	list.append(id)
	flags["discovered"] = list
	changed.emit()
	return true


func clear_flag(id: String) -> void:
	flags.erase(id)
	changed.emit()


func has_item(id: String) -> bool:
	return inventory.get(id, 0) > 0


## Adds (or, with n < 0, removes) items. A consumable stack stops at its maxStack
## (balance.json consumables); an empty stack is removed. Returns how many were added.
func give_item(id: String, n: int = 1) -> int:
	var have: int = inventory.get(id, 0)
	var want: int = maxi(0, have + n)
	var cap: int = ItemBook.from_data().max_stack(id)
	if cap >= 0 and n > 0:
		want = mini(want, maxi(cap, have))
	if want <= 0:
		inventory.erase(id)
	else:
		inventory[id] = want
	QuestLogic.refresh(self)
	changed.emit()
	return want - have


## Uses a consumable outside battle on a party hero, with the battle rules' own effects
## (BattleState.use_outside). Returns {ok, reason, events}; nothing is used unless ok.
func use_item(id: String, hero_id: String) -> Dictionary:
	var s := BattleState.for_party(party, inventory)
	var r: Dictionary = s.use_outside(id, hero_id, party, inventory)
	if r["ok"]:
		changed.emit()
	return r


func mark_visited(id: String) -> void:
	if visited.get(id, false):
		return
	visited[id] = true
	QuestLogic.refresh(self)
	changed.emit()


func time_of_day() -> String:
	return TimeOfDay.phase(time_hours)


func advance_hours(h: float) -> void:
	# Past 06:00 the Thief's night is over (town_thief.json): he may walk again the next night.
	ThiefRules.on_time_passed(flags, time_hours, h)
	# …and the hooligans' (town_hooligans.json): the gang may stand outside the tavern again.
	HumanRules.on_time_passed(flags, time_hours, h)
	flags["trade_hours"] = float(flags.get("trade_hours",0))+maxf(0,h)
	time_hours = fposmod(time_hours + h, 24.0)
	changed.emit()


func clock_text() -> String:
	return TimeOfDay.clock_text(time_hours)


## Advance to the next 06:00, including a full day when already at dawn.
func advance_to_morning() -> void:
	var h: float = time_hours
	advance_hours(fposmod(6.0 - h, 24.0) if absf(h - 6.0) > 0.001 else 24.0)


func rest_until_morning() -> void:
	advance_to_morning()
	for id: String in party:
		party[id]["hp"] = -1
		party[id].erase("walk_distance")
		party[id].erase("dressing")
	changed.emit()


# --- serialisation -----------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"wilderness": wilderness.duplicate(true),
		"flags": flags.duplicate(true),
		"inventory": inventory.duplicate(),
		"visited": visited.duplicate(),
		"time_hours": time_hours,
		"play_seconds": play_seconds,
		"location": _location_to_json(location),
		"party": party.duplicate(true),
		"quests": quests.duplicate(true),
		"aldric_resolve": aldric_resolve,
		"ui": ui.duplicate(true),
	}


func from_dict(d: Dictionary) -> bool:
	# Nested flags and quest steps must remain independent of a reusable save snapshot.
	d = d.duplicate(true)
	var version: int = int(d.get("version", 0))
	if version < OLDEST_VERSION or version > VERSION:
		push_warning("save: unsupported version %s" % str(d.get("version")))
		return false
	reset()
	if d.get("wilderness") is Dictionary:
		wilderness = d.wilderness
	for k: String in d.get("flags", {}):
		flags[k] = d["flags"][k]
	if d.has("inventory"):
		# The save's pack replaces the starting one: a stack used up stays gone.
		inventory.clear()
		for k: String in d.get("inventory", {}):
			inventory[k] = int(d["inventory"][k])
		_normalise_inventory()
	for k: String in d.get("visited", {}):
		visited[k] = bool(d["visited"][k])
	time_hours = float(d.get("time_hours", 22.0))
	play_seconds = float(d.get("play_seconds", 0.0))
	location = _location_from_json(d.get("location", {}))
	var p: Dictionary = d.get("party", {})
	for id: String in p:
		if party.has(id):
			var merged: Dictionary = party[id]
			merged.merge(p[id], true)
			party[id] = merged
	_normalise_party(version)
	var q: Dictionary = d.get("quests", {})
	for id: String in q:
		if quests.has(id):
			quests[id] = q[id]
	# Saves from before the campaign had just the road, gate and house steps.
	var vow: Dictionary = quests.get("q_ashen_vow", {})
	if not vow.is_empty() and not vow.steps.has("lord"):
		if vow.state != "inactive":
			vow.state = "active"
			if location.get("scene_id", "") != "chapel_square":
				flags["won_chapel"] = true
			if location.get("kind") == "world" or location.has("manor_node"):
				# The old map had no story checkpoints. Return to Ashford to choose a route.
				location = {"kind":"campaign", "area":"town", "name":"Ashford"}
		vow.steps = {}
		for step: Dictionary in Data.quest("q_ashen_vow").steps:
			vow.steps[step.id] = "todo"
		QuestLogic.refresh(self)
	aldric_resolve = str(d.get("aldric_resolve", ""))
	_normalise_ui(d.get("ui"))
	changed.emit()
	return true


## After a load: retired item ids (items.json formerIds) become their replacements, stacks
## are clamped to maxStack and empty ones dropped. Key items are left as they are.
func _normalise_inventory() -> void:
	var book: ItemBook = ItemBook.from_data()
	var former: Dictionary = book.former_ids()
	for old: String in inventory.keys():
		if former.has(old) and not book.has(old):
			var n: int = inventory[old]
			inventory.erase(old)
			inventory[former[old]] = inventory.get(former[old], 0) + n
	for k: String in inventory.keys():
		var cap: int = book.max_stack(k)
		if cap >= 0:
			inventory[k] = mini(inventory[k], cap)
		if inventory[k] <= 0:
			inventory.erase(k)


## After a load: JSON numbers back to ints, and version 1 entries migrated. A v1 save kept
## the EXP of every won battle summed in "xp" and had no levels: that total is replayed
## through Progression.add_xp (the function battles use), so the levels and milestones it
## reaches are granted once and recorded. Current HP is clamped to the (new) max HP.
func _normalise_party(version: int) -> void:
	var prog: Progression = Progression.from_data()
	for id: String in party:
		var e: Dictionary = party[id]
		var hp: int = int(e.get("hp", -1))
		var granted: Array = []
		for m: Variant in e.get("milestones_granted", []):
			granted.append(int(m))
		e["milestones_granted"] = granted
		e["level"] = clampi(int(e.get("level", prog.start_level())), prog.start_level(), prog.max_level())
		e["xp"] = maxi(0, int(e.get("xp", 0)))
		if version < 2:
			var total: int = int(e["xp"])
			e["level"] = prog.start_level()
			e["xp"] = 0
			e["milestones_granted"] = []
			prog.add_xp(id, e, total)
		var mx: int = prog.max_hp(id, int(e["level"]))
		e["hp"] = -1 if hp < 0 or hp >= mx else hp


static func _location_to_json(loc: Dictionary) -> Dictionary:
	var out: Dictionary = loc.duplicate()
	var p: Variant = loc.get("position")
	if p is Vector3:
		out["position"] = [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
	elif p is Vector2:
		out["position"] = [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]
	return out


static func _location_from_json(loc: Variant) -> Dictionary:
	if not (loc is Dictionary):
		return {}
	var out: Dictionary = (loc as Dictionary).duplicate()
	var p: Variant = out.get("position")
	if p is Array and (p as Array).size() == 3:
		out["position"] = Vector3(float(p[0]), float(p[1]), float(p[2]))
	elif p is Array and (p as Array).size() == 2:
		out["position"] = Vector2(float(p[0]), float(p[1]))
	else:
		out.erase("position")
	return out
