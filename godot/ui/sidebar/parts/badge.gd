class_name SbBadge
extends Control
## The 26×26 badge on a rail or nav button: a gold square with the level-up chevron
## ("levelup") or a red "!" ("quest"), both with a 3 px dark border.

const SIZE: int = 26

var kind: String = ""


func _init(k: String = "levelup") -> void:
	kind = k
	size = Vector2(SIZE, SIZE)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var fill: Color = Sb.c("gold") if kind == "levelup" else Sb.c("quest")
	draw_rect(Rect2(Vector2.ZERO, size), Sb.c("outline"))
	draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), fill)
	if kind == "levelup":
		var g: Texture2D = Sb.glyph("levelup_chevron")
		var s: Vector2 = g.get_size() * 2.0
		draw_texture_rect(g, Rect2(((size - s) / 2.0).round(), s), false, Sb.c("outline"))
	else:
		var f: Font = Sb.font("bold")
		var w: float = f.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(f, Vector2(round((SIZE - w) / 2.0), 20), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Sb.c("ink"))
