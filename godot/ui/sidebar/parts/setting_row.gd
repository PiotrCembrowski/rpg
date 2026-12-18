class_name SbSettingRow
extends Control
## A settings row: 54 high, label (20 px) on the left, its control on the right, a 2 px
## #221F28 line under it. Focused: the row_focus frame, and the gold cursor to the left.

signal clicked

const HEIGHT: float = 54.0

var key: String
var control: Control
var label: Label
var focused: bool = false
var _focus: Panel


func _init(k: String, text: String, ctl: Control, width: float) -> void:
	key = k
	control = ctl
	custom_minimum_size = Vector2(width, HEIGHT)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_PASS
	_focus = Sb.panel("SbRowFocus", Rect2(Vector2.ZERO, size))
	_focus.visible = false
	add_child(_focus)
	label = Sb.label(text, 20, Sb.c("ink"))
	label.position = Vector2(12, 0)
	label.size = Vector2(width * 0.45, HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(label)
	if ctl != null:
		add_child(ctl)


func _ready() -> void:
	_place_control()


func _place_control() -> void:
	if control == null:
		return
	control.reset_size()
	var s: Vector2 = control.get_combined_minimum_size()
	control.size = s
	control.position = Vector2(size.x - s.x - 12, round((HEIGHT - s.y) / 2.0))


func set_focused(on: bool) -> void:
	focused = on
	_focus.visible = on
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, HEIGHT - 2, size.x, 2), Sb.c("row_line"))
	if focused:
		var g: Texture2D = Sb.glyph("cursor_right")
		var s: Vector2 = g.get_size() * Sb.GLYPH_SCALE
		draw_texture_rect(g, Rect2(Vector2(-s.x - 10, round((HEIGHT - s.y) / 2.0)), s), false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit()
