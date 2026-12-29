extends GutTest

var graphics: String
var motion: String
var capture: bool


func before_each() -> void:
	graphics = Settings.graphics
	motion = Settings.ambient_motion
	capture = Fx.capture_mode


func after_each() -> void:
	Settings.graphics = graphics
	Settings.ambient_motion = motion
	Fx.capture_mode = capture
	Settings.changed.emit()


func test_painted_cast_and_atlas_regions() -> void:
	for role: String in Paint.ROLES + Paint.PEOPLE:
		for tex: AtlasTexture in [Paint.figure(role), Paint.portrait(role)]:
			assert_true(Rect2(Vector2.ZERO,tex.atlas.get_size()).encloses(tex.region),role)
	for key: String in Campaign.FIGHTS:
		var fight: Dictionary = Campaign.FIGHTS[key]
		assert_not_null(Paint.arena(fight.arena),key)
		for enemy: String in fight.party:
			assert_not_null(Paint.figure(enemy),enemy)
	for id: String in Paint.GOODS:
		assert_not_null(Paint.icon(id),id)
	for name: String in ["title","chapel","square","manor_foyer","manor_chapel","manor_library",
			"manor_bedroom","manor_dining","manor_ballroom","undercroft","walk","walls","stone"]:
		assert_true(ResourceLoader.exists("res://assets/paint/%s.png" % name),name)


func test_live_quality_toggle_preserves_input_transform() -> void:
	Fx.capture_mode = false
	Settings.graphics = "high"
	Settings.ambient_motion = "full"
	var stage := PixelStage.new()
	add_child_autofree(stage)
	stage.illuminate("graveyard",true)
	var point := Vector2(231.5,118.75)
	var before := stage.stage_to_ui(point)
	assert_true(stage.weather.visible)
	assert_true(stage.grade.get_shader_parameter("enhanced"))
	Settings.graphics = "low"
	Settings.changed.emit()
	assert_false(stage.weather.visible)
	assert_false(stage.grade.get_shader_parameter("enhanced"))
	assert_eq(stage.viewport.size,stage.stage_size)
	assert_eq(stage.stage_to_ui(point),before)
	assert_true(stage.ui_to_stage(before).is_equal_approx(point))
	Settings.graphics = "high"
	Settings.ambient_motion = "off"
	Settings.changed.emit()
	assert_false(stage.weather.visible)
	assert_false(stage.is_processing())


func test_capture_and_material_instances_are_isolated() -> void:
	Fx.capture_mode = true
	var chapel := PixelStage.new()
	var lake := PixelStage.new()
	add_child_autofree(chapel)
	add_child_autofree(lake)
	chapel.illuminate("chapel")
	lake.illuminate("lakeshore")
	assert_ne(shore_fog(lake),shore_fog(chapel))
	assert_false(shore_fog(lake) == 0.0)
	assert_false(lake.weather.visible)
	assert_false(lake.is_processing())


func shore_fog(stage: PixelStage) -> float:
	return stage.grade.get_shader_parameter("fog")


func test_graphics_persists_in_video_section() -> void:
	var original := Settings.path
	Settings.path = "user://visual_test.cfg"
	Settings.graphics = "low"
	assert_eq(Settings.save_settings(),OK)
	Settings.graphics = "high"
	Settings.load_settings()
	assert_eq(Settings.graphics,"low")
	Settings._assign("graphics","unknown")
	assert_eq(Settings.graphics,"high")
	DirAccess.remove_absolute(Settings.path)
	Settings.path = original


func test_shared_theme_uses_the_imported_font() -> void:
	var label := Label.new()
	add_child_autofree(label)
	assert_eq(label.get_theme_font("font"),Palette.regular())
