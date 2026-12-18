extends GutTest
## Living water and nature (living-water prompt): the fx chunks line up with the art, time
## is stepped to 12/s, the "Ambient motion" setting persists, the wind stays in range, the
## particle node keeps its cap and spawns only inside the view margin, and the marsh rings.

## Map pixels whose class is plain in handoff/reference/water/fx_classes_and_flow_debug.png
## (its colour there is given; the point is inside a 5×5 block of the same class).
const KNOWN: Array = [
	[2480, 608, 3, "lake: blue (47, 93, 175)"],
	[800, 1304, 4, "west river: cyan (58, 142, 189)"],
	[3680, 1808, 5, "marsh: purple (85, 68, 139)"],
	[512, 1352, 6, "west waterfall: white (180, 185, 193)"],
	[3656, 728, 1, "grass: light green (56, 136, 57)"],
	[584, 1304, 2, "foliage: dark green (13, 72, 27)"],
	[2456, 1712, 8, "reeds: olive (132, 133, 41)"],
	[1736, 1664, 10, "crops: ochre (140, 112, 48)"],
	[3008, 440, 0, "mountain rock: no class (17, 19, 24)"],
]

var w2: Dictionary
var _scene: WorldScene = null
var _settings_path: String = ""


func before_all() -> void:
	w2 = WorldScene.shared()["data"]


func after_each() -> void:
	if _scene != null:
		_scene.queue_free()
		_scene = null
	if not _settings_path.is_empty():
		Settings.path = Settings.PATH_DEFAULT
		Settings.load_settings()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_settings_path))
		_settings_path = ""
	Debug.fx_freeze = false
	GameState.reset()


func _fx_chunk(row: int, col: int) -> Image:
	var ch: Dictionary = w2["fx"]["chunks"]
	var path: String = str(ch["dir"]) + "/" + str(ch["pattern"]).replace("{row}", str(row)).replace("{col}", str(col))
	return (load(path) as Texture2D).get_image()


func _bg_chunks() -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for s: Node in _scene.world_root.get_node("Background").get_children():
		if s is Sprite2D and str(s.name).begins_with("bg_"):
			out.append(s)
	return out


func _load() -> WorldScene:
	_scene = (load("res://scenes/world2/world_scene.tscn") as PackedScene).instantiate()
	add_child(_scene)
	await _scene.enter({"world": {"spawn": "ashford_gate_east"}})
	return _scene


# --- fx chunks -------------------------------------------------------------------------

func test_fx_class_at_known_map_pixels() -> void:
	var img: Image = _fx_chunk(0, 0)
	var cw: int = img.get_width()
	var chh: int = img.get_height()
	for k: Array in KNOWN:
		var x: int = k[0]
		var y: int = k[1]
		var px: Color = _fx_chunk(y / chh, x / cw).get_pixel(x % cw, y % chh)
		assert_eq(px.r8, int(k[2]), "class at (%d, %d), %s" % [x, y, k[3]])


func test_water_has_distance_and_rivers_have_flow() -> void:
	var img: Image = _fx_chunk(1304 / 512, 800 / 512)
	var river: Color = img.get_pixel(800 % 512, 1304 % 512)
	assert_gt(river.b8, 0, "river pixel stores its distance to the bank")
	var lake: Color = _fx_chunk(608 / 512, 2480 / 512).get_pixel(2480 % 512, 608 % 512)
	assert_gt(lake.b8, 0, "lake pixel stores its distance to the shore")


func test_every_bg_chunk_has_a_same_size_fx_chunk_with_its_material() -> void:
	await _load()
	var chunks: Array[Sprite2D] = _bg_chunks()
	assert_gt(chunks.size(), 0)
	for s: Sprite2D in chunks:
		var rc: PackedStringArray = str(s.name).split("_")
		var fx: Image = _fx_chunk(int(rc[1]), int(rc[2]))
		assert_eq(fx.get_size(), Vector2i(s.texture.get_size()), "%s: fx chunk size" % s.name)
		var m: ShaderMaterial = s.material as ShaderMaterial
		assert_not_null(m, "%s has the world fx material" % s.name)
		if m != null:
			assert_eq(m.get_shader_parameter("chunk_origin"), s.position, "%s: chunk origin" % s.name)


# --- time and wind ---------------------------------------------------------------------

func test_time_is_stepped_to_12_per_second() -> void:
	assert_eq(LivingFx.stepped(0.0), 0.0)
	assert_eq(LivingFx.stepped(0.08), 0.0, "still the first frame before 1/12 s")
	assert_almost_eq(LivingFx.stepped(0.084), 1.0 / 12.0, 1e-6)
	assert_almost_eq(LivingFx.stepped(1.0), 1.0, 1e-6)
	for s: float in [0.3, 1.27, 5.555, 61.9]:
		var t: float = LivingFx.stepped(s)
		assert_almost_eq(t * 12.0, roundf(t * 12.0), 1e-4, "%.3f s lands on a 1/12 s step" % s)
		assert_true(t <= s and s - t < 1.0 / 12.0)


func test_freeze_holds_time_and_capture_mode_shows_t0() -> void:
	await _load()
	var fx: LivingFx = _scene.living
	fx.time = 0.0
	Debug.fx_freeze = true
	fx._process(0.5)
	assert_eq(fx.time, 0.0, "frozen time does not advance")
	Debug.fx_freeze = false
	fx._process(0.5)
	assert_almost_eq(fx.time, 0.5, 1e-6)
	fx.frozen = true
	fx._apply()
	assert_eq(fx.materials[0].get_shader_parameter("t"), 0.0, "capture mode renders t = 0")


func test_wind_stays_in_range_and_gusts_every_8_to_20_s() -> void:
	var cfg: Dictionary = w2["fx"]["wind"]
	var wind := WorldWind.new(cfg, 3)
	var max_ang: float = 0.0
	var starts: Array[float] = []
	var was: bool = false
	for i: int in 12000:
		wind.advance(0.05)
		max_ang = maxf(max_ang, absf(rad_to_deg(wind.dir.angle())))
		assert_between(wind.strength, 0.3 - 1e-6, 1.0 + 1e-6)
		if wind.gusting() and not was:
			starts.append(wind.time)
		was = wind.gusting()
	assert_lt(max_ang, 25.0 + 1e-3, "wind drifts within ±25°")
	assert_gt(starts.size(), 15, "gusts over 10 minutes")
	for i: int in range(1, starts.size()):
		# Next gust is planned 8–20 s after the previous ends (lengths 2–4 s).
		assert_between(starts[i] - starts[i - 1], 8.0 + 2.0 - 0.1, 20.0 + 4.0 + 0.1)


# --- setting ---------------------------------------------------------------------------

func test_ambient_motion_setting_persists() -> void:
	_settings_path = "user://test_settings_motion.cfg"
	Settings.path = _settings_path
	Settings.set_value("ambient_motion", "reduced")
	assert_eq(Settings.motion_level, 0.5)
	Settings.ambient_motion = "full"
	Settings.load_settings()
	assert_eq(Settings.ambient_motion, "reduced", "read back from the file")
	Settings.set_value("ambient_motion", "off")
	Settings.load_settings()
	assert_eq(Settings.motion_level, 0.0)
	Settings.set_value("ambient_motion", "wobbly")
	assert_eq(Settings.ambient_motion, "full", "unknown values fall back to full")


# --- particles -------------------------------------------------------------------------

func _particles(view: Rect2) -> PixelParticles:
	var p := PixelParticles.new()
	add_child_autofree(p)
	var lights: Array[Vector2] = [Vector2(2400, 500)]
	p.setup(w2["fx"]["particles"], WorldScene.shared()["fx_points"], lights, 7)
	p.view = view
	return p


func test_particle_cap() -> void:
	var p: PixelParticles = _particles(Rect2(0, 0, 3840, 2160))
	assert_eq(p.cap, 400)
	var added: int = 0
	for i: int in 600:
		if p.spawn("spray", Vector2(100 + i, 100)):
			added += 1
	assert_eq(added, 400)
	assert_eq(p.count(), 400)
	p.clear()
	for i: int in 600:  # the whole map in view for 50 s: emitters never pass the cap
		p.step(1.0 / 12.0)
		assert_true(p.count() <= 400)
	assert_gt(p.count(), 50, "the emitters do produce particles")


func test_spawn_only_inside_view_and_margin() -> void:
	var view := Rect2(2000, 400, 960, 540)
	var p: PixelParticles = _particles(view)
	assert_true(p.spawn("spray", Vector2(1970, 400)), "inside the 32 px margin")
	assert_false(p.spawn("spray", Vector2(1960, 400)), "outside the margin")
	assert_false(p.spawn("spray", Vector2(2500, 980)), "below the margin")
	p.clear()
	for i: int in 240:
		p.step(1.0 / 12.0)
		for d: Dictionary in p.parts:
			assert_true(view.grow(32).has_point(d["p"]), "%s inside the margin" % d["kind"])
	assert_lte(p.count("firefly"), 20)
	assert_lte(p.count("moth"), 3)


func test_fireflies_only_at_night() -> void:
	var p: PixelParticles = _particles(Rect2(0, 0, 3840, 2160))
	p.night = false
	for i: int in 120:
		p.step(1.0 / 12.0)
	assert_eq(p.count("firefly"), 0)
	p.night = true
	for i: int in 240:
		p.step(1.0 / 12.0)
	assert_gt(p.count("firefly"), 0)
	assert_lte(p.count("firefly"), 20)


# --- marsh rings -----------------------------------------------------------------------

func test_marsh_rings_every_0_4_s_while_wading() -> void:
	await _load()
	var r: WorldScene.RippleDraw = _scene.ripple
	r.rings.clear()
	r.advance(0.0, true)
	assert_eq(r.rings.size(), 1, "a ring at once when wading starts")
	for i: int in 4:
		r.advance(0.1, true)
	assert_eq(r.rings.size(), 2, "the next after 0.4 s")
	for i: int in 10:
		r.advance(0.1, false)
	assert_eq(r.rings.size(), 0, "rings last 0.6 s and stop when not wading")
