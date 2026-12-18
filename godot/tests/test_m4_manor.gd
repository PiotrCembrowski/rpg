extends GutTest
## M4: the house graph, locks, placeholders, exit ↔ spawn matching, map data, saves.

var g: LocationGraph


func before_each() -> void:
	GameState.reset()
	g = LocationGraph.shared()


func after_each() -> void:
	GameState.reset()


func test_manor_data_validates() -> void:
	assert_eq(ManorData.validate(Data.manor(), "manor.json", Data.locks().get("locks", {})), PackedStringArray())


func test_bad_manor_data_is_reported() -> void:
	var d: Dictionary = {"nodes": [{"id": "X", "name": "X", "floor": "attic", "kind": "room", "description": "d",
		"mapRect": [0, 0, 1, 1], "mapCenter": [0, 0]}], "edges": [{"a": "X", "b": "Y", "locked": "Secret words"}], "links": []}
	var errs := ManorData.validate(d, "m.json", {})
	assert_eq(errs.size(), 3, str(errs))  # floor, unknown node Y, unknown lock text


func test_graph_has_59_nodes_and_six_scenes() -> void:
	assert_eq(g.order.size(), 59)
	var with_scene: int = 0
	for id: String in g.order:
		if not LocationGraph.scene_for(id).is_empty():
			with_scene += 1
	assert_eq(with_scene, 6)


func test_every_node_reachable_from_e1_ignoring_locks() -> void:
	assert_eq(g.reachable("E1").size(), 59)


func test_adjacency_is_symmetric_except_one_way() -> void:
	for id: String in g.order:
		for c: Dictionary in g.connections(id):
			var to: String = c["to"]
			if c["kind"] == "one-way" or to.begins_with("world:"):
				continue
			assert_false(g.connection(to, id).is_empty(), "%s -> %s has no way back" % [id, to])


func test_one_way_drop() -> void:
	assert_true(g.neighbours("U1").has("G5"))
	assert_false(g.neighbours("G5").has("U1"))
	assert_true(g.is_open(g.connection("U1", "G5"), GameState))


func test_road_back_to_the_world() -> void:
	var c: Dictionary = g.connection("E1", "world:morlaine")
	assert_false(c.is_empty())
	assert_eq(c["label"], "The road back")


func test_shortest_path() -> void:
	assert_eq(g.path("E1", "E3"), ["E1", "E2", "E3"] as Array[String])
	assert_eq(g.path("G7", "B7"), ["G7", "B7"] as Array[String], "secret stair C ignoring locks")
	var locked: Array[String] = g.path("G7", "B7", GameState)
	assert_ne(locked.size(), 2, "with locks the secret stair is shut")


func test_front_door_after_dusk_one_side_only() -> void:
	GameState.time_hours = 12.0
	assert_false(g.is_open(g.connection("E3", "G1"), GameState), "day: shut from outside")
	assert_true(g.is_open(g.connection("G1", "E3"), GameState), "always open from inside")
	GameState.time_hours = 18.5
	assert_true(g.is_open(g.connection("E3", "G1"), GameState))
	GameState.time_hours = 1.0
	assert_true(g.is_open(g.connection("E3", "G1"), GameState), "midnight counts as after dusk")


func test_flag_locks() -> void:
	var d: Dictionary = g.connection("G18", "B9")
	assert_false(g.is_open(d, GameState))
	GameState.set_flag("chapel_reconsecrated")
	assert_true(g.is_open(d, GameState))
	assert_false(g.is_open(g.connection("E5", "B9"), GameState), "tunnel F shut from the mausoleum")
	assert_true(g.is_open(g.connection("B9", "E5"), GameState), "open from the crypt side")


func test_unknown_lock_is_locked() -> void:
	assert_false(LockRules.is_open(GameState, "A lock nobody wrote down"))


func test_rest_points() -> void:
	assert_true(g.is_rest_point("G16", GameState))
	assert_false(g.is_rest_point("G18", GameState))
	GameState.set_flag("chapel_reconsecrated")
	assert_true(g.is_rest_point("G18", GameState))
	assert_false(g.is_rest_point("G1", GameState))


func test_key_items_by_room() -> void:
	assert_eq(g.key_items_in("E1"), [{"item": "Gate key", "id": "gate_key"}] as Array[Dictionary])
	for id: String in ["E8", "U4", "B9"]:
		assert_eq(g.key_items_in(id)[0]["id"], "sanctum_key_piece")
	assert_true(g.key_items_in("G1").is_empty())


## Exits of a node as the game builds them: the scene's own, or the placeholder's.
func _exits(id: String) -> Array:
	var sid: String = LocationGraph.scene_for(id)
	if not sid.is_empty():
		return Data.scene_json(sid).get("exits", [])
	return PlaceholderRoom.exits_for(id, g)


func _target(e: Dictionary) -> String:
	return "world:" + _world_location(str(e["worldSpawn"])) if e["to"] == "world" else str(e["to"])


## The world2 location whose returnSpawn is this spawn (the road out of the estate).
func _world_location(spawn: String) -> String:
	for l: Dictionary in Data.doc("world2")["locations"]:
		if str(l.get("returnSpawn", "")) == spawn:
			return str(l["id"])
	return spawn


func test_scene_exits_match_the_graph() -> void:
	for id: String in g.order:
		var targets: Array[String] = []
		for e: Dictionary in _exits(id):
			targets.append(_target(e))
			assert_true(g.neighbours(id).has(_target(e)), "%s exit to %s is not in the graph" % [id, _target(e)])
		for n: String in g.neighbours(id):
			assert_true(targets.has(n), "%s has no exit to its neighbour %s" % [id, n])


func test_every_exit_has_a_matching_spawn() -> void:
	for id: String in g.order:
		for e: Dictionary in _exits(id):
			var to: String = _target(e)
			if to.begins_with("world:") or str(e.get("kind", "")) == "one-way":
				continue
			var back: bool = false
			for e2: Dictionary in _exits(to):
				if _target(e2) == id:
					back = true
			assert_true(back, "arriving in %s from %s finds no door back" % [to, id])


func test_walking_reaches_every_node() -> void:
	# A BFS over the exits the player can actually use, with every lock opened by debug.
	for f: String in ["organ_solved", "chapel_reconsecrated", "act2", "bolt_opened_from_below", "crypt_door_opened"]:
		GameState.set_flag(f)
	GameState.time_hours = 22.0
	var seen: Dictionary = {"E1": true}
	var queue: Array[String] = ["E1"]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for e: Dictionary in _exits(cur):
			var to: String = _target(e)
			if to.begins_with("world:") or seen.has(to) or not LockRules.is_open(GameState, e.get("locked")):
				continue
			seen[to] = true
			queue.append(to)
	assert_eq(seen.size(), 59)


func test_placeholder_room_build() -> void:
	var t0: int = Time.get_ticks_msec()
	var d: Dictionary = PlaceholderRoom.build("hall", g)
	gut.p("placeholder build: %d ms" % (Time.get_ticks_msec() - t0))
	assert_eq(d["exits"].size(), g.connections("hall").size())
	var walk: WalkMask = WalkMask.from_image(d["_images"]["walkMask"])
	for e: Dictionary in d["exits"]:
		var sp: Vector2 = Vector2(float(e["spawnPoint"][0]), float(e["spawnPoint"][1]))
		assert_true(walk.is_walkable(int(sp.x), int(sp.y)), "spawn of %s is walkable" % e["id"])
		var poly: PackedVector2Array = FlatRules.to_polygon(e["polygon"])
		var c: Vector2 = FlatRules.polygon_bounds(poly).get_center()
		assert_true(walk.is_walkable(int(c.x), int(c.y)), "exit %s can be walked into" % e["id"])
	assert_true(d["hotspots"].is_empty(), "corridors have no description")
	var e1: Dictionary = PlaceholderRoom.build("E1", g)
	assert_eq(e1["hotspots"].size(), 1)
	assert_eq(e1["hotspots"][0]["take"][0]["id"], "gate_key")
	var road: Array = e1["exits"].filter(func(e: Dictionary) -> bool: return e["to"] == "world")
	assert_eq(road.size(), 1)
	assert_eq(road[0]["worldSpawn"], "morlaine_gate")


func test_estate_map_positions_inside_rects() -> void:
	for id: String in g.order:
		var n: Dictionary = g.node(id)
		if n.get("mapRect") is Array:
			var r: Array = n["mapRect"]
			var c: Array = n["mapCenter"]
			assert_true(float(c[0]) >= float(r[0]) and float(c[0]) <= float(r[2]) and float(c[1]) >= float(r[1]) and float(c[1]) <= float(r[3]),
				"%s mapCenter inside its mapRect" % id)


func test_visited_survives_save_and_load() -> void:
	var dir: String = "user://test_saves_m4"
	SaveService.dir = dir
	GameState.mark_visited("G5")
	GameState.mark_visited("E1")
	GameState.location = {"kind": "manor", "manor_node": "G2", "position": Vector2(300, 220), "name": "Cloakroom"}
	assert_eq(SaveService.save("1"), OK)
	GameState.reset()
	assert_false(GameState.visited.get("G5", false))
	SaveService.load("1")
	assert_true(GameState.visited.get("G5", false))
	assert_eq(PlaceTargets.from_location(GameState.location), {"manor": "G2", "position": [300.0, 220.0]})
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	SaveService.dir = "user://saves"


func test_room_fx_data() -> void:
	assert_true(Data.scene_json("manor_ballroom").get("fx", {}).has("bob"))
	assert_true(Data.scene_json("manor_library").get("fx", {}).has("pulse"))
	assert_true(Data.scene_json("manor_chapel").get("fx", {}).has("consecrated"))
	GameState.time_hours = 0.5
	assert_true(LockRules.evaluate(GameState, "time>=midnight"))
	GameState.time_hours = 23.0
	assert_false(LockRules.evaluate(GameState, "time>=midnight"))
