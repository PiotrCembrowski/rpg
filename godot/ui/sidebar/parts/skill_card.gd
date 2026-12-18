class_name SbSkillCard
extends PanelContainer
## A skill or passive: the card frame, name (22 px), a tag on the right (gold for a cost,
## dark for a damage type or SELF, dark red for a passive's tag) and the description.

const TAG_COST := "cost"
const TAG_PLAIN := "plain"
const TAG_PASSIVE := "passive"


func _init(title: String, tag: String, tag_kind: String, desc: String, width: float = 440.0) -> void:
	add_theme_stylebox_override("panel", Sb.box("SbCard"))
	custom_minimum_size = Vector2(width, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	var n := Sb.label(title, 22, Sb.c("ink"), "bold")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(n)
	if not tag.is_empty():
		head.add_child(_tag(tag, tag_kind))
	if not desc.is_empty():
		var d := Sb.label(desc, 17, Sb.c("secondary"))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(width - 40, 0)
		col.add_child(d)


static func _tag(text: String, kind: String) -> PanelContainer:
	var p := PanelContainer.new()
	var fill: Color = Sb.c("gold") if kind == TAG_COST else (Color("#4A1E1A") if kind == TAG_PASSIVE else Sb.c("divider"))
	var sb := Sb.flat(fill)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fg: Color = Sb.c("outline") if kind == TAG_COST else (Color("#E8B4A8") if kind == TAG_PASSIVE else Sb.c("secondary"))
	p.add_child(Sb.label(text.to_upper(), 13, fg, "text", 2))
	return p
