class_name InteractPrompt
extends Control
## "E · Enter the Ashen Cup", centred above a point (UI units).

var _text: String = ""
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = Palette.regular()


func show_prompt(text: String, above: Vector2) -> void:
	if text != _text:
		_text = text
		queue_redraw()
	var w: float = _font.get_string_size(_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 30
	size = Vector2(w, 42)
	position = Vector2(round(above.x - w / 2.0), round(above.y - 54))
	visible = true


func hide_prompt() -> void:
	visible = false


func _label() -> String:
	return "E · " + _text


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(3.0), Color("#0A0908"))
	draw_rect(r, Color(10 / 255.0, 9 / 255.0, 8 / 255.0, 0.86))
	draw_rect(r.grow(-1.5), Color("#4A4128"), false, 3.0)
	var base: float = 21 + _font.get_ascent(24) / 2.0 - 2
	draw_string(_font, Vector2(15, base), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#F2C24E"))
	draw_string(_font, Vector2(15 + _font.get_string_size("E", HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x, base), " · " + _text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#DDD5C4"))
