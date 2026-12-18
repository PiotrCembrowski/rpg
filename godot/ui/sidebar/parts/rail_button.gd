class_name SbRailButton
extends Button
## A rail button (88×88): the panel's icon at 72 px, its key bottom-right (14 px, muted),
## a badge top-right. Idle: dimmed icon on button_rail_idle; hover: button_hover. Mouse
## only: the rail never takes keyboard focus.

const SIZE: int = 88
const DIM := Color(0.72, 0.70, 0.68)

var panel_id: String
var icon_rect: TextureRect
var badge: SbBadge


func _init(id: String, key: String) -> void:
	panel_id = id
	theme_type_variation = &"SbRailButton"
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = custom_minimum_size
	icon_rect = Sb.pixel_rect(Sb.icon(id), Sb.ICON_SCALE)
	icon_rect.position = Vector2(8, 8)
	icon_rect.modulate = DIM
	add_child(icon_rect)
	var k := Sb.label(key, 14, Sb.c("muted"))
	k.position = Vector2(SIZE - 16, SIZE - 22)
	add_child(k)
	badge = SbBadge.new()
	badge.position = Vector2(SIZE - SbBadge.SIZE + 6, -6)
	badge.visible = false
	add_child(badge)
	mouse_entered.connect(func() -> void: icon_rect.modulate = Color.WHITE)
	mouse_exited.connect(func() -> void: icon_rect.modulate = DIM)


func set_badge(kind: String) -> void:
	badge.visible = not kind.is_empty()
	if badge.visible:
		badge.kind = kind
		badge.queue_redraw()
