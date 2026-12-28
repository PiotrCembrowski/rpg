extends GutTest
## M5: baked scenes — projection, walk grid and collision, path-finding, the depth test,
## the light tint (against tools/preview_baked_scene.py), exits both ways, gates, the scene.

const BAKED: Array[String] = ["ashford", "tavern", "chapel", "council", "herbalist", "library", "cottage", "storeroom"]
const INTERIORS: Dictionary[String, String] = {"hall_door": "council", "tavern_door": "tavern", "chapel_door": "chapel",
	"herbalist_door": "herbalist", "library_door": "library", "cottage_door": "cottage", "storeroom_door": "storeroom"}

var _scene: BakedScene = null


func after_each() -> void:
	if _scene != null:
		_scene.queue_free()
		_scene = null
	GameState.reset()


func _grid(id: String) -> BakedRules.WalkGrid:
	var d: Dictionary = Data.scene_json(id)
	var walk: Image = (load(JsonIO.sibling(d["_path"], d["walk"]["image"])) as Texture2D).get_image()
	var fl: Image = (load(JsonIO.sibling(d["_path"], d["floor"]["image"])) as Texture2D).get_image()
	return BakedRules.WalkGrid.from_images(walk, fl, float(d["walk"]["cell"]))


func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# --- data ---------------------------------------------------------------------------

func test_eight_baked_scenes_validate() -> void:
	assert_eq(Array(Data.scene_ids("baked")).size(), 8)
	for id: String in BAKED:
		var d: Dictionary = Data.scene_json(id)
		var c := DataCheck.new(d["_path"])
		BakedSceneData.validate(d, c)
		assert_eq(c.errors, PackedStringArray(), id)


func test_bad_baked_scene_is_reported_with_field() -> void:
	var d: Dictionary = Data.scene_json("tavern").duplicate(true)
	d["depth"]["bin"] = "nope.bin"
	d["exits"][0].erase("prompt")
	d["spawn"]["door"] = [1, 2]
	var c := DataCheck.new("tavern/scene.json")
	BakedSceneData.validate(d, c)
	var all: String = "\n".join(c.errors)
	assert_eq(c.errors.size(), 3, all)
	assert_string_contains(all, "depth.bin")
	assert_string_contains(all, "exits[0]")
	assert_string_contains(all, "spawn.door")


func test_every_npc_preset_has_a_line() -> void:
	assert_eq(BakedSceneData.validate_lines(Data), PackedStringArray())


# --- projection and input ------------------------------------------------------------

func test_projection_round_trip_on_the_floor() -> void:
	for id: String in ["ashford", "tavern"]:
		var d: Dictionary = Data.scene_json(id)
		var z: float = float(d["groundZ"])
		for p: Vector3 in [Vector3(1879, 2473, z), Vector3(0, 0, z), Vector3(37.5, 211.25, z), Vector3(4000, 120, z)]:
			var s: Vector2 = BakedRules.project(d["projection"], p)
			assert_almost_eq(BakedRules.unproject(d["projection"], s, z), p, Vector3.ONE * 1e-4, id)


func test_projection_matches_the_formula() -> void:
	var proj: Dictionary = {"ox": 2174, "oy": -1071}
	assert_eq(BakedRules.project(proj, Vector3(1879, 2473, 6)), Vector2(1879 - 2473 + 2174, (1879 + 2473) / 2.0 - 6 - 1071))


func test_screen_directions_map_to_world() -> void:
	var r: float = 1.0 / sqrt(2.0)
	assert_almost_eq(BakedRules.screen_to_world_dir(Vector2(0, -1)), Vector2(-r, -r), Vector2.ONE * 1e-5)
	assert_almost_eq(BakedRules.screen_to_world_dir(Vector2(1, 0)), Vector2(r, -r), Vector2.ONE * 1e-5)
	assert_almost_eq(BakedRules.screen_to_world_dir(Vector2(0, 1)), Vector2(r, r), Vector2.ONE * 1e-5)
	assert_almost_eq(BakedRules.screen_to_world_dir(Vector2(-1, 0)), Vector2(-r, r), Vector2.ONE * 1e-5)
	# a diagonal sums the two (up + right = straight −y in the world)
	assert_almost_eq(BakedRules.screen_to_world_dir(Vector2(r, -r)), Vector2(0, -1), Vector2.ONE * 1e-5)
	# moving screen-right projects to the right
	var proj: Dictionary = {"ox": 0, "oy": 0}
	var d: Vector2 = BakedRules.screen_to_world_dir(Vector2(1, 0))
	assert_gt(BakedRules.project(proj, Vector3(d.x, d.y, 0)).x, 0.0)


func test_sprite_rect_rounds_like_python() -> void:
	assert_eq(BakedRules.round_half_even(2.5), 2)
	assert_eq(BakedRules.round_half_even(3.5), 4)
	assert_eq(BakedRules.round_half_even(-0.5), 0)
	assert_eq(BakedRules.sprite_top_left(Vector2(100, 200), Vector2i(29, 62)), Vector2i(86, 142))  # 85.5 → 86
	assert_eq(BakedRules.sprite_top_left(Vector2(100, 200), Vector2i(27, 62)), Vector2i(86, 142))  # 86.5 → 86


# --- collision and path-finding -----------------------------------------------------

const ROOM: Array[String] = [
	"..........",
	"..........",
	"..........",
	".....#....",
	".....#....",
	".....#....",
	"..........",
	"..........",
	"..........",
]


func test_collision_slides_along_a_wall() -> void:
	var g := BakedRules.WalkGrid.from_rows(ROOM, 8.0)
	# the wall column is x ∈ [40, 48), y ∈ [24, 48); push diagonally into it from the left
	var p := Vector2(32, 28)
	for i: int in 10:
		p = g.move_circle(p, Vector2(2, 2), BakedRules.BODY_RADIUS)
	assert_lte(p.x, 40.0 - BakedRules.BODY_RADIUS + 0.001, "stopped at the wall")
	assert_gt(p.y, 44.0, "slid along it")
	assert_true(g.circle_free(p.x, p.y, BakedRules.BODY_RADIUS))


func test_cannot_leave_the_grid_or_enter_blocked() -> void:
	var g := BakedRules.WalkGrid.from_rows(ROOM, 8.0)
	var p := Vector2(8, 8)
	for i: int in 20:
		p = g.move_circle(p, Vector2(-3, -3), BakedRules.BODY_RADIUS)
	assert_gte(p.x, BakedRules.BODY_RADIUS - 0.001)
	assert_gte(p.y, BakedRules.BODY_RADIUS - 0.001)
	assert_false(g.circle_free(44, 36, BakedRules.BODY_RADIUS))
	var q: Vector2 = g.nearest_free(Vector2(44, 36), BakedRules.BODY_RADIUS)
	assert_true(g.circle_free(q.x, q.y, BakedRules.BODY_RADIUS))
	assert_lt(q.distance_to(Vector2(44, 36)), 24.0)


func test_npcs_block_like_a_circle() -> void:
	var g := BakedRules.WalkGrid.from_rows(ROOM, 8.0)
	var npc := Vector2(20, 44)
	var p := Vector2(20, 20)
	for i: int in 20:
		p = g.move_circle(p, Vector2(0, 2), BakedRules.BODY_RADIUS, [npc])
	assert_gte(p.distance_to(npc), 2.0 * BakedRules.BODY_RADIUS - 2.0)
	# moving away is always allowed
	var away: Vector2 = g.move_circle(Vector2(20, 33), Vector2(0, -2), BakedRules.BODY_RADIUS, [npc])
	assert_eq(away, Vector2(20, 31))


func test_path_goes_around_and_never_through_blocked() -> void:
	var g := BakedRules.WalkGrid.from_rows(ROOM, 8.0)
	var path: PackedVector2Array = g.find_path(Vector2(20, 36), Vector2(68, 36), BakedRules.BODY_RADIUS)
	assert_gt(path.size(), 1, "turns around the wall")
	var at := Vector2(20, 36)
	for q: Vector2 in path:
		assert_true(g.segment_free(at, q, BakedRules.BODY_RADIUS), "%s → %s" % [at, q])
		at = q
	assert_almost_eq(at, Vector2(68, 36), Vector2.ONE * 0.01)


func test_town_doors_and_gates_reachable_from_start() -> void:
	var g := _grid("ashford")
	var d: Dictionary = Data.scene_json("ashford")
	var start: Vector3 = _v3(d["spawn"]["start"])
	for key: String in d["spawn"]:
		var s: Vector3 = _v3(d["spawn"][key])
		var to: Vector2 = g.nearest_free(Vector2(s.x, s.y), BakedRules.BODY_RADIUS)
		assert_lt(to.distance_to(Vector2(s.x, s.y)), 8.0, "spawn %s is (nearly) free" % key)
		var path: PackedVector2Array = g.find_path(Vector2(start.x, start.y), to, BakedRules.BODY_RADIUS)
		assert_false(path.is_empty(), "path to " + key)


func test_river_and_buildings_are_not_walkable() -> void:
	var g := _grid("ashford")
	var walk: int = 0
	for v: int in g.walk:
		walk += v
	var share: float = float(walk) / g.walk.size()
	assert_between(share, 0.05, 0.6, "only streets and open ground are walkable")
	# the depth of a door's building lies behind the door rect: the building itself is blocked
	var d: Dictionary = Data.scene_json("ashford")
	for e: Dictionary in d["exits"]:
		if INTERIORS.has(str(e["id"])):
			var r: Array = e["rect"]
			var c := Vector2((float(r[0]) + float(r[2])) / 2.0, (float(r[1]) + float(r[3])) / 2.0)
			assert_false(g.walkable_at(c.x - 48.0, c.y - 48.0), 
				"inside the building behind " + str(e["id"]))


# --- depth test ------------------------------------------------------------------------

func test_depth_crop_and_test_on_4x4() -> void:
	var dep := BakedDepth.from_values([
		[10, 11, 300, 13],
		[20, 21, 300, 23],
		[30, 31, 300, 33],
		[0, 0, 0, 0],
	])
	assert_eq(dep.at(2, 1), 300)
	assert_eq(dep.at(9, 9), 0)
	# RG8 in file order: R = low byte, G = high byte (the shader reads it with depth_lo_hi)
	var b: PackedByteArray = dep.crop_bytes(1, 0, 2, 2)
	assert_eq(Array(b), [11, 0, 300 & 255, 300 >> 8, 21, 0, 300 & 255, 300 >> 8])
	# outside the image is 0 (nothing in front)
	var o: PackedByteArray = dep.crop_bytes(-1, -1, 2, 2)
	assert_eq(Array(o), [0, 0, 0, 0, 0, 0, 10, 0])
	# a 1×3 sprite whose feet are on row 2 at depth 40: the column of 300 hides it, the rest shows
	for row: int in 3:
		var sprite_row: float = row  # the sprite's top is screen row 0
		assert_true(BakedRules.pixel_visible(dep.at(1, row), 40.0, 2.0, sprite_row), "col 1 row %d" % row)
		assert_false(BakedRules.pixel_visible(dep.at(2, row), 40.0, 2.0, sprite_row), "col 2 row %d" % row)
	# the +2 tolerance: a scene surface 2 deeper still shows the sprite, 3 does not
	assert_true(BakedRules.pixel_visible(42.0, 40.0, 0.0, 0.0))
	assert_false(BakedRules.pixel_visible(43.0, 40.0, 0.0, 0.0))
	# higher rows of the billboard are closer to the camera
	assert_true(BakedRules.pixel_visible(45.0, 40.0, 5.0, 0.0))


func test_depth_bin_loads_full_size() -> void:
	var d: Dictionary = Data.scene_json("ashford")
	var dep := BakedDepth.from_file(JsonIO.sibling(d["_path"], d["depth"]["bin"]), 4290, 2517)
	assert_eq(dep.bytes.size(), 4290 * 2517 * 2)
	# the start point's floor is visible: its depth is x + y + z (within a few units)
	var s: Vector3 = _v3(d["spawn"]["start"])
	var p: Vector2 = BakedRules.project(d["projection"], s)
	assert_almost_eq(float(dep.at(int(p.x), int(p.y))), s.x + s.y + s.z, 4.0)


# --- light ------------------------------------------------------------------------------

## tools/preview_baked_scene.py tint(sc, x, y, z + 40), computed with the reference script.
const TINTS: Array = [
	["ashford", Vector3(1879, 2473, 6), Color(1.073641, 0.973082, 0.997465)],
	["ashford", Vector3(2701, 2320, 6), Color(1.35, 1.35, 1.35)],
	["ashford", Vector3(380, 2450, 6), Color(0.454896, 0.546036, 0.764594)],
	["tavern", Vector3(40, 262, 4), Color(1.077321, 0.847602, 0.696163)],
]


func test_light_tint_matches_reference_script() -> void:
	for t: Array in TINTS:
		var d: Dictionary = Data.scene_json(t[0])
		var c: Color = BakedRules.tint(d["ambient"], d["lights"], t[1])
		var want: Color = t[2]
		assert_almost_eq(Vector3(c.r, c.g, c.b), Vector3(want.r, want.g, want.b), Vector3.ONE * 1e-4, str(t))


func test_light_index_finds_every_reaching_light() -> void:
	var d: Dictionary = Data.scene_json("ashford")
	var idx := BakedRules.LightIndex.new(d["lights"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i: int in 200:
		var p := Vector3(rng.randf_range(0, 4736), rng.randf_range(0, 4736), 6)
		var a: Color = BakedRules.tint(d["ambient"], d["lights"], p)
		var b: Color = BakedRules.tint(d["ambient"], d["lights"], p, idx.near(p.x, p.y)) if not idx.near(p.x, p.y).is_empty() else BakedRules.tint(d["ambient"], [], p)
		assert_almost_eq(Vector3(a.r, a.g, a.b), Vector3(b.r, b.g, b.b), Vector3.ONE * 1e-5, str(p))


func test_flicker_only_warm_lights_and_small() -> void:
	assert_true(BakedRules.is_warm({"color": [2.4, 1.3, 0.5]}))
	assert_false(BakedRules.is_warm({"color": [0.5, 0.6, 0.9]}))
	for i: int in 50:
		assert_between(BakedRules.flicker_noise(i, i * 0.37), -1.0, 1.0)


# --- exits --------------------------------------------------------------------------------

func test_every_door_works_both_ways() -> void:
	var town: Dictionary = Data.scene_json("ashford")
	var found: Dictionary[String, bool] = {}
	for e: Dictionary in town["exits"]:
		if str(e["to"]) == "world":
			continue
		var inner: Dictionary = Data.scene_json(str(e["to"]))
		assert_eq(INTERIORS.get(str(e["id"]), ""), str(e["to"]), "building → interior")
		assert_true(inner["spawn"].has(str(e["spawn"])), "%s has spawn %s" % [e["to"], e["spawn"]])
		var back: Array = inner["exits"].filter(func(x: Dictionary) -> bool: return x["to"] == "ashford")
		assert_eq(back.size(), 1, str(e["to"]) + " leads back")
		assert_true(town["spawn"].has(str(back[0]["spawn"])), "ashford has spawn " + str(back[0]["spawn"]))
		# coming back puts the player at this door
		var at: Vector3 = _v3(town["spawn"][back[0]["spawn"]])
		assert_lt(Vector2(at.x, at.y).distance_to(Vector2((e["rect"][0] + e["rect"][2]) / 2.0, (e["rect"][1] + e["rect"][3]) / 2.0)), 64.0)
		found[str(e["to"])] = true
	assert_eq(found.size(), 7)


func test_no_spawn_lands_inside_an_edge_exit() -> void:
	for id: String in BAKED:
		var d: Dictionary = Data.scene_json(id)
		for key: String in d["spawn"]:
			for e: Dictionary in d["exits"]:
				if e.get("edge", false):
					assert_false(BakedRules.in_rect(e["rect"], _v3(d["spawn"][key])), "%s spawn %s in %s" % [id, key, e["id"]])


func test_three_gates_lead_to_their_world_spawns() -> void:
	var town: Dictionary = Data.scene_json("ashford")
	var gates: Dictionary[String, String] = {}
	for e: Dictionary in town["exits"]:
		if e["to"] == "world":
			assert_true(e.get("edge", false))
			gates[str(e["id"])] = str(e["worldSpawn"])
			assert_eq(PlaceTargets.world_exit(e), {"world": {"spawn": e["worldSpawn"]}})
	assert_eq(gates, {"gate_church": "ashford_gate_church", "gate_east": "ashford_gate_east",
		"gate_south": "ashford_gate_south"} as Dictionary[String, String])
	for g: String in gates:
		assert_true(town["spawn"].has(g), "the town has spawn " + g)


# --- the scene ---------------------------------------------------------------------------

func _load(t: Dictionary) -> BakedScene:
	_scene = (load("res://scenes/explore_baked/baked_scene.tscn") as PackedScene).instantiate()
	add_child(_scene)
	await _scene.enter(t)
	return _scene


func test_street_speed_and_indoor_speed() -> void:
	for id: String in ["ashford", "tavern"]:
		var s: BakedScene = await _load({"scene": id})
		var speed := 64.0 if id == "ashford" else 48.0
		var at := Vector2(s.hero.sim.x, s.hero.sim.y)
		Input.action_press("move_right")
		s._move_player(0.05)
		Input.action_release("move_right")
		var moved := Vector2(s.hero.sim.x, s.hero.sim.y)
		assert_almost_eq(at.distance_to(moved), speed * 0.05, 0.01, id + " walk")
		s.path = PackedVector2Array([moved + (moved - at) * 5.0])
		Input.action_press("run")
		s._move_player(0.05)
		Input.action_release("run")
		var end := Vector2(s.hero.sim.x, s.hero.sim.y)
		assert_almost_eq(moved.distance_to(end), speed * 1.8 * 0.05, 0.01, id + " run along path")
		s.queue_free()
		_scene = null
		await get_tree().process_frame


func test_scene_spawns_by_gate_and_by_door() -> void:
	var s: BakedScene = await _load({"scene": "ashford", "spawn": "gate_east"})
	var gate: Vector3 = _v3(Data.scene_json("ashford")["spawn"]["gate_east"])
	assert_lt(Vector2(s.hero.sim.x, s.hero.sim.y).distance_to(Vector2(gate.x, gate.y)), 8.0)
	assert_eq(s.npcs.size(), 8)
	assert_eq(GameState.location["kind"], "baked")
	s.queue_free()
	_scene = null
	await get_tree().process_frame
	s = await _load({"scene": "tavern", "spawn": "door"})
	assert_eq(s.hero.sim, Vector3(40, 262, 4))
	assert_eq(s.exit_target(s.data["exits"][0]), {"scene": "ashford", "from": "tavern", "spawn": "tavern_door"})


func test_draw_order_follows_x_plus_y() -> void:
	var s: BakedScene = await _load({"scene": "tavern", "spawn": "door"})
	var all: Array[BakedActor] = s.npcs.duplicate()
	all.append(s.hero)
	all.sort_custom(func(a: BakedActor, b: BakedActor) -> bool: return a.z_index < b.z_index)
	for i: int in range(1, all.size()):
		assert_lte(all[i - 1].sim.x + all[i - 1].sim.y, all[i].sim.x + all[i].sim.y)
	assert_lt(all[-1].z_index, 4096)


func test_camera_clamps_and_centres_small_rooms() -> void:
	var s: BakedScene = await _load({"scene": "herbalist"})  # 512 wide: centred
	assert_eq(s.clamp_camera(Vector2(500, -50)), Vector2(-64, 0))
	assert_eq(s.clamp_camera(Vector2(-500, 5000)), Vector2(-64, 424 - 360))


func test_talk_needs_range_and_facing() -> void:
	var s: BakedScene = await _load({"scene": "herbalist"})
	var n: BakedActor = s.npcs[0]
	s.hero.sim = n.sim + Vector3(-20, 0, 0)
	s.facing = Vector2(1, 0)
	assert_eq(s.npc_in_reach(), n)
	s.facing = Vector2(-1, 0)
	assert_null(s.npc_in_reach(), "facing away")
	s.facing = Vector2(1, 0)
	s.hero.sim = n.sim + Vector3(-40, 0, 0)
	assert_null(s.npc_in_reach(), "too far")


## 60 fps budget: the per-frame work for 9 moving characters (crops, tint, sort) in the town.
func test_town_frame_cost_with_nine_moving_characters() -> void:
	var s: BakedScene = await _load({"scene": "ashford"})
	var all: Array[BakedActor] = s.npcs.duplicate()
	all.append(s.hero)
	for i: int in all.size():  # gather everyone around the square
		all[i].sim = Vector3(1860 + i * 9, 2440 + (i % 3) * 11, 6)
	var t0: int = Time.get_ticks_usec()
	for f: int in 120:
		for a: BakedActor in all:
			a.sim.x += 0.8  # everyone moves every frame: every crop is rebuilt
		s._update_actors(1.0 / 60.0)
	var per_frame_ms: float = (Time.get_ticks_usec() - t0) / 120.0 / 1000.0
	gut.p("baked town: %.3f ms per frame for 9 moving characters" % per_frame_ms)
	assert_lt(per_frame_ms, 4.0)
