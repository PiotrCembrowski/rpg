class_name SbSegmentedControl
extends HBoxContainer
## Options side by side as real Buttons; the chosen one wears button_selected.
## ←/→ (step) moves the choice; a click picks one. Emits `picked(index)`.

signal picked(index: int)

var buttons: Array[Button] = []
var index: int = 0


func _init(labels: Array, chosen: int, width: float = 116.0) -> void:
	add_theme_constant_override("separation", 8)
	for i: int in labels.size():
		var b := Button.new()
		b.text = str(labels[i])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(width, 40)
		b.add_theme_font_override("font", Sb.font())
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(func() -> void: pick(i))
		add_child(b)
		buttons.append(b)
	set_index(chosen)


func set_index(i: int) -> void:
	index = clampi(i, 0, buttons.size() - 1)
	for k: int in buttons.size():
		buttons[k].theme_type_variation = &"SbSelectedButton" if k == index else &"SbButton"


func pick(i: int) -> void:
	set_index(i)
	picked.emit(index)


func step(dir: int) -> void:
	var i: int = clampi(index + dir, 0, buttons.size() - 1)
	if i != index:
		pick(i)
