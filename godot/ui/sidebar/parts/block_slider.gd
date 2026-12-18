class_name SbBlockSlider
extends HBoxContainer
## 0–100 as 10 blocks (28×20, 4 apart; gold lit, #221F28 unlit) and the number. A click on a
## block sets that block's value; ←/→ steps by 10 (held keys repeat). Emits `value_set(v)`.

signal value_set(v: int)

const BLOCKS: int = 10
const BLOCK := Vector2(28, 20)
const GAP: float = 4.0

var value: int = 0
var blocks: Control
var number: Label


func _init(v: int) -> void:
	add_theme_constant_override("separation", 26)
	blocks = Control.new()
	blocks.custom_minimum_size = Vector2(BLOCKS * BLOCK.x + (BLOCKS - 1) * GAP, BLOCK.y)
	blocks.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	blocks.mouse_filter = Control.MOUSE_FILTER_STOP
	blocks.draw.connect(_draw_blocks)
	blocks.gui_input.connect(_on_blocks_input)
	add_child(blocks)
	number = Sb.label("", 19, Sb.c("ink"))
	number.custom_minimum_size = Vector2(40, 0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(number)
	set_value(v)


func set_value(v: int) -> void:
	value = clampi(v, 0, 100)
	number.text = str(value)
	blocks.queue_redraw()


func step(dir: int) -> void:
	var v: int = clampi(value + 10 * dir, 0, 100)
	if v != value:
		set_value(v)
		value_set.emit(value)


func _draw_blocks() -> void:
	var lit: int = int(round(value / 10.0))
	for i: int in BLOCKS:
		blocks.draw_rect(Rect2(Vector2(i * (BLOCK.x + GAP), 0), BLOCK), Sb.c("gold") if i < lit else Sb.c("row_line"))


func _on_blocks_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i: int = clampi(int(event.position.x / (BLOCK.x + GAP)), 0, BLOCKS - 1)
		# A click on the last lit block turns it off (so 0 can be reached with the mouse).
		var v: int = (i + 1) * 10
		if v == value:
			v -= 10
		set_value(v)
		value_set.emit(value)
		blocks.accept_event()
