extends Node
## Autoload `GameState`: everything a save holds.

signal changed

## 2: party entries carry level, xp and milestones_granted (levelling). Version 1 saves
## are migrated on load (from_dict).
const VERSION: int = 2
const OLDEST_VERSION: int = 1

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
## Set while a cutscene or battle runs; it blocks manual saves.
var busy_reason: String = ""


func _ready() -> void:
	reset()


func _process(delta: float) -> void:
	play_seconds += delta


func reset() -> void:
	flags = {}
	inventory = {}
	visited = {}
	time_hours = 22.0
	play_seconds = 0.0
	location = {}
	quests = {}
	aldric_resolve = ""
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
	changed.emit()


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


func clear_flag(id: String) -> void:
	flags.erase(id)
	changed.emit()


func has_item(id: String) -> bool:
	return inventory.get(id, 0) > 0


func give_item(id: String, n: int = 1) -> void:
	inventory[id] = inventory.get(id, 0) + n
	if inventory[id] <= 0:
		inventory.erase(id)
	QuestLogic.refresh(self)
	changed.emit()


func mark_visited(id: String) -> void:
	if visited.get(id, false):
		return
	visited[id] = true
	QuestLogic.refresh(self)
	changed.emit()


func time_of_day() -> String:
	return TimeOfDay.phase(time_hours)


func advance_hours(h: float) -> void:
	time_hours = fposmod(time_hours + h, 24.0)
	changed.emit()


func clock_text() -> String:
	return TimeOfDay.clock_text(time_hours)


## Rest: wait until the next 06:00 (a full day if it is 06:00 now) and restore every hero's HP.
func rest_until_morning() -> void:
	var h: float = time_hours
	advance_hours(fposmod(6.0 - h, 24.0) if absf(h - 6.0) > 0.001 else 24.0)
	for id: String in party:
		party[id]["hp"] = -1


# --- serialisation -----------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"flags": flags.duplicate(true),
		"inventory": inventory.duplicate(),
		"visited": visited.duplicate(),
		"time_hours": time_hours,
		"play_seconds": play_seconds,
		"location": _location_to_json(location),
		"party": party.duplicate(true),
		"quests": quests.duplicate(true),
		"aldric_resolve": aldric_resolve,
	}


func from_dict(d: Dictionary) -> bool:
	var version: int = int(d.get("version", 0))
	if version < OLDEST_VERSION or version > VERSION:
		push_warning("save: unsupported version %s" % str(d.get("version")))
		return false
	reset()
	for k: String in d.get("flags", {}):
		flags[k] = d["flags"][k]
	for k: String in d.get("inventory", {}):
		inventory[k] = int(d["inventory"][k])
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
	aldric_resolve = str(d.get("aldric_resolve", ""))
	changed.emit()
	return true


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
