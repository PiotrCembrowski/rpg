class_name ChoiceList
extends Control
## A vertical menu: keyboard/gamepad (wraps, skips disabled), mouse hover and click.
## Cursor styles: "cross" (title: 5×7 logical gold cross) or "chevron" (gold ">").

signal chosen(index: int)
signal cancelled
signal selection_changed(index: int)

@export var font_size: int = 40
@export var spacing: float = 56.0
@export var cursor_style: String = "chevron"
@export var cursor_gap: float = 18.0
@export var unit: float = 3.0  # size of one cursor pixel in UI units
@export var bold: bool = false

var items: Array[String] = []
var enabled: Array[bool] = []
var values: Array[String] = []  # optional right-hand value per row (options menu)
var selected: int = 0
var active: bool = true
var value_x: float = 520.0
var col_selected: Color = Color("#D8BC78")
var col_normal: Color = Color("#A89F8E")
var col_disabled: Color = Color("#5E5A55")
var col_cursor: Color = Color("#C9A961")
var col_value: Color = Color("#DDD5C4")
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_font = Palette.bold() if bold else Palette.regular()


func set_items(labels: Array[String], on: Array[bool] = [], start: int = 0) -> void:
	items = labels
	enabled = []
	if on.size() == labels.size():
		enabled.assign(on)
	else:
		for i: int in labels.size():
			enabled.append(true)
	values = []
	selected = MenuNav.first(enabled, start)
	size = Vector2(maxf(size.x, 400.0), spacing * labels.size())
	custom_minimum_size = size
	queue_redraw()


func set_values(v: Array[String]) -> void:
	values = v
	queue_redraw()


func select(i: int) -> void:
	if i >= 0 and i < items.size() and enabled[i] and i != selected:
		selected = i
		selection_changed.emit(i)
		queue_redraw()


func row_at(p: Vector2) -> int:
	if p.x < -cursor_gap - unit * 6 or p.x > size.x:
		return -1
	var i: int = int(floor(p.y / spacing))
	return i if i >= 0 and i < items.size() else -1


func _gui_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion:
		var i: int = row_at(event.position)
		if i >= 0 and enabled[i]:
			select(i)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i: int = row_at(event.position)
		if i >= 0 and enabled[i]:
			select(i)
			accept_event()
			chosen.emit(i)


func _unhandled_input(event: InputEvent) -> void:
	if not active or not is_visible_in_tree():
		return
	if event.is_action_pressed("move_up", true):
		_move(-1)
	elif event.is_action_pressed("move_down", true):
		_move(1)
	elif event.is_action_pressed("confirm"):
		if selected >= 0:
			chosen.emit(selected)
	elif event.is_action_pressed("cancel"):
		cancelled.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func _move(dir: int) -> void:
	var i: int = MenuNav.step(selected, dir, enabled)
	if i >= 0:
		select(i)


func _draw() -> void:
	if _font == null:
		_font = Palette.bold() if bold else Palette.regular()
	var ascent: float = _font.get_ascent(font_size)
	for i: int in items.size():
		var y: float = i * spacing
		var col: Color = col_disabled if not enabled[i] else (col_selected if i == selected else col_normal)
		var base: float = y + (spacing - _font.get_height(font_size)) / 2.0 + ascent
		draw_string(_font, Vector2(0, base), items[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
		if i < values.size() and not values[i].is_empty():
			draw_string(_font, Vector2(value_x, base), values[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col_value if enabled[i] else col_disabled)
		if i == selected and active:
			var cy: float = y + spacing / 2.0
			if cursor_style == "seal":
				Panel9.diamond(self, Vector2(-32,cy), 10, col_cursor)
				draw_line(Vector2(-32,cy-19),Vector2(-32,cy+19),col_cursor,1.5,true)
			elif cursor_style == "cross":
				# 5×7 logical: a vertical bar and a bar on row 2
				var u: float = unit
				var x0: float = -cursor_gap - 5 * u
				var top: float = cy - 3.5 * u
				draw_rect(Rect2(x0 + 2 * u, top, u, 7 * u), col_cursor)
				draw_rect(Rect2(x0, top + 2 * u, 5 * u, u), col_cursor)
			else:
				draw_string(_font, Vector2(-cursor_gap - _font.get_string_size(">", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, base), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col_cursor)
