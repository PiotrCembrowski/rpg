class_name TitleShadows
extends Node2D
## Two dark rows under each title hero: 24×2 at (x+8, y+61) and 30×1 at (x+5, y+62).

const COLOR := Color("#080706")
var feet: Array[Vector2i] = []


func _process(_d: float) -> void:
	if not feet.is_empty():
		queue_redraw()
		set_process(false)


func _draw() -> void:
	for p: Vector2i in feet:
		draw_rect(Rect2(p.x + 8, p.y + 61, 24, 2), COLOR)
		draw_rect(Rect2(p.x + 5, p.y + 62, 30, 1), COLOR)
