extends GutTest
## M0: data loading through FileAccess, integer scaling, settings, saves.


func test_scenes_json_loads_through_fileaccess() -> void:
	var d: Variant = JsonIO.read("res://data/scenes.json")
	assert_true(d is Dictionary, "scenes.json parses")
	assert_true((d as Dictionary).has("scenes"))


func test_every_data_file_validates() -> void:
	Data.load_all()
	assert_eq(Data.errors.size(), 0, "\n".join(Data.errors))


func test_integer_scale_lands_on_whole_pixels() -> void:
	var sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080),
		Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(3440, 1440)]
	var expect: Dictionary = {1280: 2, 1366: 2, 1920: 3, 2560: 4, 3840: 6, 3440: 4}
	for phys: Vector2i in sizes:
		var l: Dictionary = PixelScale.layout(phys, Vector2i(640, 360), 1000)
		assert_eq(l["scale"], expect[phys.x], "scale at %s" % phys)
		var xf: Transform2D = PixelScale.canvas_transform(phys)
		var r: Rect2 = PixelScale.canvas_rect(phys, Vector2i(640, 360), 1000, xf)
		var p0: Vector2 = xf * r.position
		var p1: Vector2 = xf * r.end
		for v: float in [p0.x, p0.y, p1.x, p1.y]:
			assert_almost_eq(v, roundf(v), 0.001, "whole physical pixel at %s" % phys)
		assert_eq(Vector2i((p1 - p0).round()), Vector2i(640, 360) * int(l["scale"]))
		# the title stage too
		var t: Dictionary = PixelScale.layout(phys, Vector2i(320, 180), 1000)
		assert_eq(t["scale"], int(floor(minf(phys.x / 320.0, phys.y / 180.0))))


func test_scale_respects_setting_and_fits_small_windows() -> void:
	assert_eq(PixelScale.layout(Vector2i(1920, 1080), Vector2i(640, 360), 2)["scale"], 2)
	var fit: Dictionary = PixelScale.layout(Vector2i(1280, 720), Vector2i(1920, 1080), 1000)
	assert_true(fit["fit"])
	assert_eq(fit["phys_size"], Vector2i(1280, 720))
	assert_eq(PixelScale.layout(Vector2i(1920, 1080), Vector2i(1920, 1080), 1000)["scale"], 1)
	assert_eq(PixelScale.layout(Vector2i(3840, 2160), Vector2i(1920, 1080), 1000)["scale"], 2)


func test_settings_persist() -> void:
	var path: String = "user://test_settings.cfg"
	Settings.path = path
	Settings.set_value("music", 3)
	Settings.set_value("pixel_scale", "4")
	Settings.set_value("text_speed", "fast")
	Settings.music = 9
	Settings.load_settings()
	assert_eq(Settings.music, 3)
	assert_eq(Settings.max_scale, 4)
	assert_eq(Settings.text_speed, "fast")
	Settings.set_value("pixel_scale", "auto")
	Settings.path = Settings.PATH_DEFAULT
	DirAccess.remove_absolute(path)


func test_time_of_day() -> void:
	assert_eq(TimeOfDay.phase(6.0), "day")
	assert_eq(TimeOfDay.phase(17.99), "day")
	assert_eq(TimeOfDay.phase(18.0), "dusk")
	assert_eq(TimeOfDay.phase(20.0), "night")
	assert_eq(TimeOfDay.phase(0.5), "midnight")
	assert_true(TimeOfDay.at_or_after(1.0, "dusk"))
	assert_false(TimeOfDay.at_or_after(12.0, "dusk"))
	assert_eq(TimeOfDay.clock_text(1.0 + 40.0 / 60.0), "01:40")
	assert_eq(TimeOfDay.duration_text(2.25), "2 h 15 min")


func test_boot_args() -> void:
	var a: Dictionary = load("res://scenes/boot/boot.gd").parse_args(PackedStringArray(["--capture=title", "--place={\"title\":true}"]))
	assert_eq(a["capture"], "title")
	assert_eq(a["place"], "{\"title\":true}")
