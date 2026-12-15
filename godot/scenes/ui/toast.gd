class_name Toast
extends Control
## "New quest", "Saved": a small box at the top centre for 3 s.

const SHOW: float = 3.0


static func show_on(parent: Node, text: String, sub: String = "") -> void:
	var t := Toast.new()
	parent.add_child(t)
	t._build(text, sub)


func _build(text: String, sub: String) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text if sub.is_empty() else "%s · %s" % [text, sub]
	l.add_theme_font_size_override("font_size", 28)
	l.add_theme_color_override("font_color", Color("#E8D49A"))
	l.position = Vector2(24, 10)
	add_child(l)
	var w: float = Palette.regular().get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 48
	size = Vector2(w, 56)
	position = Vector2(round((1920 - w) / 2.0), 36)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.25)
	tw.tween_interval(SHOW)
	tw.tween_property(self, "modulate:a", 0.0, 0.4)
	tw.tween_callback(queue_free)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(3.0), Color("#0A0908"))
	draw_rect(r, Color(10 / 255.0, 9 / 255.0, 8 / 255.0, 0.88))
	draw_rect(r.grow(-1.5), Color("#4A4128"), false, 3.0)
	draw_rect(Rect2(Vector2.ZERO, Vector2(12, 12)), Color("#C9A961"))
