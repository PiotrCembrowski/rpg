class_name SbPipBar
extends Control
## A row of pips (resources, Faith, Corruption): `count` pips, `filled` of them lit.

var count: int = 10
var filled: int = 0
var color: Color = Color.WHITE
var pip: Vector2 = Vector2(22, 10)
var gap: float = 8.0


func _init(n: int = 10, c: Color = Color.WHITE) -> void:
	count = n
	color = c
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resize()


func set_value(f: int, n: int = -1) -> void:
	if n >= 0:
		count = n
	filled = clampi(f, 0, count)
	_resize()
	queue_redraw()


func _resize() -> void:
	custom_minimum_size = Vector2(count * pip.x + maxi(0, count - 1) * gap, pip.y)
	size = custom_minimum_size


func _draw() -> void:
	for i: int in count:
		var r := Rect2(Vector2(i * (pip.x + gap), 0), pip)
		draw_rect(r, color if i < filled else Sb.c("bar_bg"))
