class_name LivingFx
extends Node
## Living background (living-water prompt §2–3): gives every background chunk Sprite2D a
## world_fx.gdshader material with its matching fx chunk, and drives the shared uniforms each
## frame: stepped time (12 steps a second), the wind, the "Ambient motion" level and the F1
## toggles. Reusable: a scene passes its background node and its fx config
## ({chunks: {dir, pattern}, stepsPerSecond, moonPath, wind}); towns can do the same later.
## Capture mode freezes it at t = 0.

const SHADER: Shader = preload("res://shaders/world_fx.gdshader")

var cfg: Dictionary
var materials: Array[ShaderMaterial] = []
var wind: WorldWind
var time: float = 0.0
var steps: float = 12.0
var frozen: bool = false
## Forced motion level (-1 = follow Settings): art-only captures use 0.
var motion_override: float = -1.0


## Wraps every Sprite2D under `bg` whose name is bg_<row>_<col>.
func setup(bg: Node, p_cfg: Dictionary, painting: Texture2D = null) -> void:
	cfg = p_cfg
	steps = float(cfg.get("stepsPerSecond", 12))
	wind = WorldWind.new(cfg.get("wind", {}))
	frozen = Fx.capture_mode
	var ch: Dictionary = cfg["chunks"]
	var moon: Array = cfg.get("moonPath", [0, 0])
	for s: Node in bg.get_children():
		if not (s is Sprite2D) or not str(s.name).begins_with("bg_"):
			continue
		var rc: PackedStringArray = str(s.name).split("_")
		var path: String = str(ch["dir"]) + "/" + str(ch["pattern"]).replace("{row}", rc[1]).replace("{col}", rc[2])
		var m := ShaderMaterial.new()
		m.shader = KingdomChart.LAND if painting else SHADER
		if painting:
			m.set_shader_parameter("kingdom", painting)
			m.set_shader_parameter("survey", KingdomChart.registration())
			m.set_shader_parameter("extent", (s as Sprite2D).texture.get_size())
		else:
			m.set_shader_parameter("art_tex", (s as Sprite2D).texture)
			m.set_shader_parameter("moon_path", Vector2(float(moon[0]), float(moon[1])))
		m.set_shader_parameter("fx_tex", load(path))
		m.set_shader_parameter("chunk_origin", (s as Sprite2D).position)
		(s as Sprite2D).material = m
		materials.append(m)
	_apply()


## t = floor(time × steps) / steps: the water and grass move like hand-animated frames.
static func stepped(seconds: float, per_second: float = 12.0) -> float:
	return floorf(seconds * per_second) / per_second


func motion_level() -> float:
	return motion_override if motion_override >= 0.0 else Settings.motion_level


func _process(delta: float) -> void:
	if not frozen and not Debug.fx_freeze:
		time += delta
		wind.advance(delta)
	_apply()


func _apply() -> void:
	var t: float = 0.0 if frozen else stepped(time, steps)
	var lvl: float = motion_level()
	for m: ShaderMaterial in materials:
		if m.shader == KingdomChart.LAND:
			m.set_shader_parameter("rich", Settings.graphics == "high")
			m.set_shader_parameter("daylight", clampf(1.0 - absf(GameState.time_hours - 12) / 7.0, 0, 1))
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("motion_level", lvl)
		m.set_shader_parameter("wind_dir", wind.dir)
		m.set_shader_parameter("wind_strength", wind.strength)
		m.set_shader_parameter("fx_water", Debug.fx_water)
		m.set_shader_parameter("fx_grass", Debug.fx_grass)
		m.set_shader_parameter("fx_trees", Debug.fx_trees)
		m.set_shader_parameter("show_classes", Debug.fx_classes)
