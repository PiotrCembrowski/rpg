class_name SbKeyCap
extends PanelContainer
## A key cap: the keycap frame with the key's name (14 px), at least 26×26.


func _init(key: String = "", size_px: int = 14) -> void:
	add_theme_stylebox_override("panel", Sb.box("SbKeyCap"))
	custom_minimum_size = Vector2(26, 26)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Sb.label(key, size_px, Sb.c("secondary"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(l)


## A row of key caps followed by a hint ("Q E Change hero").
static func hint(keys: Array, text: String, size_px: int = 15) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: Variant in keys:
		row.add_child(SbKeyCap.new(str(k)))
	if not text.is_empty():
		var l := Sb.label(text, size_px, Sb.c("secondary"))
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
	return row
