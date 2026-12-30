class_name QuestLogic
extends RefCounted
## Quest steps complete from their `doneWhen` condition: visited:<id>, item:<id>, flag:<id>.
## Steps complete in order; a quest is done when its last step is. A side quest with a
## `startWhen` condition starts by itself once the condition holds (The Stolen Silver: the
## candlestick in the bag), and never with the main quest.


static func refresh(gs: Node) -> Array[String]:
	var finished: Array[String] = []
	for q: Dictionary in Data.quests():
		var id: String = q["id"]
		var st: Dictionary = gs.quests.get(id, {})
		if st.get("state", "inactive") == "inactive" and q.has("startWhen") and not st.is_empty() \
				and condition_met(gs, str(q["startWhen"])):
			st["state"] = "active"
		if st.get("state", "inactive") != "active":
			continue
		for step: Dictionary in q.get("steps", []):
			if st["steps"].get(step["id"], "todo") == "done":
				continue
			if not condition_met(gs, str(step.get("doneWhen", ""))):
				if q.get("parallel",false):
					continue
				break
			st["steps"][step["id"]] = "done"
		var all_done: bool = true
		for step: Dictionary in q.get("steps", []):
			if st["steps"].get(step["id"], "todo") != "done":
				all_done = false
		if all_done:
			st["state"] = "done"
			finished.append(id)
			# A quest reward (The Stolen Silver: 2 Holy Water) goes into the bag once, as it ends.
			for item_id: String in q.get("reward", {}).get("items", {}):
				gs.give_item(item_id, int(q["reward"]["items"][item_id]))
	return finished


static func condition_met(gs: Node, cond: String) -> bool:
	var parts: PackedStringArray = cond.split(":", true, 1)
	if parts.size() != 2:
		return false
	match parts[0]:
		"cleared":
			return CityHunt.ZONES.has(parts[1]) and CityHunt.ZONES[parts[1]].survivors(gs).is_empty()
		"visited":
			return gs.visited.get(parts[1], false)
		"item":
			return gs.has_item(parts[1])
		"flag":
			return gs.flag(parts[1])
	return false


static func activate(gs: Node, id: String) -> bool:
	if not gs.quests.has(id) or gs.quests[id].get("state") != "inactive":
		return false
	gs.quests[id]["state"] = "active"
	# TODO(design): when side quests start is undecided; they start with the main quest
	# so the world map and quest log have something to show.
	var q: Dictionary = Data.quest(id)
	if q.get("kind", "") == "main":
		for other: Dictionary in Data.quests():
			if other.get("kind", "") == "side" and not other.has("startWhen") \
					and gs.quests[other["id"]]["state"] == "inactive":
				gs.quests[other["id"]]["state"] = "active"
	refresh(gs)
	gs.changed.emit()
	return true


## The first unfinished step of a quest, or {} when it is inactive or done.
static func current_step(gs: Node, id: String) -> Dictionary:
	var st: Dictionary = gs.quests.get(id, {})
	if st.get("state", "") != "active":
		return {}
	for step: Dictionary in Data.quest(id).get("steps", []):
		if st["steps"].get(step["id"], "todo") != "done":
			return step
	return {}


## "quest:step" of the active main quest's current step ("" when none): the sidebar's Map
## badge shows while this differs from the step last seen on the Map panel.
static func objective_key(gs: Node) -> String:
	for q: Dictionary in Data.quests():
		if q.get("kind", "") == "main":
			var s: Dictionary = current_step(gs, q["id"])
			if not s.is_empty():
				return "%s:%s" % [q["id"], s["id"]]
	return ""


## The active main quest (the quest dictionary), or {} when none is active.
static func main_quest(gs: Node) -> Dictionary:
	for q: Dictionary in Data.quests():
		if q.get("kind", "") == "main" and not current_step(gs, q["id"]).is_empty():
			return q
	return {}


## The active main quest's current step (for the objective panel and the route).
static func objective(gs: Node) -> Dictionary:
	for q: Dictionary in Data.quests():
		if q.get("kind", "") == "main":
			var s: Dictionary = current_step(gs, q["id"])
			if not s.is_empty():
				return s
	return {}
