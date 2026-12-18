class_name SidebarLogic
extends RefCounted
## The sidebar's rules as plain functions (no nodes): when it may show, its badges and
## level-up notices, and the local map's projection, places and quest marker.

const PANELS: Array[String] = ["profile", "map", "settings"]


# --- availability ----------------------------------------------------------------------

## True where the sidebar exists: exploration (Ashford and its interiors, flat scenes such
## as Morlaine House, the world map). Not the title, battles, Game Over or the test pattern.
static func is_exploration(place: Node) -> bool:
	return place is BakedScene or place is FlatScene


## True when the rail may show and the menu may open: an exploration place with the player
## in control, no cutscene or battle starting, no dialogue, choice, examine box or modal
## up, no ambush beat, no transition and no pause-layer dialog.
static func available(place: Node) -> bool:
	if place == null or not is_instance_valid(place) or not place.is_inside_tree() or not is_exploration(place):
		return false
	if Router.busy or Router.current != place or Router.overlay_open():
		return false
	if not GameState.busy_reason.is_empty():
		return false
	if not bool(place.get("control_enabled")) or bool(place.get("frozen")):
		return false
	if place is WorldScene and (place.encountering or place.art_only):
		return false
	if place.has_method("_modal_open") and place._modal_open():
		return false
	if place is FlatScene and place.examine != null and place.examine.visible:
		return false
	return true


# --- badges and notices ----------------------------------------------------------------

static func hero_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in Data.hero_ids():
		if GameState.party.has(id):
			out.append(id)
	return out


static func level_of(id: String) -> int:
	return int(GameState.party.get(id, {}).get("level", 1))


## True while a hero has a level-up the Profile has not shown yet.
static func hero_unseen(id: String) -> bool:
	return level_of(id) > int(GameState.ui.get("seen_levels", {}).get(id, level_of(id)))


static func profile_badge() -> bool:
	for id: String in hero_ids():
		if hero_unseen(id):
			return true
	return false


static func mark_hero_seen(id: String) -> void:
	GameState.ui["seen_levels"][id] = level_of(id)


## True when the main quest's step changed since the Map was last opened.
static func map_badge() -> bool:
	return QuestLogic.objective_key(GameState) != str(GameState.ui.get("seen_quest_step", ""))


static func mark_map_seen() -> void:
	GameState.ui["seen_quest_step"] = QuestLogic.objective_key(GameState)


## "<Name> reached level N" for every level reached since the last notice, oldest hero
## first; marks them notified.
static func take_notices() -> Array[String]:
	var out: Array[String] = []
	var told: Dictionary = GameState.ui["notified_levels"]
	for id: String in hero_ids():
		var lv: int = level_of(id)
		if lv > int(told.get(id, lv)):
			out.append(Sb.t("sidebar.notice.level") % [str(Data.hero(id).get("name", id)), lv])
		told[id] = lv
	return out


# --- places ----------------------------------------------------------------------------

## The scene id of a place ("" for the world map and manor placeholders without one).
static func scene_id_of(place: Node) -> String:
	if place is WorldScene:
		return ""
	var v: Variant = place.get("scene_id") if place != null else null
	return "" if v == null else str(v)


## The name shown for where the party is (the Location box, the Map's nav sub-line).
static func location_name(place: Node) -> String:
	if place is WorldScene:
		return Sb.t("sidebar.map.world_name")
	var manor: String = manor_location(place)
	if not manor.is_empty():
		return str(World2Rules.location(Data.doc("world2"), manor).get("name", manor))
	var id: String = scene_id_of(place)
	var mid: String = SidebarData.local_map_id(id)
	if mid == id and not mid.is_empty():
		return str(SidebarData.local_map(mid)["title"])
	return str(GameState.location.get("name", id))


## The world2 location whose entry leads into the manor the place belongs to ("" if none).
static func manor_location(place: Node) -> String:
	if not (place is FlatScene) or str(place.get("manor_node")).is_empty():
		return ""
	return step_world_location({"marker": {"manor": str(place.get("manor_node"))}})


## The world2 location the main quest's current step points at ("" if none).
static func quest_world_location() -> String:
	var l: Dictionary = World2MapScreen.objective_location_of(Data.doc("world2"))
	if not l.is_empty():
		return str(l["id"])
	return step_world_location(QuestLogic.objective(GameState))


# --- local maps ------------------------------------------------------------------------

## A world point of the map's scene → local-map pixels (scene projection × scale).
static func project_to_map(map: Dictionary, p: Vector3) -> Vector2:
	var scene: Dictionary = Data.scene_json(str(map["scene"]))
	return BakedRules.project(scene["projection"], p) * float(map["scale"])


## A spawn of the map's scene (door / gate id) → local-map pixels; null if unknown.
static func spawn_px(map: Dictionary, spawn: String) -> Variant:
	var scene: Dictionary = Data.scene_json(str(map["scene"]))
	var s: Variant = scene.get("spawn", {}).get(spawn)
	if not (s is Array):
		return null
	return project_to_map(map, Vector3(float(s[0]), float(s[1]), float(s[2])))


## The door of an interior in its parent map: the spawn its exit back to the parent uses.
static func interior_door(scene_id: String, map: Dictionary) -> String:
	var d: Dictionary = Data.scene_json(scene_id)
	for e: Dictionary in d.get("exits", []):
		if str(e.get("to", "")) == str(map["scene"]):
			return str(e.get("spawn", ""))
	return ""


## Where the player is on the local map: {px, inside, door}; {} if not on this map.
static func player_on_map(map_id: String, scene_id: String, pos: Variant) -> Dictionary:
	var map: Dictionary = SidebarData.local_map(map_id)
	if map.is_empty():
		return {}
	if scene_id == str(map["scene"]):
		if not (pos is Vector3):
			return {}
		return {"px": project_to_map(map, pos), "inside": false, "door": nearest_spawn(map, pos)}
	var door: String = interior_door(scene_id, map)
	var px: Variant = spawn_px(map, door)
	if px == null:
		return {}
	return {"px": px, "inside": true, "door": door}


## The spawn (door or gate) of the map's scene nearest a world point.
static func nearest_spawn(map: Dictionary, p: Vector3) -> String:
	var best: String = ""
	var best_d: float = INF
	var spawns: Dictionary = Data.scene_json(str(map["scene"])).get("spawn", {})
	for id: String in spawns:
		var s: Array = spawns[id]
		var d: float = Vector2(float(s[0]), float(s[1])).distance_squared_to(Vector2(p.x, p.y))
		if d < best_d:
			best_d = d
			best = id
	return best


## The sub-location line ("Chapel square") for the nearest door or gate, or "".
static func sub_location(map: Dictionary, door: String) -> String:
	return str(map.get("subLocations", {}).get(door, ""))


## The local-map place whose pin is nearest a map point (for the PLACES highlight).
static func nearest_place(map: Dictionary, px: Vector2) -> int:
	var best: int = -1
	var best_d: float = INF
	for i: int in map["places"].size():
		var p: Array = map["places"][i]["px"]
		var d: float = px.distance_squared_to(Vector2(float(p[0]), float(p[1])))
		if d < best_d:
			best_d = d
			best = i
	return best


## The world2 location a quest step points at: marker.world, or the location whose entry
## leads to marker.manor (Morlaine House: any manor node → the location that enters it).
static func step_world_location(step: Dictionary) -> String:
	var m: Dictionary = step.get("marker", {})
	if m.has("world"):
		return str(m["world"])
	if m.has("manor"):
		var any: String = ""
		for l: Dictionary in Data.doc("world2").get("locations", []):
			var e: Variant = l.get("enter")
			if e is Dictionary and e.has("manorNode"):
				if str(e["manorNode"]) == str(m["manor"]):
					return str(l["id"])
				any = str(l["id"])
		return any
	return ""


## The tracked main quest's marker on a local map: {px, label, exit, inside, objective,
## title}; {} when there is no active main quest. Inside the map when the step names this
## scene (marker.scene + marker.spawn); else on the exit questExits names for the target,
## else on the exit whose worldSpawn is nearest the target in world2 coordinates.
static func quest_marker(map_id: String) -> Dictionary:
	var map: Dictionary = SidebarData.local_map(map_id)
	var q: Dictionary = QuestLogic.main_quest(GameState)
	if map.is_empty() or q.is_empty():
		return {}
	var step: Dictionary = QuestLogic.current_step(GameState, str(q["id"]))
	var out: Dictionary = {"title": str(q.get("title", "")), "objective": str(step.get("objective", ""))}
	var m: Dictionary = step.get("marker", {})
	if str(m.get("scene", "")) == str(map["scene"]) and m.has("spawn"):
		var px: Variant = spawn_px(map, str(m["spawn"]))
		if px != null:
			out.merge({"px": px, "label": out["objective"], "exit": "", "inside": true})
			return out
	var target: String = step_world_location(step)
	var exit: Dictionary = quest_exit(map, target)
	if exit.is_empty():
		return out
	out.merge({"px": Vector2(float(exit["px"][0]), float(exit["px"][1])), "label": str(exit["label"]),
		"exit": str(exit["id"]), "side": str(exit["side"]), "inside": false})
	return out


static func quest_exit(map: Dictionary, target: String) -> Dictionary:
	var by_id: Dictionary = {}
	for e: Dictionary in map["exits"]:
		by_id[str(e["id"])] = e
	var named: String = str(map.get("questExits", {}).get(target, ""))
	if by_id.has(named):
		return by_id[named]
	var w2: Dictionary = Data.doc("world2")
	var loc: Dictionary = World2Rules.location(w2, target) if not target.is_empty() else {}
	if loc.is_empty():
		return {}
	var c: Array = loc.get("trigger", {}).get("center", [0, 0])
	var goal := Vector2(float(c[0]), float(c[1]))
	var best: Dictionary = {}
	var best_d: float = INF
	for e: Dictionary in map["exits"]:
		var s: Variant = w2.get("spawns", {}).get(str(e["worldSpawn"]))
		if not (s is Array):
			continue
		var d: float = Vector2(float(s[0]), float(s[1])).distance_to(goal)
		if d < best_d:
			best_d = d
			best = e
	return best


## The world-map location the party is at or nearest (for the World tab's YOU marker away
## from the world map): Ashford for its map and interiors, Morlaine for the manor.
static func world_anchor(place: Node) -> Vector3:
	var w2: Dictionary = Data.doc("world2")
	if place is WorldScene:
		return place.hero.sim
	var id: String = scene_id_of(place)
	var mid: String = SidebarData.local_map_id(id)
	var loc_id: String = ""
	var in_manor: bool = place is FlatScene and not str(place.get("manor_node")).is_empty()
	for l: Dictionary in w2.get("locations", []):
		var e: Variant = l.get("enter")
		if not (e is Dictionary):
			continue
		if (e.has("scene") and (str(e["scene"]) == id or str(e["scene"]) == mid)) or (in_manor and e.has("manorNode")):
			loc_id = str(l["id"])
			break
	var loc: Dictionary = World2Rules.location(w2, loc_id) if not loc_id.is_empty() else {}
	if loc.is_empty():
		return Vector3.INF
	var c: Array = loc["trigger"]["center"]
	return Vector3(float(c[0]), float(c[1]), float(c[2]) if c.size() > 2 else 0.0)
