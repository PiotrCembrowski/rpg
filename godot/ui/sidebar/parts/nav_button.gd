class_name SbNavButton
extends Button
## A SideNav button (272×92): icon 72, name 24, sub-line 15 muted, its key cap on the right,
## a badge on the icon. Selected: button_selected with the gold glow (the cursor is drawn
## by the SideNav, 22 px to the left, outside the button).

const SIZE := Vector2(272, 92)
const DIM := Color(0.72, 0.70, 0.68)

var panel_id: String
var icon_rect: TextureRect
var name_label: Label
var sub_label: Label
var badge: SbBadge
var glow: Panel
var selected: bool = false


func _init(id: String, title: String, key: String) -> void:
	panel_id = id
	theme_type_variation = &"SbNavButton"
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = SIZE
	size = SIZE
	glow = Panel.new()
	glow.add_theme_stylebox_override("panel", Sb.glow())
	glow.show_behind_parent = true
	glow.size = SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.visible = false
	add_child(glow)
	icon_rect = Sb.pixel_rect(Sb.icon(id), Sb.ICON_SCALE)
	icon_rect.position = Vector2(10, 10)
	add_child(icon_rect)
	name_label = Sb.label(title, 24, Sb.c("ink"), "bold")
	name_label.position = Vector2(94, 16)
	add_child(name_label)
	sub_label = Sb.label("", 15, Sb.c("muted"))
	sub_label.position = Vector2(94, 50)
	sub_label.size = Vector2(130, 20)
	sub_label.clip_text = true
	sub_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(sub_label)
	var cap := SbKeyCap.new(key)
	cap.position = Vector2(SIZE.x - 40, (SIZE.y - 26) / 2.0)
	add_child(cap)
	badge = SbBadge.new()
	badge.position = Vector2(64, 6)
	badge.visible = false
	add_child(badge)
	set_selected(false)


func set_selected(on: bool) -> void:
	selected = on
	theme_type_variation = &"SbSelectedButton" if on else &"SbNavButton"
	glow.visible = on
	icon_rect.modulate = Color.WHITE if on else DIM


func set_sub(text: String) -> void:
	sub_label.text = text


func set_badge(kind: String) -> void:
	badge.visible = not kind.is_empty()
	if badge.visible:
		badge.kind = kind
		badge.queue_redraw()
