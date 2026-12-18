class_name SbValueBar
extends Control
## A filled bar: `fraction` of `color` on #1A1820, with a 2 px dark border.

var fraction: float = 0.0
var color: Color = Color.WHITE
var border: int = 2


func _init(c: Color = Color.WHITE, sz: Vector2 = Vector2(290, 16), b: int = 2) -> void:
	color = c
	border = b
	custom_minimum_size = sz
	size = sz
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_fraction(f: float) -> void:
	fraction = clampf(f, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Sb.c("outline"))
	var inner := Rect2(Vector2(border, border), size - Vector2(border, border) * 2.0)
	draw_rect(inner, Sb.c("bar_bg"))
	draw_rect(Rect2(inner.position, Vector2(round(inner.size.x * fraction), inner.size.y)), color)
