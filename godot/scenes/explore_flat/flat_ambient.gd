class_name FlatAmbient
extends Node2D
## Candle flicker (flame pixels cycle #F0D080 / #E09A6A / #D9694F at irregular 8–12 Hz),
## a dithered candle glow that pulses ±2 px, and dust drifting inside a moonbeam polygon.

const FLAME: Array[Color] = [Color("#F0D080"), Color("#E09A6A"), Color("#D9694F")]

var candles: Array[Dictionary] = []  # {p, color, timer}
var dust: Array[Dictionary] = []  # {pos, vel, age}
var beam: PackedVector2Array = PackedVector2Array()
var beam_rect: Rect2
var beam_color: Color = Color("#C8C8BE")
var glow: Dictionary = {}
var glow_rect: ColorRect
var glow_offset: int = 0
var glow_timer: float = 0.0
var frozen: bool = false
var rng := RandomNumberGenerator.new()


func setup(lights: Dictionary, seed_value: int) -> void:
	rng.seed = seed_value
	for c: Variant in lights.get("candles", []):
		candles.append({"p": Vector2(float(c["x"]), float(c["y"])), "color": rng.randi() % 3, "timer": _interval()})
	if lights.get("moonbeam") is Dictionary:
		beam = FlatRules.to_polygon(lights["moonbeam"].get("polygon", []))
		beam_color = Color(str(lights["moonbeam"].get("color", "#C8C8BE")))
		beam_rect = FlatRules.polygon_bounds(beam)
		for i: int in 24:
			dust.append(_spawn(true))
	if lights.get("candleGlow") is Dictionary:
		glow = lights["candleGlow"]
		glow_rect = ColorRect.new()
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/dither_glow.gdshader")
		m.set_shader_parameter("color", Color(str(glow.get("color", "#E09A6A"))))
		m.set_shader_parameter("strength", 0.1)
		m.set_shader_parameter("bands", true)
		glow_rect.material = m
		glow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(glow_rect)
		_place_glow()


func _interval() -> float:
	return 1.0 / (8.0 + rng.randf() * 4.0)


func _place_glow() -> void:
	var r: int = int(glow.get("radius", 40)) + glow_offset
	var ry: int = int(ceil(r / 2.0))
	var gx: int = int(round(float(glow.get("x", 0))))
	var gy: int = int(round(float(glow.get("y", 0))))
	glow_rect.position = Vector2(gx - r, gy - ry)
	glow_rect.size = Vector2(r * 2 + 1, ry * 2 + 1)
	var m: ShaderMaterial = glow_rect.material
	m.set_shader_parameter("center", Vector2(r + 0.5, ry + 0.5))
	m.set_shader_parameter("radius", Vector2(r, ry))


func _spawn(anywhere: bool) -> Dictionary:
	for tries: int in 100:
		var p := Vector2(beam_rect.position.x + rng.randf() * beam_rect.size.x,
			beam_rect.position.y + rng.randf() * beam_rect.size.y * (1.0 if anywhere else 0.4))
		if FlatRules.point_in_polygon(p, beam):
			return {"pos": p, "vel": Vector2(0.8 + rng.randf() * 1.2, 2.0 + rng.randf() * 3.0), "age": 10.0 if anywhere else 0.0}
	return {"pos": beam_rect.get_center(), "vel": Vector2(1, 3), "age": 0.0}


func _process(delta: float) -> void:
	if frozen:
		return
	for s: Dictionary in candles:
		s["timer"] -= delta
		while s["timer"] <= 0.0:
			s["color"] = (int(s["color"]) + 1 + rng.randi() % 2) % 3
			s["timer"] += _interval()
	for i: int in dust.size():
		var m: Dictionary = dust[i]
		m["pos"] += m["vel"] * delta
		m["age"] += delta
		if not FlatRules.point_in_polygon(m["pos"], beam):
			dust[i] = _spawn(false)
	if not glow.is_empty():
		glow_timer -= delta
		if glow_timer <= 0.0:
			var opts: Array[int] = [-2, 0, 2]
			opts.erase(glow_offset)
			glow_offset = opts[rng.randi() % opts.size()]
			glow_timer = 0.15 + rng.randf() * 0.35
			_place_glow()
	queue_redraw()


func _draw() -> void:
	if not frozen:
		for m: Dictionary in dust:
			var edge: float = minf(1.0, FlatRules.distance_to_polygon_edge(m["pos"], beam) / 10.0)
			var a: float = round(edge * minf(1.0, m["age"]) * 4.0) / 4.0
			if a > 0.0:
				draw_rect(Rect2((m["pos"] as Vector2).floor(), Vector2.ONE), Color(beam_color, a))
	for s: Dictionary in candles:
		draw_rect(Rect2((s["p"] as Vector2).round(), Vector2.ONE), FLAME[0] if frozen else FLAME[int(s["color"])])
