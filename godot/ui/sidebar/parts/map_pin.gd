class_name SbMapPin
extends Control
## A numbered gold pin on a local map: 28 px, 3 px dark border, the number 15 bold, centred
## on its map point.

const SIZE: int = 28

var number: String


func _init(n: String) -> void:
	number = n
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func place_at(p: Vector2) -> void:
	position = (p - size / 2.0).round()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Sb.c("outline"))
	draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), Sb.c("gold"))
	var f: Font = Sb.font("bold")
	var w: float = f.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string(f, Vector2(round((SIZE - w) / 2.0), 20), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Sb.c("outline"))
