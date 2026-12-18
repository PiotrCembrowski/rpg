class_name SbCycleControl
extends HBoxContainer
## ◀ value ▶: the gold cycle arrows (Buttons) around the current value. Emits `stepped(dir)`.

signal stepped(dir: int)

var value_label: Label


func _init(text: String, width: float = 260.0) -> void:
	add_theme_constant_override("separation", 0)
	custom_minimum_size = Vector2(width, 40)
	add_child(_arrow("cycle_left", -1))
	value_label = Sb.label(text, 19, Sb.c("ink"))
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(value_label)
	add_child(_arrow("cycle_right", 1))


func _arrow(glyph: String, dir: int) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(28, 40)
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	var g := Sb.pixel_rect(Sb.glyph(glyph), Sb.GLYPH_SCALE)
	g.position = ((Vector2(28, 40) - g.size) / 2.0).round()
	b.add_child(g)
	b.pressed.connect(func() -> void: stepped.emit(dir))
	return b


func set_text(text: String) -> void:
	value_label.text = text


func step(dir: int) -> void:
	stepped.emit(dir)
