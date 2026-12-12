class_name ExamineBox
extends Control
## Examine text above a stage rect: max width 600 units, text ~24 units, word-wrapped,
## kept fully on screen. Closes on a click, a move or Esc, or after 8 s.

signal dismissed

const MAX_W: float = 600.0
const PAD: float = 15.0
const FONT_SIZE: int = 24
const TIMEOUT: float = 8.0

var label: Label
var _age: float = 0.0


func _init(text: String = "") -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", Color("#DDD5C4"))
	label.position = Vector2(PAD, PAD - 3)
	add_child(label)


## The box size for a text: width shrinks to the text, capped at MAX_W.
static func measure(text: String) -> Vector2:
	var f: Font = Palette.regular()
	var one: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var inner_w: float = minf(one.x + 2.0, MAX_W - PAD * 2)
	var multi: Vector2 = f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, FONT_SIZE, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	return Vector2(inner_w + PAD * 2, multi.y + PAD * 2 - 4)


## Shows `text` above `anchor` (UI units), clamped inside `screen`.
func show_at(text: String, anchor: Rect2, screen: Rect2) -> void:
	label.text = text
	var sz: Vector2 = measure(text)
	size = sz
	label.size = Vector2(sz.x - PAD * 2, sz.y - PAD * 2)
	position = FlatRules.place_box(anchor, sz, screen, 12.0, 12.0)
	_age = 0.0
	visible = true
	queue_redraw()


func close() -> void:
	if visible:
		visible = false
		dismissed.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_age += delta
	if _age >= TIMEOUT:
		close()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(3.0), Color("#0A0908"))
	draw_rect(r, Color(10 / 255.0, 9 / 255.0, 8 / 255.0, 0.84))
	draw_rect(r.grow(-1.5), Color("#4A4128"), false, 3.0)
	draw_rect(Rect2(Vector2.ZERO, Vector2(12, 12)), Color("#C9A961"))
