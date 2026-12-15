class_name LocationCard
extends Control
## Top-left (36,30): title in Jacquard ~48 units, subtitle in Pixelify ~18 units,
## tracked out, #A89F8E. Fades in over 0.4 s, holds 3 s, fades out.

const FADE_IN: float = 0.4
const HOLD: float = 3.0
const FADE_OUT: float = 0.6


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(36, 30)
	modulate.a = 0.0


func show_card(title: String, subtitle: String, instant: bool = false) -> void:
	for c: Node in get_children():
		c.queue_free()
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", Palette.display())
	t.add_theme_font_size_override("font_size", 48)
	t.add_theme_color_override("font_color", Color("#ECE4D3"))
	t.position = Vector2(24, 6)
	add_child(t)
	var s := Label.new()
	s.text = subtitle.to_upper()
	var fv := FontVariation.new()
	fv.base_font = Palette.regular()
	fv.spacing_glyph = 3
	s.add_theme_font_override("font", fv)
	s.add_theme_font_size_override("font_size", 18)
	s.add_theme_color_override("font_color", Color("#A89F8E"))
	s.position = Vector2(24, 70)
	add_child(s)
	var w: float = maxf(Palette.display().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x,
		fv.get_string_size(s.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x) + 48
	size = Vector2(w, 110 if not subtitle.is_empty() else 84)
	queue_redraw()
	if instant:
		modulate.a = 1.0
		return
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, FADE_IN)
	tw.tween_interval(HOLD)
	tw.tween_property(self, "modulate:a", 0.0, FADE_OUT)


## A one-line caption in the same box style; the caller fades it.
func show_caption(text: String) -> void:
	for c: Node in get_children():
		c.queue_free()
	var t := Label.new()
	t.text = text
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", Color("#DDD5C4"))
	t.position = Vector2(24, 16)
	add_child(t)
	size = Vector2(Palette.regular().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 48, 72)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(3.0), Color("#0A0908"))
	draw_rect(r, Color(10 / 255.0, 9 / 255.0, 8 / 255.0, 0.84))
	draw_rect(r.grow(-1.5), Color("#4A4128"), false, 3.0)
	draw_rect(Rect2(Vector2.ZERO, Vector2(12, 12)), Color("#C9A961"))
