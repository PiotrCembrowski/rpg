extends GutTest
## M1: heroes data, menu navigation, has_save.


func test_heroes_load_without_magic() -> void:
	assert_eq(Data.hero_ids(), PackedStringArray(["aldric", "elira", "malachai", "garron"]))
	var a: HeroDef = HeroDef.get_def("aldric")
	assert_eq(a.name, "Aldric")
	assert_eq(a.faith, 7)
	assert_eq(a.feet_row, 60)
	assert_eq(a.title_pos, Vector2i(188, 112))
	assert_false("magic" in a, "no Magic attribute")
	assert_not_null(a.animations.frame("walk", "nw", 1.3), "every frame falls back to the idle frame")
	for h: Dictionary in Data.heroes():
		assert_false(h["stats"].has("magic"))


func test_title_draw_order() -> void:
	assert_eq(Data.doc("heroes")["titleScreen"]["drawOrder"], ["elira", "aldric", "malachai", "garron"])


func test_menu_wraps_and_skips_disabled() -> void:
	var on: Array[bool] = [true, false, true]
	assert_eq(MenuNav.step(0, 1, on), 2, "skips the disabled item")
	assert_eq(MenuNav.step(2, 1, on), 0, "wraps at the end")
	assert_eq(MenuNav.step(0, -1, on), 2, "wraps at the start")
	assert_eq(MenuNav.first([false, true, true] as Array[bool]), 1)
	assert_eq(MenuNav.step(0, 1, [false, false] as Array[bool]), -1)
	assert_eq(MenuNav.step(1, 1, [false, true] as Array[bool]), 1, "only one enabled: stays")


func test_has_save() -> void:
	SaveService.dir = "user://test_saves_m1"
	DirAccess.make_dir_recursive_absolute(SaveService.dir)
	assert_false(SaveService.has_any_save())
	SaveService.save("3")
	assert_true(SaveService.has_any_save())
	assert_eq(SaveService.latest_slot(), "3")
	DirAccess.remove_absolute(SaveService.slot_path("3"))
	SaveService.dir = "user://saves"


func test_direction_names() -> void:
	assert_eq(AnimationSet.direction_of(Vector2(1, 0)), "e")
	assert_eq(AnimationSet.direction_of(Vector2(0, -1)), "n")
	assert_eq(AnimationSet.direction_of(Vector2(-1, 1)), "sw")
