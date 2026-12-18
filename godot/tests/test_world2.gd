extends GutTest
## The explorable world map (world2.json): data, reachability with the step rules, the
## projection and click-to-floor, movement (sliding, steps, terrain speeds), A* weights,
## regions, triggers, encounters, the scene itself and its connections and saves.

var _scene: WorldScene = null
var w2: Dictionary
var grid: BakedRules.WalkGrid


func before_all() -> void:
	var t0: int = Time.get_ticks_msec()
	var sh: Dictionary = WorldScene.shared()
	gut.p("world2 shared data (grid + A* + depth): %d ms" % (Time.get_ticks_msec() - t0))
	w2 = sh["data"]
	grid = sh["grid"]


func after_each() -> void:
	if _scene != null:
		_scene.queue_free()
		_scene = null
	Input.action_release("move_right")
	Input.action_release("run")
	Debug.encounters_off = false
	Debug.encounter_rate = 1.0
	GameState.reset()


func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _load(t: Dictionary) -> WorldScene:
	_scene = (load("res://scenes/world2/world_scene.tscn") as PackedScene).instantiate()
	add_child(_scene)
	await _scene.enter(t)
	return _scene


## A small grid from rows ("." walkable, "#" blocked), floors and terrain codes per cell.
func _grid(rows: Array[String], floors: Array = [], terrain: Array = []) -> BakedRules.WalkGrid:
	var g := BakedRules.WalkGrid.from_rows(rows, 4.0)
	if not floors.is_empty():
		for r: int in g.rows:
			for c: int in g.cols:
				g.floor_z[r * g.cols + c] = int(floors[r][c])
	var img := Image.create_empty(g.cols, g.rows, false, Image.FORMAT_L8)
	for r: int in g.rows:
		for c: int in g.cols:
			img.set_pixel(c, r, Color8(int(terrain[r][c]) if not terrain.is_empty() else 2, 0, 0))
	var speeds := PackedFloat32Array([0.0, 1.25, 1.0, 0.7, 0.5, 1.25, 1.0])
	g.set_terrain(img, speeds, PackedByteArray([1, 5, 6]), 4, 6.0, 10.0)
	return g


# --- data ---------------------------------------------------------------------------

func test_world2_validates() -> void:
	assert_eq(World2Data.validate_doc(Data), PackedStringArray())
	assert_eq(Data.scene_entry("world2"), {"kind": "world_explore", "json": "res://data/world2.json"})
	assert_false(Data.scene_ids().has("world"), "the old world map is no longer a place")


func test_bad_world2_data_is_reported() -> void:
	var d: Dictionary = Data.doc("world2").duplicate(true)
	d["locations"][0]["enter"]["scene"] = "nowhere"
	d["locations"][2]["returnSpawn"] = "nope"
	d["spawns"].erase("morlaine_gate")
	d["regions"][0]["danger"] = 7
	d["encounters"]["pools"]["2"].append(["lich"])
	d["terrain"]["forest"]["speed"] = 0
	d["objective"]["q_ashen_vow"]["road"] = "atlantis"
	var all: String = "\n".join(World2Data.validate(d, "world2.json", Data.scene_ids(), Data.manor(), Data.doc("enemies"), Data.quests()))
	for want: String in ["unknown scene nowhere", "unknown spawn nope", "spawns.morlaine_gate: missing", "must be 0..3",
			"unknown enemy lich", "terrain.forest.speed", "unknown location atlantis"]:
		assert_string_contains(all, want)


func test_every_trigger_and_spawn_is_walkable() -> void:
	for id: String in w2["spawns"]:
		var p: Vector3 = _v3(w2["spawns"][id])
		assert_true(grid.walkable_at(p.x, p.y), "spawn " + id)
	for l: Dictionary in w2["locations"]:
		var c: Vector3 = _v3(l["trigger"]["center"])
		assert_true(grid.walkable_at(c.x, c.y), "trigger of " + str(l["id"]))


## A BFS over cells from ashford_gate_east with the exact step rule (4-way moves).
func test_every_trigger_and_spawn_is_reachable_with_the_step_rules() -> void:
	var start: Vector3 = _v3(w2["spawns"]["ashford_gate_east"])
	var seen := PackedByteArray()
	seen.resize(grid.cols * grid.rows)
	var queue: Array[Vector2i] = [grid.cell_of(Vector2(start.x, start.y))]
	seen[queue[0].y * grid.cols + queue[0].x] = 1
	var head: int = 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if not grid.walkable_cell(n.x, n.y) or seen[n.y * grid.cols + n.x] == 1 or not grid.step_ok(c, n):
				continue
			seen[n.y * grid.cols + n.x] = 1
			queue.append(n)
	gut.p("cells reachable from ashford_gate_east: %d" % queue.size())
	var walkable: int = 0
	for r: int in grid.rows:
		for c0: int in grid.cols:
			if grid.walkable_cell(c0, r):
				walkable += 1
	assert_eq(queue.size(), walkable, "no walkable pocket is cut off by the step rule")
	var points: Dictionary = {}
	for id: String in w2["spawns"]:
		points["spawn " + id] = _v3(w2["spawns"][id])
	for l: Dictionary in w2["locations"]:
		points["trigger " + str(l["id"])] = _v3(l["trigger"]["center"])
	for k: String in points:
		var c: Vector2i = grid.cell_of(Vector2(points[k].x, points[k].y))
		assert_eq(seen[c.y * grid.cols + c.x], 1, k + " is reachable")


## And Aldric's body (the collision circle) can walk into every trigger and onto every spawn.
func test_the_body_reaches_every_trigger() -> void:
	var r: float = World2Rules.body_radius(w2)
	assert_eq(r, 2.0, "player.radius 3 is clamped to half a cell")
	var from: Vector2 = Vector2(_v3(w2["spawns"]["ashford_gate_east"]).x, _v3(w2["spawns"]["ashford_gate_east"]).y)
	for l: Dictionary in w2["locations"]:
		var c: Vector3 = _v3(l["trigger"]["center"])
		var goal: Vector2 = grid.nearest_free(Vector2(c.x, c.y), r)
		var p: PackedVector2Array = grid.find_path(from, goal, r)
		assert_false(p.is_empty(), "a path to " + str(l["id"]))
		if not p.is_empty():
			assert_lt(p[p.size() - 1].distance_to(Vector2(c.x, c.y)), float(l["trigger"]["radius"]), str(l["id"]))
			var at: Vector2 = from
			for q: Vector2 in p:
				assert_true(grid.segment_free(at, q, r), "every leg to %s is free" % l["id"])
				at = q


# --- maths ----------------------------------------------------------------------------

func test_projection_round_trip() -> void:
	assert_eq(World2Rules.project(Vector3(1000, 1000, 0)), Vector2(1920, 56))
	assert_eq(World2Rules.project(Vector3(1402, 1506, 24)), Vector2(1402 - 1506 + 1920, (1402 + 1506) / 2.0 - 24 - 944))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i: int in 50:
		var p := Vector3(rng.randf_range(0, 4096), rng.randf_range(0, 4096), rng.randf_range(0, 200))
		var back: Vector3 = World2Rules.unproject(World2Rules.project(p), p.z)
		assert_almost_eq(back, p, Vector3(0.001, 0.001, 0.001))


## 10 points taken from floor.png: the click on their pixel finds them in 3 passes.
func test_click_to_floor_converges_in_three_passes() -> void:
	var samples: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	while samples.size() < 10:
		var c := Vector2i(rng.randi_range(200, 800), rng.randi_range(200, 900))
		if not grid.walkable_cell(c.x, c.y):
			continue
		# Pick cells in the middle of a flat patch, so the floor under the pixel is theirs.
		var flat: bool = true
		for o: Vector2i in [Vector2i(-2, -2), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-6, -6), Vector2i(-12, -12)]:
			if grid.floor_cell(c.x + o.x, c.y + o.y) != grid.floor_cell(c.x, c.y):
				flat = false
		if not flat:
			continue
		samples.append(Vector3((c.x + 0.5) * 4.0, (c.y + 0.5) * 4.0, grid.floor_cell(c.x, c.y)))
	var floors: Dictionary = {}
	for p: Vector3 in samples:
		floors[p.z] = true
		var s: Vector2 = World2Rules.project(p)
		var w: Vector3 = World2Rules.click_to_floor(grid, s, 24.0)
		assert_almost_eq(w, p, Vector3(0.01, 0.01, 0.01), "click on %s" % p)
		assert_eq(grid.floor_at(w.x, w.y), w.z, "a fixed point after 3 passes")
	gut.p("floors sampled: %s" % [floors.keys()])


func test_facing_rows() -> void:
	assert_eq(World2Rules.facing_row(Vector2(1, 1)), "down")
	assert_eq(World2Rules.facing_row(Vector2(-1, -1)), "up")
	assert_eq(World2Rules.facing_row(Vector2(-1, 1)), "left")
	assert_eq(World2Rules.facing_row(Vector2(1, -1)), "right")
	assert_eq(World2Rules.facing_row(Vector2(1, 0)), "right", "world +x is screen right and a bit down")
	assert_eq(World2Rules.facing_row(Vector2(0, 1)), "left")
	assert_eq(World2Rules.facing_row(Vector2.ZERO, "up"), "up", "standing keeps the row")


func test_walker_sheet() -> void:
	var a: AnimationSet = WorldScene.walker_animations(w2["player"])
	for dir: String in ["s", "w", "e", "n"]:
		assert_eq(a.frames["idle"][dir].size(), 1, dir)
		assert_eq(a.frames["walk"][dir].size(), 4, dir)
		assert_eq(a.frames["walk"][dir][0].get_size(), Vector2(16, 24))
	assert_eq(a.fps, 8.0)
	assert_eq(BakedRules.sprite_top_left(Vector2(100, 200), Vector2i(16, 24), 22), Vector2i(92, 178), "round(sx − 8), round(sy − 22)")


func test_deadzone_camera() -> void:
	var dz := Vector2(48, 28)
	assert_eq(World2Rules.deadzone_centre(Vector2(500, 300), Vector2(540, 320), dz), Vector2(500, 300), "inside: no move")
	assert_eq(World2Rules.deadzone_centre(Vector2(500, 300), Vector2(560, 300), dz), Vector2(512, 300))
	assert_eq(World2Rules.deadzone_centre(Vector2(500, 300), Vector2(400, 250), dz), Vector2(448, 278))


# --- movement -------------------------------------------------------------------------

func test_collision_slides_along_a_wall() -> void:
	var g: BakedRules.WalkGrid = _grid(["......", "......", "######"])
	var p: Vector2 = g.move_circle(Vector2(8, 5), Vector2(3, 3), 2.0)
	assert_almost_eq(p.y, 6.0, 0.6, "stopped by the wall below")
	assert_eq(p.x, 11.0, "but slid along it")
	# and on the real map: walking into the lake shore keeps him on land
	var at := Vector2(1402, 1506)
	for i: int in 200:
		at = grid.move_circle(at, Vector2(2, 0), 2.0)
		assert_true(grid.circle_free(at.x, at.y, 2.0))


func test_the_step_rule() -> void:
	var floors: Array = [[0, 7, 7], [0, 7, 7]]
	var open: BakedRules.WalkGrid = _grid(["...", "..."], floors, [[2, 2, 2], [2, 2, 2]])
	assert_false(open.step_ok(Vector2i(0, 0), Vector2i(1, 0)), "7 up on open ground: blocked")
	var stopped: Vector2 = open.move_circle(Vector2(2, 4), Vector2(3, 0), 1.0)
	assert_lt(stopped.x, 4.0, "the move into the higher cell is refused")
	var paved: BakedRules.WalkGrid = _grid(["...", "..."], floors, [[6, 6, 6], [6, 6, 6]])
	assert_true(paved.step_ok(Vector2i(0, 0), Vector2i(1, 0)), "7 up on paved: allowed")
	assert_gt(paved.move_circle(Vector2(2, 4), Vector2(3, 0), 1.0).x, 4.0)
	var mixed: BakedRules.WalkGrid = _grid(["...", "..."], floors, [[6, 2, 2], [6, 2, 2]])
	assert_false(mixed.step_ok(Vector2i(0, 0), Vector2i(1, 0)), "paved to open: the open limit")
	var marsh: BakedRules.WalkGrid = _grid(["...", "..."], floors, [[4, 2, 2], [4, 2, 2]])
	assert_true(marsh.step_ok(Vector2i(0, 0), Vector2i(1, 0)), "either cell marsh: the paved limit")
	var cliff: BakedRules.WalkGrid = _grid(["...", "..."], [[0, 11, 11], [0, 11, 11]], [[6, 6, 6], [6, 6, 6]])
	assert_false(cliff.step_ok(Vector2i(0, 0), Vector2i(1, 0)), "11 is too much even paved")
	assert_eq(w2["walk"]["stepUp"], 6.0)
	assert_eq(w2["walk"]["stepUpPaved"], 10.0)


func test_terrain_speeds() -> void:
	var at: Dictionary = {}
	for name: String in ["road", "open", "forest", "marsh", "bridge", "paved"]:
		var code: int = World2Rules.code_of(name)
		for r: int in range(0, grid.rows, 3):
			var found: bool = false
			for c: int in range(0, grid.cols, 3):
				if grid.terrain_cell(c, r) == code:
					at[name] = Vector2((c + 0.5) * 4.0, (r + 0.5) * 4.0)
					found = true
					break
			if found:
				break
		assert_true(at.has(name), name + " exists")
		assert_almost_eq(grid.speed_at(at[name].x, at[name].y), float(w2["terrain"][name]["speed"]), 1e-5, name)


func test_walking_speed_in_the_scene() -> void:
	var s: WorldScene = await _load({"world": {"spawn": "ashford_gate_east"}})
	var at := Vector2(s.hero.sim.x, s.hero.sim.y)
	var factor: float = s.grid.speed_at(at.x, at.y)
	Input.action_press("move_right")
	s._move_player(0.05)
	var moved: float = Vector2(s.hero.sim.x, s.hero.sim.y).distance_to(at)
	assert_almost_eq(moved, 56.0 * factor * 0.05, 0.01, "walkSpeed × terrain")
	assert_eq(s.row, "right")
	Input.action_press("run")
	at = Vector2(s.hero.sim.x, s.hero.sim.y)
	factor = s.grid.speed_at(at.x, at.y)
	s._move_player(0.05)
	assert_almost_eq(Vector2(s.hero.sim.x, s.hero.sim.y).distance_to(at), 56.0 * 1.6 * factor * 0.05, 0.01, "× runMult")


func test_a_star_prefers_the_road() -> void:
	# Two ways from the left to the right: straight through forest, or round by the road.
	var rows: Array[String] = [
		"..........",
		"..........",
		"..........",
		"..........",
	]
	var terr: Array = [
		[1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
		[3, 3, 3, 3, 3, 3, 3, 3, 3, 3],
		[3, 3, 3, 3, 3, 3, 3, 3, 3, 3],
		[3, 3, 3, 3, 3, 3, 3, 3, 3, 3],
	]
	var g: BakedRules.WalkGrid = _grid(rows, [], terr)
	var astar: AStarGrid2D = g.nav_grid(2.0)
	var cells: Array[Vector2i] = astar.get_id_path(Vector2i(0, 2), Vector2i(9, 2))
	var on_road: int = 0
	for c: Vector2i in cells:
		if c.y == 0:
			on_road += 1
	assert_gt(on_road, 5, "most of the way is on the road: %s" % [cells])
	var g2: BakedRules.WalkGrid = _grid(rows, [], [[3, 3, 3, 3, 3, 3, 3, 3, 3, 3], [3, 3, 3, 3, 3, 3, 3, 3, 3, 3], [3, 3, 3, 3, 3, 3, 3, 3, 3, 3], [3, 3, 3, 3, 3, 3, 3, 3, 3, 3]])
	var cells2: Array[Vector2i] = g2.nav_grid(2.0).get_id_path(Vector2i(0, 2), Vector2i(9, 2))
	var on_top: int = cells2.filter(func(c: Vector2i) -> bool: return c.y == 0).size()
	assert_eq(on_top, 0, "all forest: the straight way")


func test_a_star_keeps_the_step_rule() -> void:
	# A wall of high floor with one ramp: the path must use the ramp.
	var rows: Array[String] = [".....", ".....", ".....", "....."]
	var floors: Array = [[0, 20, 0, 0, 0], [0, 20, 0, 0, 0], [0, 4, 0, 0, 0], [0, 20, 0, 0, 0]]
	var g: BakedRules.WalkGrid = _grid(rows, floors, [[2, 2, 2, 2, 2], [2, 2, 2, 2, 2], [2, 2, 2, 2, 2], [2, 2, 2, 2, 2]])
	var p: PackedVector2Array = g.find_path(Vector2(2, 2), Vector2(14, 2), 1.0)
	assert_false(p.is_empty())
	var at := Vector2(2, 2)
	for q: Vector2 in p:
		assert_true(g.segment_free(at, q, 1.0), "leg %s → %s keeps the step rule" % [at, q])
		at = q


# --- regions, triggers ------------------------------------------------------------------

func test_regions() -> void:
	var regs: Array = w2["regions"]
	assert_eq(World2Rules.region_at(regs, 1402, 1506)["id"], "ashford")
	assert_eq(World2Rules.region_at(regs, 2466, 838)["id"], "morlaine")
	assert_eq(World2Rules.region_at(regs, 10, 10)["id"], "wilds", "the last region is the fallback")
	assert_eq(int(World2Rules.region_at(regs, 1402, 1506)["danger"]), 0)


func test_triggers_and_prompts() -> void:
	var locs: Array = w2["locations"]
	assert_eq(World2Rules.trigger_at(locs, 1410, 1726)["id"], "ashford")
	assert_eq(World2Rules.trigger_at(locs, 2466, 830)["id"], "morlaine")
	assert_true(World2Rules.trigger_at(locs, 10, 10).is_empty())
	assert_eq(WorldScene.prompt_text(World2Rules.location(w2, "ashford")), "Enter Ashford")
	assert_eq(WorldScene.prompt_text(World2Rules.location(w2, "fallen_shrine")), "Look around: The Fallen Shrine")
	assert_eq(WorldScene.prompt_text(World2Rules.location(w2, "stonebridge")), "", "a landmark has nothing to do")


func test_entering_places() -> void:
	var ash: Dictionary = World2Rules.location(w2, "ashford")
	for g: String in ["church", "east", "south"]:
		var p: Vector3 = _v3(w2["spawns"]["ashford_gate_" + g])
		assert_eq(WorldScene.enter_target(ash, p), {"scene": "ashford", "from": "world", "spawn": "gate_" + g}, g)
	assert_eq(WorldScene.enter_target(World2Rules.location(w2, "undercroft"), Vector3.ZERO), {"scene": "undercroft", "from": "world"})
	assert_eq(WorldScene.enter_target(World2Rules.location(w2, "morlaine"), Vector3.ZERO), {"manor": "E1", "from": "world"})


func test_panels() -> void:
	assert_eq(LocationPanel.actions_for(World2Rules.location(w2, "greenholt")), ["rest", "shop", "leave"] as Array[String])
	assert_eq(LocationPanel.actions_for(World2Rules.location(w2, "fallen_shrine")), ["leave"] as Array[String])
	var p := LocationPanel.new(World2Rules.location(w2, "greenholt"))
	add_child_autofree(p)
	var rested: Array = [false]
	p.rest_chosen.connect(func() -> void: rested[0] = true)
	p.choose("rest")
	assert_true(rested[0])


# --- encounters ---------------------------------------------------------------------------

func test_encounter_chance() -> void:
	var road: int = World2Rules.code_of("road")
	var marsh: int = World2Rules.code_of("marsh")
	assert_eq(World2Rules.encounter_chance(w2, 0, marsh), 0.0, "danger 0: never")
	assert_eq(World2Rules.encounter_chance(w2, 3, World2Rules.code_of("bridge")), 0.0, "bridges: never")
	assert_almost_eq(World2Rules.encounter_chance(w2, 2, road), 0.035 * 2 * 0.3, 1e-6)
	assert_almost_eq(World2Rules.encounter_chance(w2, 3, marsh), 0.035 * 3 * 2.0, 1e-6)
	assert_almost_eq(World2Rules.encounter_chance(w2, 3, marsh, 2.0), 0.035 * 3 * 2.0 * 2.0, 1e-6, "debug rate")


func test_roll_frequency_matches_the_formula() -> void:
	var chance: float = World2Rules.encounter_chance(w2, 2, World2Rules.code_of("forest"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var runs: int = 100
	var hits: int = 0
	var rolls: int = 0
	for run: int in runs:
		var clock := World2Rules.EncounterClock.new(48.0)
		var walked: float = 0.0
		while walked < 10000.0:
			var step: float = rng.randf_range(0.5, 2.0)
			walked += step
			var before: float = clock.walked
			if clock.advance(step, true, chance, rng):
				hits += 1
			if clock.walked < before + step - 0.0001:
				rolls += 1
	var expected_rolls: float = runs * 10000.0 / 48.0
	assert_almost_eq(float(rolls), expected_rolls, expected_rolls * 0.01, "one roll per 48 units")
	var expected: float = expected_rolls * chance
	gut.p("hits %d, expected %.1f (chance %.4f)" % [hits, expected, chance])
	assert_almost_eq(float(hits), expected, expected * 0.10)


func test_no_rolls_when_not_allowed() -> void:
	var clock := World2Rules.EncounterClock.new(48.0)
	var rng := RandomNumberGenerator.new()
	for i: int in 1000:
		assert_false(clock.advance(10.0, false, 1.0, rng))


func test_where_encounters_are_allowed() -> void:
	var s: WorldScene = await _load({"world": {"spawn": "ashford_gate_church"}})
	assert_gt(s.grace, 0.0, "a grace period after arriving")
	assert_false(s.encounters_allowed())
	s.grace = 0.0
	assert_false(s.encounters_allowed(), "inside Ashford's trigger")
	s.hero.sim = _v3([1600.0, 1100.0, 40.0])  # out on the lake road
	var found_bridge: Vector2 = Vector2.INF
	for r: int in grid.rows:
		for c: int in grid.cols:
			if grid.terrain_cell(c, r) == World2Rules.code_of("bridge") and World2Rules.trigger_at(w2["locations"], c * 4.0 + 2, r * 4.0 + 2).is_empty():
				found_bridge = Vector2(c * 4.0 + 2, r * 4.0 + 2)
				break
		if found_bridge != Vector2.INF:
			break
	s.hero.sim = Vector3(found_bridge.x, found_bridge.y, 0)
	assert_false(s.encounters_allowed(), "on a bridge")
	var wild: Vector3 = _v3([2302.0, 2380.0, 0.0])
	s.hero.sim = Vector3(wild.x, wild.y, 0)
	s.hero.sim = Vector3(grid.nearest_free(Vector2(wild.x, wild.y), 2.0).x, grid.nearest_free(Vector2(wild.x, wild.y), 2.0).y, 0)
	assert_true(World2Rules.trigger_at(w2["locations"], s.hero.sim.x, s.hero.sim.y).is_empty())
	assert_true(s.encounters_allowed(), "out in the wild")
	Debug.encounters_off = true
	assert_false(s.encounters_allowed(), "debug: encounters off")


func test_an_encounter_starts_a_battle_that_returns_here() -> void:
	var s: WorldScene = await _load({"world": {"spawn": "morlaine_gate"}})
	var t: Dictionary = s.encounter_target()
	var pools: Array = w2["encounters"]["pools"][str(s.danger())]
	assert_true(pools.has(t["battle"]["enemies"]), "a formation from the region's pool")
	assert_eq(t["battle"]["arena"], "graveyard")
	assert_eq(t["return"], s.return_target())
	var back: Array = t["return"]["world"]["pos"]
	assert_almost_eq(Vector3(back[0], back[1], back[2]), s.hero.sim, Vector3(0.01, 0.01, 0.01))
	assert_eq(Router.resolve(t)["kind"], "battle")


func test_two_hours_on_foot_autosave() -> void:
	SaveService.dir = "user://test_saves_w2"
	DirAccess.make_dir_recursive_absolute(SaveService.dir)
	var s: WorldScene = await _load({"world": {"spawn": "ashford_gate_east"}})
	Debug.encounters_off = true
	s.walked(640.0)
	assert_false(SaveService.has_save("autosave"), "not after one hour")
	s.walked(700.0)
	assert_true(SaveService.has_save("autosave"), "after two hours")
	DirAccess.remove_absolute(SaveService.slot_path("autosave"))
	SaveService.dir = "user://saves"


func test_formation_slots() -> void:
	assert_eq(World2Rules.formation_slots(["skeleton", "skeleton"]), {"E_front_1": "skeleton", "E_front_2": "skeleton"})
	assert_eq(World2Rules.formation_slots(["ghoul", "wraith"]), {"E_front_1": "ghoul", "E_back_1": "wraith"})
	assert_eq(World2Rules.formation_slots(["skeleton", "ghoul", "wraith"]).size(), 3)
	assert_eq(BattlePlace.enemy_names(["skeleton", "skeleton", "ghoul"]), "Skeleton & Ghoul")


# --- the scene, connections, saves --------------------------------------------------------------

func test_scene_spawns_and_location() -> void:
	var s: WorldScene = await _load({"world": {"spawn": "morlaine_gate"}})
	assert_almost_eq(Vector2(s.hero.sim.x, s.hero.sim.y), Vector2(2466, 838), Vector2(2.1, 2.1))
	assert_eq(s.region["id"], "morlaine")
	assert_eq(s.trigger["id"], "morlaine")
	assert_true(GameState.is_discovered("morlaine"), "standing in a trigger on arrival discovers it")
	assert_eq(GameState.location["kind"], "world")
	assert_eq(s.stage.stage_size, Vector2i(960, 540))
	var cam: Vector2 = s.camera.position
	assert_eq(cam, cam.round(), "whole pixels")
	assert_true(cam.x >= 0 and cam.y >= 0 and cam.x <= 3840 - 960 and cam.y <= 2160 - 540, "inside the map")


func test_router_targets() -> void:
	assert_eq(Router.resolve({"world": {"spawn": "ashford_gate_east"}})["kind"], "world2")
	assert_eq(Router.resolve({"world": "morlaine"})["target"]["world"], {"spawn": "morlaine_gate"}, "old node ids still resolve")
	assert_eq(Router.resolve({"scene": "world2"})["kind"], "world2")


func test_exits_onto_the_world_map() -> void:
	var under: Array = Data.scene_json("undercroft")["exits"].filter(func(e: Dictionary) -> bool: return e["to"] == "world")
	assert_eq(under.size(), 1)
	assert_eq(PlaceTargets.world_exit(under[0]), {"world": {"spawn": "undercroft_stairs"}})
	var e1: Array = PlaceholderRoom.exits_for("E1", LocationGraph.shared()).filter(func(e: Dictionary) -> bool: return e["to"] == "world")
	assert_eq(PlaceTargets.world_exit(e1[0]), {"world": {"spawn": "morlaine_gate"}})


func test_a_world_save_loads_at_the_same_position() -> void:
	var s: WorldScene = await _load({"world": {"pos": [1600.0, 1240.0, 40.0], "facing": "left"}})
	var at: Vector3 = s.hero.sim
	s._update_location()
	var d: Dictionary = GameState.to_dict()
	var text: String = JSON.stringify(d)
	assert_string_contains(text, "\"world\":{\"facing\":\"left\",\"pos\":[")
	GameState.reset()
	GameState.from_dict(JSON.parse_string(text))
	var t: Dictionary = PlaceTargets.from_location(GameState.location)
	assert_eq(t["world"]["facing"], "left")
	s.queue_free()
	_scene = null
	var s2: WorldScene = await _load(t)
	assert_almost_eq(s2.hero.sim, at, Vector3(0.02, 0.02, 0.02))
	assert_eq(s2.row, "left")


func test_old_world_saves_load_onto_the_new_map() -> void:
	assert_eq(PlaceTargets.from_location({"kind": "world", "world_node": "saint_jude"}), {"world": {"spawn": "undercroft_stairs"}})
	assert_eq(PlaceTargets.from_location({"kind": "world", "world_node": "greenholt"}), {"world": {"spawn": "ashford_gate_east"}})


func test_walking_advances_time_and_rest() -> void:
	var s: WorldScene = await _load({"world": {"spawn": "ashford_gate_east"}})
	GameState.time_hours = 22.0
	s.walked(640.0)
	assert_almost_eq(GameState.time_hours, 23.0, 0.001, "640 units ≈ 1 hour")
	s.rest()
	assert_almost_eq(GameState.time_hours, 6.0, 0.001)


func test_fast_travel_costs_time_and_arrives_beside_the_trigger() -> void:
	var s: WorldScene = await _load({"world": {"spawn": "ashford_gate_east"}})
	var l: Dictionary = World2Rules.location(w2, "greenholt")
	var goal: Vector2 = s.arrival_point(l)
	assert_true(s.grid.circle_free(goal.x, goal.y, s.body_radius))
	var c: Vector3 = _v3(l["trigger"]["center"])
	assert_lt(goal.distance_to(Vector2(c.x, c.y)), float(l["trigger"]["radius"]))
	var m := World2MapScreen.new(s)
	s.ui.add_child(m)
	var h: float = m.travel_hours(l)
	assert_gt(h, 1.0, "Greenholt is hours away on foot")
	assert_lt(h, 12.0)
	m.queue_free()


func test_the_map_screen() -> void:
	var s: WorldScene = await _load({"world": {"spawn": "ashford_gate_east"}})
	QuestLogic.activate(GameState, "q_ashen_vow")
	GameState.discover("ashford")
	GameState.discover("fishers_dock")
	var m := World2MapScreen.new(s)
	s.ui.add_child(m)
	await get_tree().process_frame
	assert_eq(m.banners.keys(), ["ashford", "fishers_dock"], "only discovered locations")
	assert_eq(m.objective_location()["id"], "morlaine")
	assert_between(m.route.size(), 30, 41, "about 40 points")
	assert_almost_eq(m.route[m.route.size() - 1].distance_to(World2Rules.project(_v3(World2Rules.location(w2, "morlaine")["trigger"]["center"]))), 0.0, 60.0)
	assert_eq(m.map_to_ui(Vector2(1920, 1080)), Vector2(960, 540), "the overview is the map at half size")
	m.close()
	assert_true(PauseMenu.rows_for(false, true).has("map"), "the pause menu offers the map here")
	assert_false(PauseMenu.rows_for(false).has("map"))
