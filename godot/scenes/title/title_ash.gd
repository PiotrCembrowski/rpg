class_name TitleAsh
extends Node2D
## 40–60 ash pixels drifting slowly down-left and a few embers drifting up; integer positions, wrapping.

const ASH: Array[Color] = [Color("#4A4641"), Color("#5E5A55")]
const EMBER: Array[Color] = [Color("#D9694F"), Color("#B5473A")]
const SIZE := Vector2(320, 180)

var frozen: bool = false
var _p: Array[Dictionary] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1789
	for i: int in rng.randi_range(40, 60):
		_p.append({"pos": Vector2(rng.randf() * SIZE.x, rng.randf() * SIZE.y),
			"vel": Vector2(-rng.randf_range(2.0, 5.0), rng.randf_range(3.0, 7.0)), "col": ASH[rng.randi() % 2]})
	for i: int in rng.randi_range(4, 7):
		_p.append({"pos": Vector2(rng.randf() * SIZE.x, rng.randf() * SIZE.y),
			"vel": Vector2(rng.randf_range(-1.5, 1.5), -rng.randf_range(4.0, 9.0)), "col": EMBER[rng.randi() % 2]})


func _process(delta: float) -> void:
	if frozen or Settings.motion_level < 1.0 or Settings.graphics == "low":
		visible = false
		return
	visible = true
	for p: Dictionary in _p:
		var v: Vector2 = p["pos"] + p["vel"] * delta
		p["pos"] = Vector2(fposmod(v.x, SIZE.x), fposmod(v.y, SIZE.y))
	queue_redraw()


func _draw() -> void:
	for p: Dictionary in _p:
		var q: Vector2 = (p["pos"] as Vector2).floor()
		draw_rect(Rect2(q, Vector2.ONE), p["col"])
