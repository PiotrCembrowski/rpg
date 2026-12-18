class_name World2Fx
extends Node2D
## Ambient life on the explorable world map, in map pixels on top of the baked art:
## water shimmer from water_mask.png, dithered glows of warm lights flickering ±40% (red
## lights pulse over 3.2 s), bats circling Morlaine and a few smoke puffs over chimneys.
## Frozen in capture mode (no shimmer, steady glows, no bats or smoke).

const GLOW_STRENGTH: float = 0.10
const FLICKER_AMOUNT: float = 0.40
const RED_PERIOD: float = 3.2
const BAT_UP: Array[Vector2i] = [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-2, -1), Vector2i(2, -1), Vector2i(-3, 0), Vector2i(3, 0)]
const BAT_DOWN: Array[Vector2i] = [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-2, -1), Vector2i(2, -1), Vector2i(-3, 1), Vector2i(3, 1)]
const BAT_COLOR := Color("#08060A")
const SMOKE_COLOR := Color(0.62, 0.6, 0.62, 0.22)
## Seconds a puff takes to rise and fade; pixels it rises.
const SMOKE_LIFE: float = 5.0
const SMOKE_RISE: float = 18.0

var scene: WorldScene
var t: float = 0.0
var frozen: bool = false
var shimmer: ColorRect
var glows: Array[Dictionary] = []  # {mat, red, i}
var bats: Array[Dictionary] = []
var bats_center: Vector2 = Vector2.ZERO
var bats_radius: Vector2 = Vector2(140, 60)
var smoke: Array[Vector2] = []  # map pixels of chimney tops
var _draw_layer: Node2D


func setup(s: WorldScene) -> void:
	scene = s
	frozen = s.frozen or Fx.capture_mode
	var amb: Dictionary = s.data["ambient"]
	shimmer = ColorRect.new()
	shimmer.name = "WaterShimmer"
	shimmer.size = Vector2(s.image_size)
	shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/water_shimmer.gdshader")
	sm.set_shader_parameter("mask", load(str(amb["waterMask"])))
	shimmer.material = sm
	add_child(shimmer)
	var i: int = 0
	for l: Dictionary in s.lights:
		i += 1
		if not BakedRules.is_warm(l):
			continue
		var at: Vector2 = World2Rules.project(Vector3(l["x"], l["y"], l["z"]))
		# TODO(design): the glow's screen size is not given; half the light's radius across,
		# a quarter down (the 2:1 floor), kept subtle.
		var r := Vector2(float(l["radius"]) * 0.5, float(l["radius"]) * 0.25)
		var rect := ColorRect.new()
		rect.size = r * 2.0
		rect.position = (at - r).round()
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/dither_glow.gdshader")
		m.set_shader_parameter("center", r)
		m.set_shader_parameter("radius", r)
		var c: Array = l["color"]
		var col := Color(float(c[0]), float(c[1]), float(c[2])).lightened(0.4)
		m.set_shader_parameter("color", col)
		m.set_shader_parameter("strength", GLOW_STRENGTH)
		rect.material = m
		add_child(rect)
		var red: bool = float(c[0]) > 1.8 * float(c[1])
		glows.append({"mat": m, "red": red, "i": i})
	var b: Dictionary = amb["bats"]
	bats_center = Vector2(float(b["center"][0]), float(b["center"][1]))
	bats_radius = Vector2(float(b["radius"][0]), float(b["radius"][1]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k: int in int(b.get("count", 10)):
		# TODO(design): as the old map: 0.25–0.6 rad/s, mostly one way, a little wobble.
		bats.append({"speed": rng.randf_range(0.25, 0.6) * (1.0 if rng.randf() < 0.7 else -1.0),
			"phase": rng.randf() * TAU, "wobble": rng.randf_range(0.85, 1.1), "flap": rng.randf() * 0.15})
	for p: Array in amb.get("smoke", []):
		smoke.append(World2Rules.project(Vector3(float(p[0]), float(p[1]), float(p[2]))))
	_draw_layer = DrawLayer.new()
	_draw_layer.fx = self
	_draw_layer.z_index = 4
	add_child(_draw_layer)


func _process(delta: float) -> void:
	if not frozen:
		t += delta
	(shimmer.material as ShaderMaterial).set_shader_parameter("t", t)
	shimmer.visible = not frozen
	for g: Dictionary in glows:
		var k: float = 1.0
		if not frozen:
			if g["red"]:
				k = 1.0 + FLICKER_AMOUNT * sin(TAU * t / RED_PERIOD + float(g["i"]))
			else:
				k = 1.0 + FLICKER_AMOUNT * BakedRules.flicker_noise(int(g["i"]), t)
		(g["mat"] as ShaderMaterial).set_shader_parameter("strength", GLOW_STRENGTH * k)
	_draw_layer.queue_redraw()


class DrawLayer:
	extends Node2D
	var fx: World2Fx

	func _draw() -> void:
		if fx.frozen:
			return
		_draw_bats()
		_draw_smoke()

	func _draw_bats() -> void:
		for b: Dictionary in fx.bats:
			var a: float = float(b["phase"]) + fx.t * float(b["speed"])
			var w: float = float(b["wobble"])
			var p: Vector2 = fx.bats_center + Vector2(cos(a) * fx.bats_radius.x * w, sin(a) * fx.bats_radius.y * w)
			var up: bool = fmod(fx.t * 6.0 + float(b["flap"]) * 10.0, 1.0) < 0.5
			for o: Vector2i in (BAT_UP if up else BAT_DOWN):
				draw_rect(Rect2(p.round() + Vector2(o), Vector2.ONE), BAT_COLOR)

	## Two or three puffs per chimney, rising and drifting east, fading out.
	func _draw_smoke() -> void:
		var i: int = 0
		for s: Vector2 in fx.smoke:
			for k: int in 3:
				var age: float = fmod(fx.t + i * 1.37 + k * SMOKE_LIFE / 3.0, SMOKE_LIFE) / SMOKE_LIFE
				var p: Vector2 = s + Vector2(age * 6.0 + sin(age * 5.0 + i) * 1.5, -age * SMOKE_RISE)
				var c := Color(SMOKE_COLOR, SMOKE_COLOR.a * (1.0 - age))
				var sz: float = 1.0 + floorf(age * 2.0)
				draw_rect(Rect2(p.round(), Vector2(sz, sz)), c)
			i += 1
