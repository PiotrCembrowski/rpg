extends GutTest
## M6: world.json validation, the road graph (reachability, Dijkstra, time), selection by
## direction, encounter rolls and pools, road arrivals, and the map place.

var g: WorldGraph
var _map: WorldMap = null


func before_each() -> void:
	GameState.reset()
	g = WorldGraph.shared()


func after_each() -> void:
	if _map != null:
		_map.queue_free()
		_map = null
	GameState.reset()


func test_world_and_encounters_validate() -> void:
	assert_eq(WorldData.validate_doc(Data), PackedStringArray())


func test_bad_world_is_reported_with_field() -> void:
	var d: Dictionary = Data.world().duplicate(true)
	d["edges"][1]["danger"] = 5
	d["edges"][2]["b"] = "nowhere"
	d["nodes"][0]["enter"]["spawnByRoad"]["ferry"] = "gate_x"
	var errs := WorldData.validate(d, "world.json", Data.scene_ids(), Data.manor())
	var all: String = "\n".join(errs)
	assert_string_contains(all, "edges[1].danger")
	assert_string_contains(all, "unknown node nowhere")
	assert_string_contains(all, "spawnByRoad.ferry")


func test_every_non_junction_node_reachable_from_ashford() -> void:
	var r: Array[String] = g.reachable("ashford")
	for id: String in g.order:
		if g.node(id).get("at") is Array:
			assert_has(r, id)
	assert_eq(g.selectable_ids().size(), 21, "21 places to travel to")


func test_junctions_and_the_lake_are_not_selectable() -> void:
	for id: String in ["j_east", "j_south", "j_shore", "j_cross", "j_fields", "lake_veridian"]:
		assert_false(g.selectable(id), id)
	assert_true(g.selectable("morlaine"))


func test_dijkstra_path_and_time() -> void:
	# Ashford → Morlaine: by the Whispering Path, the bridge and the Hollow Ridge (871.9) beats the lake road (946.2)
	var r: Array[Dictionary] = g.route("ashford", "morlaine")
	var via: Array[String] = []
	for leg: Dictionary in r:
		via.append(str(leg["to"]))
	assert_eq(via, ["whispering_path", "stonebridge", "j_east", "hollow_ridge", "morlaine"] as Array[String])
	assert_almost_eq(g.route_length("ashford", "morlaine"), 150.3 + 202.6 + 88.7 + 181.7 + 248.6, 0.01)
	assert_almost_eq(g.route_hours("ashford", "morlaine"), 0.5 + 0.5 + 0.25 + 0.5 + 0.75, 1e-6)
	assert_eq(WorldGraph.hours_text(2.75), "2 h 45 min")
	assert_eq(WorldGraph.hours_text(0.5), "30 min")
	assert_eq(WorldGraph.hours_text(1.0), "1 h")
	# the route polyline starts at Ashford and ends at Morlaine
	var pts: PackedVector2Array = g.route_points("ashford", "morlaine")
	assert_eq(pts[0], g.at("ashford"))
	assert_eq(pts[pts.size() - 1], g.at("morlaine"))
	assert_almost_eq(WorldGraph.polyline_length(pts), g.route_length("ashford", "morlaine"), 25.0)


func test_route_follows_the_drawn_roads() -> void:
	# the church road route is the edge's own points, from Ashford's point to Saint Jude's
	var e: Dictionary = g.road_edge("ashford", "church")
	var pts: PackedVector2Array = g.route_points("ashford", "saint_jude")
	assert_eq(pts.size(), e["points"].size())
	for i: int in e["points"].size():
		assert_eq(pts[i], Vector2(float(e["points"][i][0]), float(e["points"][i][1])))
	assert_eq(pts[0], g.at("ashford"))
	assert_eq(pts[pts.size() - 1], g.at("saint_jude"))


func test_selection_moves_by_direction() -> void:
	var n: Array[String] = g.neighbours("ashford")
	n.sort()
	assert_eq(n, ["ironspine", "lakeside_road", "old_mill", "saint_jude", "watchers_keep", "whispering_path"] as Array[String],
		"through j_south and j_cross")
	assert_eq(g.neighbour_toward("ashford", Vector2(-1, -1)), "saint_jude")
	assert_eq(g.neighbour_toward("ashford", Vector2(1, -1)), "whispering_path")
	assert_eq(g.neighbour_toward("ashford", Vector2.RIGHT), "lakeside_road", "through the junction")
	assert_eq(g.neighbour_toward("ashford", Vector2.LEFT), "old_mill")
	assert_eq(g.neighbour_toward("ashford", Vector2(-1, 1)), "watchers_keep")
	assert_eq(g.neighbour_toward("ashford", Vector2.DOWN), "ironspine")
	assert_eq(g.neighbour_toward("stonebridge", Vector2.RIGHT), "travellers_camp")
	assert_eq(g.neighbour_toward("travellers_camp", Vector2.UP), "shadowed_trail")
	assert_eq(g.neighbour_toward("ironspine", Vector2.RIGHT), "drowned_ruins")
	assert_eq(g.neighbour_toward("watchers_keep", Vector2.LEFT), "frostcrown")


func test_encounter_roll_bounds() -> void:
	var per: float = float(Data.doc("encounters")["rollPerDanger"])
	assert_eq(WorldGraph.encounter_chance(0, per), 0.0)
	assert_almost_eq(WorldGraph.encounter_chance(3, per), 0.24, 1e-6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var hits: Array[int] = [0, 0, 0, 0]
	for d: int in 4:
		for i: int in 5000:
			if WorldGraph.roll_encounter(d, per, rng):
				hits[d] += 1
	assert_eq(hits[0], 0)
	for d: int in range(1, 4):
		assert_almost_eq(hits[d] / 5000.0, 0.08 * d, 0.015, "danger %d" % d)


func test_encounter_pools_grow_with_danger() -> void:
	var enc: Dictionary = Data.doc("encounters")
	var enemies := func(pool: Array[String]) -> Dictionary:
		var out: Dictionary = {}
		for id: String in pool:
			for s: String in enc["encounters"][id]["slots"]:
				out[enc["encounters"][id]["slots"][s]] = true
		return out
	assert_eq(enemies.call(WorldGraph.encounter_pool(enc, 1)).keys(), ["skeleton"])
	assert_true(enemies.call(WorldGraph.encounter_pool(enc, 2)).has("ghoul"))
	assert_false(enemies.call(WorldGraph.encounter_pool(enc, 2)).has("wraith"))
	assert_true(enemies.call(WorldGraph.encounter_pool(enc, 3)).has("wraith"))


func test_spawn_by_road_keys_exist_in_ashford() -> void:
	var by: Dictionary = g.node("ashford")["enter"]["spawnByRoad"]
	var spawns: Dictionary = Data.scene_json("ashford")["spawn"]
	for road: String in by:
		assert_true(spawns.has(str(by[road])), road)
		assert_false(g.road_edge("ashford", road).is_empty(), "an edge leaves Ashford by " + road)


func test_arrival_point_shows_the_road_taken() -> void:
	var p: Vector2 = g.arrival_point("ashford", "church")
	assert_eq(p, Vector2(777.6, 295.9))  # end of the church road's first segment (from Ashford's point)
	assert_eq(g.arrival_point("ashford", ""), g.at("ashford"))
	assert_ne(g.arrival_point("ashford", "lakeside"), g.at("ashford"))


func _load(t: Dictionary) -> WorldMap:
	_map = (load("res://scenes/world/world_map.tscn") as PackedScene).instantiate()
	add_child(_map)
	await _map.enter(t)
	return _map


func test_travel_advances_time_and_arrives() -> void:
	Debug.encounters_off = true
	var m: WorldMap = await _load({"world": "ashford"})
	GameState.time_hours = 22.0
	m.selected = "fishers_dock"
	m._start_trip("ashford", "fishers_dock", 0.0)
	m.travelling = true
	var guard: int = 0
	while m.travelling and guard < 2000:
		m._step_trip(1.0 / 30.0)
		guard += 1
	assert_eq(m.current, "fishers_dock")
	assert_almost_eq(GameState.time_hours, 23.0, 1e-4)  # 0.25 + 0.5 + 0.25, by the lake road
	assert_eq(GameState.location["world_node"], "fishers_dock")
	Debug.encounters_off = false


func test_resume_after_battle_keeps_progress() -> void:
	var m: WorldMap = await _load({"world": "ashford", "travel": {"from": "ashford", "to": "stonebridge", "s": 200.0}})
	assert_eq(m.current, "whispering_path", "the first leg (150.3) is behind")
	assert_true(m.trip["legs"][0]["timed"])
	assert_false(m.trip["legs"][1]["rolled"], "the second leg's middle (251.6) is ahead")
	assert_eq(m.return_target()["travel"]["to"], "stonebridge")


func test_rest_sets_dawn_and_heals() -> void:
	var m: WorldMap = await _load({"world": "saint_jude"})
	GameState.time_hours = 22.5
	GameState.party["aldric"]["hp"] = 3
	m.rest()
	assert_almost_eq(GameState.time_hours, 6.0, 1e-4)
	assert_eq(GameState.party["aldric"]["hp"], -1)


func test_quest_icons_follow_the_quest_state() -> void:
	var m: WorldMap = await _load({"world": "ashford"})
	assert_eq(m.quest_icons(), {} as Dictionary[String, String])
	QuestLogic.activate(GameState, "q_ashen_vow")  # side quests start with it
	assert_eq(m.quest_icons(), {"morlaine": "main_quest", "old_mill": "side_quest", "undercroft": "side_quest"} as Dictionary[String, String])
	GameState.mark_visited("E1")  # the road step is done: the gate step points into the manor, still Morlaine
	assert_eq(m.quest_icons()["morlaine"], "main_quest")
