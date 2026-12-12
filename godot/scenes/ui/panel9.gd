class_name Panel9
extends Control
## A dark panel with a gold corner square (4×4 logical = 12×12 units).

@export var fill: Color = Color(10 / 255.0, 9 / 255.0, 8 / 255.0, 0.88)
@export var border: Color = Color("#4A4128")
@export var outline: Color = Color("#0A0908")
@export var corner: Color = Color("#C9A961")
@export var corner_size: float = 12.0
@export var border_width: float = 3.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(1.0), outline, false, 1.0)
	draw_rect(r, fill)
	draw_rect(r.grow(-border_width / 2.0), border, false, border_width)
	var c: float = corner_size
	for p: Vector2 in [Vector2(0, 0), Vector2(size.x - c, 0), Vector2(0, size.y - c), Vector2(size.x - c, size.y - c)]:
		draw_rect(Rect2(p, Vector2(c, c)), corner)
		draw_rect(Rect2(p + Vector2(3, 3), Vector2(c - 6, c - 6)), Color("#786439"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
