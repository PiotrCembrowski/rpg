class_name SbStatTile
extends Panel
## A stat tile: the card frame, its name in spaced capitals, the value (40 px) and a sub-line.

var value_label: Label
var sub_label: Label


func _init(title: String, sz: Vector2 = Vector2(258, 112)) -> void:
	add_theme_stylebox_override("panel", Sb.box("SbCard"))
	custom_minimum_size = sz
	size = sz
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := Sb.caps(title, 14)
	t.position = Vector2(18, 16)
	add_child(t)
	value_label = Sb.label("", 40, Sb.c("ink"), "bold")
	value_label.position = Vector2(16, 34)
	add_child(value_label)
	sub_label = Sb.label("", 14, Sb.c("muted"))
	sub_label.position = Vector2(18, 80)
	add_child(sub_label)


func set_values(value: String, sub: String) -> void:
	value_label.text = value
	sub_label.text = sub
