extends GutTest
## Save and load round trips (one per place type) and atomic writes.

var _dir: String = "user://test_saves"


func before_each() -> void:
	SaveService.dir = _dir
	DirAccess.make_dir_recursive_absolute(_dir)
	GameState.reset()


func after_each() -> void:
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	SaveService.dir = "user://saves"
	GameState.reset()


func _round_trip(loc: Dictionary) -> Dictionary:
	GameState.location = loc
	GameState.set_flag("prologue_done")
	GameState.give_item("gate_key")
	GameState.time_hours = 1.5
	assert_eq(SaveService.save("2"), OK)
	GameState.reset()
	assert_true(SaveService.load("2"))
	assert_true(GameState.flag("prologue_done"))
	assert_true(GameState.has_item("gate_key"))
	assert_almost_eq(GameState.time_hours, 1.5, 0.0001)
	return GameState.location


func test_flat_round_trip() -> void:
	var l: Dictionary = _round_trip({"kind": "flat", "scene_id": "undercroft", "position": Vector2(120.5, 300)})
	assert_eq(l["scene_id"], "undercroft")
	assert_eq(l["position"], Vector2(120.5, 300))


func test_baked_round_trip() -> void:
	var l: Dictionary = _round_trip({"kind": "baked", "scene_id": "tavern", "position": Vector3(200.25, 96, 4)})
	assert_eq(l["position"], Vector3(200.25, 96, 4))


func test_world_round_trip() -> void:
	var l: Dictionary = _round_trip({"kind": "world", "world_node": "saint_jude"})
	assert_eq(l["world_node"], "saint_jude")


func test_manor_round_trip() -> void:
	var l: Dictionary = _round_trip({"kind": "manor", "manor_node": "G3"})
	assert_eq(l["manor_node"], "G3")


func test_slots_and_latest() -> void:
	assert_false(SaveService.has_any_save())
	assert_eq(SaveService.latest_slot(), "")
	SaveService.save("autosave")
	assert_true(SaveService.has_any_save())
	assert_eq(SaveService.latest_slot(), "autosave")
	assert_false(FileAccess.file_exists(SaveService.slot_path("autosave") + ".tmp"), "no .tmp left behind")


func test_version_is_checked() -> void:
	var d: Dictionary = GameState.to_dict()
	assert_eq(d["version"], 2)
	d["version"] = 99
	assert_false(GameState.from_dict(d))
