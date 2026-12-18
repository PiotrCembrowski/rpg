extends GutTest
## More fights near water (drowned prompt §3): the zone lookup, the chance multipliers, the
## pool shares, the bridge ambush and the safe places.

var sh: Dictionary
var w2: Dictionary
var grid: BakedRules.WalkGrid
var _scene: WorldScene = null


func before_all() -> void:
	sh = WorldScene.shared()
	w2 = sh["data"]
	grid = sh["grid"]


func after_each() -> void:
	if _scene != null:
		_scene.queue_free()
		_scene = null
	Debug.encounters_off = false
	Debug.encounter_rate = 1.0
	GameState.reset()


func _water(x: float, y: float) -> Dictionary:
	return World2Rules.water_at(w2, sh["near_water"], sh["near_water_kind"], x, y, grid.cell)


## The water under a map pixel of reference/water/near_water_zone_debug.png (×2: the reference
## is half size), through the game's own click-to-floor.
func _water_at_px(px: Vector2) -> Dictionary:
	var w: Vector3 = World2Rules.click_to_floor(grid, px, 40.0)
	return _water(w.x, w.y)


# --- zone lookup -----------------------------------------------------------------------

func test_zone_lookup_at_known_cells() -> void:
	var shore: Dictionary = _water_at_px(Vector2(2000, 600))   # red band west of the lake
	assert_eq(shore["kind"], "lake")
	assert_true(World2Rules.in_water_zone(w2, shore["near"]), "lake shore is in the zone (%d)" % shore["near"])
	var meadow: Dictionary = _water_at_px(Vector2(1560, 1520))  # the Greenholt clearing, no tint
	assert_false(World2Rules.in_water_zone(w2, meadow["near"]), "far meadow (%d)" % meadow["near"])
	var marsh: Dictionary = _water_at_px(Vector2(3000, 1800))
	assert_eq([marsh["near"], marsh["kind"]], [0, "marsh"], "marsh water is walkable and counts")
	# Stonebridge: a bridge cell over the lake's outflow.
	assert_eq(grid.terrain_at(1634, 1106), World2Rules.code_of("bridge"))
	var br: Dictionary = _water(1634, 1106)
	assert_true(World2Rules.in_water_zone(w2, br["near"]))
	assert_eq(_water(-50, 10)["near"], 255, "off the map: far from water")


# --- chance ------------------------------------------------------------------------------

func test_chance_multipliers_by_day_and_night() -> void:
	var wd: Dictionary = w2["encounters"]["water"]
	var open: int = World2Rules.code_of("open")
	var base: float = World2Rules.encounter_chance(w2, 2, open)
	assert_almost_eq(World2Rules.water_chance(w2, 2, open, false, false), base, 1e-9, "away from water: unchanged")
	assert_almost_eq(World2Rules.water_chance(w2, 2, open, false, true), base, 1e-9, "night alone does not multiply")
	assert_almost_eq(World2Rules.water_chance(w2, 2, open, true, false), base * float(wd["chanceMult"]), 1e-9)
	assert_almost_eq(World2Rules.water_chance(w2, 2, open, true, true),
		base * float(wd["chanceMult"]) * float(wd["nightMult"]), 1e-9)


func test_danger_zero_by_the_water_is_not_safe_at_night() -> void:
	var open: int = World2Rules.code_of("open")
	assert_eq(World2Rules.water_chance(w2, 0, open, true, false), 0.0, "by day the safe meadows stay safe")
	assert_eq(World2Rules.water_danger(w2, 0, true, true), 1)
	assert_gt(World2Rules.water_chance(w2, 0, open, true, true), 0.0)
	assert_eq(World2Rules.water_chance(w2, 0, open, false, true), 0.0, "away from water they are safe at night too")
	assert_eq(World2Rules.water_danger(w2, 3, true, true), 3)


# --- pools --------------------------------------------------------------------------------

func test_pool_choice_matches_the_shares_over_10000_rolls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for kind: String in ["lake", "river", "marsh"]:
		var share: float = float(w2["encounters"]["water"]["drownedShare"][kind])
		var n: int = 0
		for i: int in 10000:
			if World2Rules.water_pool_choice(w2, kind, rng.randf()) == "water":
				n += 1
		assert_almost_eq(n / 10000.0, share, 0.02, "%s share" % kind)


func test_water_formations_come_from_the_water_pools() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for dg: int in [0, 1, 2, 3, 5]:
		var form: Array = World2Rules.pick_formation(w2, true, dg, rng)
		assert_has(w2["encounters"]["water"]["pools"][str(clampi(dg, 1, 3))], form)


# --- bridge -------------------------------------------------------------------------------

func test_bridge_roll_fires_once_per_crossing() -> void:
	var d: Dictionary = w2.duplicate(true)
	d["encounters"]["water"]["bridgeAmbush"]["perCrossing"] = {"day": 1.0, "night": 1.0}
	var rng := RandomNumberGenerator.new()
	var bw := World2Rules.BridgeWatch.new()
	assert_false(bw.step(d, false, false, true, rng))
	assert_true(bw.step(d, true, false, true, rng), "first bridge step rolls")
	for i: int in 20:
		assert_false(bw.step(d, true, false, true, rng), "no second roll on the same crossing")
	assert_false(bw.step(d, false, false, true, rng))
	assert_true(bw.step(d, true, true, true, rng), "a new crossing rolls again")
	bw.step(d, false, false, true, rng)
	assert_false(bw.step(d, true, false, false, rng), "not where rolls are not allowed")
	assert_false(bw.step(d, true, false, true, rng), "and that crossing has had its roll")


func test_bridge_rate_by_day_and_night() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var per: Dictionary = w2["encounters"]["water"]["bridgeAmbush"]["perCrossing"]
	for night: bool in [false, true]:
		var hits: int = 0
		var bw := World2Rules.BridgeWatch.new()
		for i: int in 20000:
			if bw.step(w2, true, night, true, rng):
				hits += 1
			bw.step(w2, false, night, true, rng)
		assert_almost_eq(hits / 20000.0, float(per["night" if night else "day"]), 0.01)


# --- the scene ------------------------------------------------------------------------------

func _load(t: Dictionary) -> WorldScene:
	_scene = (load("res://scenes/world2/world_scene.tscn") as PackedScene).instantiate()
	add_child(_scene)
	await _scene.enter(t)
	return _scene


func test_safe_places_never_fire() -> void:
	await _load({"world": {"spawn": "ashford_gate_east"}})
	GameState.time_hours = 23.0
	Debug.encounter_rate = 50.0
	_scene.grace = 0.0
	# Inside a location trigger by the water, at night.
	var l: Dictionary = {}
	for loc: Dictionary in w2["locations"]:
		if str(loc["id"]) == "fishers_dock":
			l = loc
	var c: Array = l["trigger"]["center"]
	_scene.hero.sim = Vector3(float(c[0]), float(c[1]), float(c[2]))
	assert_false(_scene.encounters_allowed())
	for i: int in 300:
		_scene.walked(48.0)
	assert_false(_scene.encountering, "no fight inside a location")
	# Grace after a battle, and encounters off.
	_scene.hero.sim = Vector3(1604, 1524, 20)
	assert_true(World2Rules.in_water_zone(w2, _scene.water_here()["near"]))
	_scene.grace = 5.0
	for i: int in 100:
		_scene.walked(48.0)
	assert_false(_scene.encountering, "no fight in the grace time")
	_scene.grace = 0.0
	Debug.encounters_off = true
	for i: int in 100:
		_scene.walked(48.0)
	assert_false(_scene.encountering, "no fight with encounters off")


func test_encounter_by_the_lake_at_night_is_usually_drowned() -> void:
	await _load({"world": {"spawn": "ashford_gate_east"}})
	_scene.hero.sim = Vector3(1604, 1524, 20)
	var wa: Dictionary = _scene.water_here()
	var drowned: int = 0
	for i: int in 400:
		var t: Dictionary = _scene.encounter_target(wa, true, true)
		var b: Dictionary = t["battle"]
		if bool(b.get("drowned", false)):
			drowned += 1
			assert_eq(b["variant"]["id"], "riverbank_tint")
			assert_has(w2["encounters"]["water"]["pools"]["1"] + w2["encounters"]["water"]["pools"]["2"] + w2["encounters"]["water"]["pools"]["3"], b["enemies"])
	assert_almost_eq(drowned / 400.0, float(w2["encounters"]["water"]["drownedShare"]["lake"]), 0.08)
	var bridge: Dictionary = _scene.encounter_target(wa, true, false, true)["battle"]
	assert_true(bool(bridge["drowned"]) and bool(bridge["bridge"]), "a bridge ambush is always the Drowned")
