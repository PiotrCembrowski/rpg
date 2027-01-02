extends Node
## Autoload `Settings`: the one settings store, user://settings.cfg (ConfigFile). Defaults come
## from sidebar.json settingsDefaults; every change is saved and applied at once (set_value).
## Store version 2 (the sidebar): volumes 0–100 on Master / Music / SFX / Ambience, window mode,
## brightness, screen shake, battle animations, danger warnings, language. A version-1 file
## (music / sfx 0–10, fullscreen) is read and converted.

signal changed

const PATH_DEFAULT: String = "user://settings.cfg"
const STORE_VERSION: int = 2
const MAX_FIXED_SCALE: int = 8
const BUSES: Array[String] = ["Master", "Music", "SFX", "Ambience"]
const WINDOW_MODES: Array[String] = ["fullscreen", "windowed", "borderless"]
const TEXT_SPEEDS: Array[String] = ["slow", "normal", "fast"]
## The dialogue typewriter speed per setting (the one place it is set).
const TEXT_SPEED_MULT: Dictionary[String, float] = {"slow": 0.5, "normal": 1.0, "fast": 2.0}
const BATTLE_ANIMS: Array[String] = ["full", "fast"]
## Battle timelines run this much faster with Battle animations = Fast.
const BATTLE_FAST_MULT: float = 1.6
const GRAPHICS: Array[String] = ["high", "medium", "low"]
## "Ambient motion" (for players sensitive to motion): full, reduced (half amplitude, no
## particles) or off (the static art). One key, shared with the living-water work.
const MOTIONS: Array[String] = ["full", "reduced", "off"]
const LANGUAGES: Array[String] = ["en"]  # TODO(design): more languages once text.json has them
## Brightness 0..100 maps to −25 % .. +25 % on the game view (never the UI).
const BRIGHTNESS_RANGE: float = 0.25

var path: String = PATH_DEFAULT
var master: int = 80
var music: int = 70
var sfx: int = 80
var ambience: int = 60
var window_mode: String = "fullscreen"
var pixel_scale: String = "auto"
var graphics := "high"
var ambient_motion: String = "full"
var screen_shake: bool = true
var damage_flashes := true
var impact_pauses := true
var blood_intensity := 75
var brightness: int = 50
var text_speed: String = "normal"
var battle_animations: String = "full"
var danger_warnings: bool = true
var language: String = "en"


func _ready() -> void:
	reset_to_defaults(false)
	load_settings()
	apply()


## The shader's motion_level: 1 full, 0.5 reduced, 0 off.
var motion_level: float:
	get:
		return {"full": 1.0, "reduced": 0.5, "off": 0.0}.get(ambient_motion, 1.0)


## The largest integer scale a pixel stage may use (auto = unlimited).
var max_scale: int:
	get:
		return 1000 if pixel_scale == "auto" else int(pixel_scale)


## Compatibility: the old Options menu and saves spoke of a fullscreen flag.
var fullscreen: bool:
	get:
		return window_mode == "fullscreen"


func text_speed_mult() -> float:
	return TEXT_SPEED_MULT.get(text_speed, 1.0)


func battle_speed_mult() -> float:
	return BATTLE_FAST_MULT if battle_animations == "fast" else 1.0


## Brightness as a multiplier for the game view: 0 → 0.75, 50 → 1, 100 → 1.25.
func brightness_mult() -> float:
	return 1.0 + (brightness - 50) / 50.0 * BRIGHTNESS_RANGE


## sidebar.json settingsDefaults (falls back to the field initialisers if absent).
static func defaults() -> Dictionary:
	var d: Dictionary = {}
	if Engine.get_main_loop() != null and (Engine.get_main_loop() as SceneTree).root.has_node("Data"):
		d = (Engine.get_main_loop() as SceneTree).root.get_node("Data").doc("sidebar").get("settingsDefaults", {})
	var a: Dictionary = d.get("audio", {})
	var v: Dictionary = d.get("display", {})
	var g: Dictionary = d.get("gameplay", {})
	return {
		"master": int(a.get("master", 80)), "music": int(a.get("music", 70)),
		"sfx": int(a.get("sfx", 80)), "ambience": int(a.get("ambience", 60)),
		"window_mode": str(v.get("windowMode", "fullscreen")), "pixel_scale": str(v.get("pixelScale", "auto")),
		"damage_flashes": true, "impact_pauses": true, "blood_intensity": 75,
		"graphics": "high", "ambient_motion": str(v.get("ambientMotion", "full")), "screen_shake": bool(v.get("screenShake", true)),
		"brightness": int(v.get("brightness", 50)),
		"text_speed": str(g.get("textSpeed", "normal")), "battle_animations": str(g.get("battleAnimations", "full")),
		"danger_warnings": bool(g.get("dangerWarnings", true)), "language": str(g.get("language", "en")),
	}


## Every setting back to its default; Controls are not settings here, so they are untouched.
func reset_to_defaults(save_now: bool = true) -> void:
	var d: Dictionary = defaults()
	for k: String in d:
		_assign(k, d[k])
	if save_now:
		save_settings()
		apply()
		changed.emit()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	var ver: int = int(cfg.get_value("meta", "version", 1))
	if ver < 2:
		# Version 1: music / sfx 0–10, a fullscreen flag.
		if cfg.has_section_key("audio", "music"):
			_assign("music", int(cfg.get_value("audio", "music", 7)) * 10)
		if cfg.has_section_key("audio", "sfx"):
			_assign("sfx", int(cfg.get_value("audio", "sfx", 7)) * 10)
		if cfg.has_section_key("video", "fullscreen"):
			_assign("window_mode", "fullscreen" if bool(cfg.get_value("video", "fullscreen")) else "windowed")
		for k: String in ["pixel_scale", "ambient_motion"]:
			if cfg.has_section_key("video", k):
				_assign(k, cfg.get_value("video", k))
		if cfg.has_section_key("game", "text_speed"):
			_assign("text_speed", cfg.get_value("game", "text_speed"))
		return
	for k: String in ["master", "music", "sfx", "ambience"]:
		if cfg.has_section_key("audio", k):
			_assign(k, cfg.get_value("audio", k))
	for k: String in ["window_mode", "pixel_scale", "ambient_motion", "screen_shake", "brightness", "graphics", "damage_flashes", "impact_pauses", "blood_intensity"]:
		if cfg.has_section_key("video", k):
			_assign(k, cfg.get_value("video", k))
	for k: String in ["text_speed", "battle_animations", "danger_warnings", "language"]:
		if cfg.has_section_key("game", k):
			_assign(k, cfg.get_value("game", k))


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", STORE_VERSION)
	for k: String in ["master", "music", "sfx", "ambience"]:
		cfg.set_value("audio", k, get(k))
	for k: String in ["window_mode", "pixel_scale", "ambient_motion", "screen_shake", "brightness", "graphics", "damage_flashes", "impact_pauses", "blood_intensity"]:
		cfg.set_value("video", k, get(k))
	for k: String in ["text_speed", "battle_animations", "danger_warnings", "language"]:
		cfg.set_value("game", k, get(k))
	return cfg.save(path)


## Changes one field, saves at once and applies it.
func set_value(field: String, value: Variant) -> void:
	if field == "fullscreen":  # the old Options menu
		field = "window_mode"
		value = "fullscreen" if bool(value) else "windowed"
	_assign(field, value)
	save_settings()
	apply()
	changed.emit()


## Validated assignment: out-of-range values fall back to the default.
func _assign(field: String, value: Variant) -> void:
	var d: Dictionary = defaults()
	match field:
		"master", "music", "sfx", "ambience", "brightness", "blood_intensity":
			set(field, clampi(int(value), 0, 100))
		"window_mode":
			window_mode = str(value) if str(value) in WINDOW_MODES else str(d["window_mode"])
		"pixel_scale":
			var s: String = str(value)
			pixel_scale = s if s == "auto" or (s.is_valid_int() and int(s) >= 1 and int(s) <= MAX_FIXED_SCALE) else "auto"
		"graphics":
			graphics = str(value) if str(value) in GRAPHICS else "high"
		"ambient_motion":
			ambient_motion = str(value) if str(value) in MOTIONS else "full"
		"damage_flashes", "impact_pauses":
			set(field, bool(value))
		"screen_shake":
			screen_shake = bool(value)
		"text_speed":
			text_speed = str(value) if str(value) in TEXT_SPEEDS else "normal"
		"battle_animations":
			battle_animations = str(value) if str(value) in BATTLE_ANIMS else "full"
		"danger_warnings":
			danger_warnings = bool(value)
		"language":
			language = str(value) if str(value) in LANGUAGES else "en"


func volume(bus: String) -> int:
	return int(get({"Master": "master", "Music": "music", "SFX": "sfx", "Ambience": "ambience"}[bus]))


## The Music, SFX and Ambience buses (sent to Master), made if missing.
static func ensure_buses() -> void:
	for bus: String in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master")


## The largest fixed scale that fits a stage of `stage` pixels in the window (at least 1).
static func largest_fit(stage: Vector2i = Vector2i(640, 360)) -> int:
	var win: Vector2i = DisplayServer.window_get_size() if DisplayServer.get_name() != "headless" else Vector2i(1920, 1080)
	return clampi(mini(win.x / stage.x, win.y / stage.y), 1, MAX_FIXED_SCALE)


func apply() -> void:
	ensure_buses()
	for bus: String in BUSES:
		var idx: int = AudioServer.get_bus_index(bus)
		var v: int = volume(bus)
		AudioServer.set_bus_volume_db(idx, linear_to_db(v / 100.0) if v > 0 else -80.0)
		AudioServer.set_bus_mute(idx, v == 0)
	TranslationServer.set_locale(language)
	if DisplayServer.get_name() == "headless" or "--resolution" in OS.get_cmdline_args():
		return  # an explicit --resolution (dev runs, captures) wins over the stored window mode
	var want: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
	var borderless: bool = false
	match window_mode:
		"fullscreen":
			want = DisplayServer.WINDOW_MODE_FULLSCREEN
		"borderless":
			want = DisplayServer.WINDOW_MODE_WINDOWED
			borderless = true
	var cur: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if cur != want and not (want == DisplayServer.WINDOW_MODE_WINDOWED and cur == DisplayServer.WINDOW_MODE_MAXIMIZED):
		DisplayServer.window_set_mode(want)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, borderless)
