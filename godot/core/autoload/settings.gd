extends Node
## Autoload `Settings`: user options in user://settings.cfg.

signal changed

const PATH_DEFAULT: String = "user://settings.cfg"
const SCALES: Array[String] = ["auto", "2", "3", "4", "5", "6"]
const TEXT_SPEEDS: Array[String] = ["normal", "fast"]
## "Ambient motion" (for players sensitive to motion): full, reduced (half amplitude, no
## particles) or off (the static art).
const MOTIONS: Array[String] = ["full", "reduced", "off"]

var path: String = PATH_DEFAULT
var music: int = 7
var sfx: int = 7
var fullscreen: bool = false
var pixel_scale: String = "auto"
var text_speed: String = "normal"
var ambient_motion: String = "full"


func _ready() -> void:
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


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	music = clampi(int(cfg.get_value("audio", "music", music)), 0, 10)
	sfx = clampi(int(cfg.get_value("audio", "sfx", sfx)), 0, 10)
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	var s: String = str(cfg.get_value("video", "pixel_scale", pixel_scale))
	pixel_scale = s if s in SCALES else "auto"
	var t: String = str(cfg.get_value("game", "text_speed", text_speed))
	text_speed = t if t in TEXT_SPEEDS else "normal"
	var m: String = str(cfg.get_value("video", "ambient_motion", ambient_motion))
	ambient_motion = m if m in MOTIONS else "full"


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "pixel_scale", pixel_scale)
	cfg.set_value("game", "text_speed", text_speed)
	cfg.set_value("video", "ambient_motion", ambient_motion)
	return cfg.save(path)


## Changes one field, saves at once and applies it.
func set_value(field: String, value: Variant) -> void:
	match field:
		"music":
			music = clampi(int(value), 0, 10)
		"sfx":
			sfx = clampi(int(value), 0, 10)
		"fullscreen":
			fullscreen = bool(value)
		"pixel_scale":
			pixel_scale = str(value) if str(value) in SCALES else "auto"
		"text_speed":
			text_speed = str(value) if str(value) in TEXT_SPEEDS else "normal"
		"ambient_motion":
			ambient_motion = str(value) if str(value) in MOTIONS else "full"
	save_settings()
	apply()
	changed.emit()


func apply() -> void:
	_set_bus("Music", music)
	_set_bus("SFX", sfx)
	if DisplayServer.get_name() == "headless":
		return
	var want: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want and not (want == DisplayServer.WINDOW_MODE_WINDOWED and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED):
		DisplayServer.window_set_mode(want)


func _set_bus(bus: String, level: int) -> void:
	var idx: int = AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(level / 10.0))
	AudioServer.set_bus_mute(idx, level == 0)
