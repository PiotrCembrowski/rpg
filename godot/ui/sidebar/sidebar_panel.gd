class_name SidebarPanel
extends Control
## Base of the three content panels: the panel_gold frame at (344,24) 1552×1032, the header
## (title Jacquard 64, a spaced 16 px line, controls on the right, a 2 px divider 20 px under
## it) and the body area. The Sidebar calls refresh() when the panel shows, enter_focus() /
## leave_focus() as focus moves in and out, handle() for keys while focused, tab() for Q/E.

const RECT := Rect2(344, 24, 1552, 1032)
const PAD_X: float = 36.0
const BODY_TOP: float = 164.0
const BODY_W: float = 1480.0

var sidebar: Node
var frame: Panel
var title_label: Label
var sub_label: Label
var header_right: HBoxContainer
var body: Control
## True while keyboard focus is inside this panel (not on the nav).
var has_focus_in: bool = false


func _init() -> void:
	position = RECT.position
	size = RECT.size
	mouse_filter = Control.MOUSE_FILTER_STOP
	frame = Sb.panel("SbPanel", Rect2(Vector2.ZERO, RECT.size))
	add_child(frame)
	title_label = Sb.label("", 64, Sb.c("ink"), "title")
	title_label.position = Vector2(PAD_X, 22)
	add_child(title_label)
	sub_label = Sb.caps("", 16, Sb.c("muted"), 4)
	sub_label.position = Vector2(PAD_X, 100)
	add_child(sub_label)
	header_right = HBoxContainer.new()
	header_right.add_theme_constant_override("separation", 10)
	header_right.alignment = BoxContainer.ALIGNMENT_END
	header_right.position = Vector2(PAD_X, 70)
	header_right.size = Vector2(BODY_W, 60)
	header_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header_right)
	var div := ColorRect.new()
	div.color = Sb.c("divider")
	div.position = Vector2(PAD_X, 140)
	div.size = Vector2(BODY_W, 2)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(div)
	body = Control.new()
	body.position = Vector2(PAD_X, BODY_TOP)
	body.size = Vector2(BODY_W, RECT.size.y - BODY_TOP - 28)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)


func set_header(title: String, sub: String) -> void:
	title_label.text = title
	sub_label.text = Sb.tr_text(sub).to_upper()


## Places the header controls (right-aligned, vertically centred on the title).
func _layout_header() -> void:
	var s: Vector2 = header_right.get_combined_minimum_size()
	header_right.size = Vector2(s.x, s.y)
	header_right.position = Vector2(PAD_X + BODY_W - s.x, round(84 - s.y / 2.0))


func clear(node: Node) -> void:
	for c: Node in node.get_children():
		node.remove_child(c)
		c.queue_free()


## Rebuilds the panel from the game state (called each time it shows).
func refresh() -> void:
	pass


func enter_focus() -> void:
	has_focus_in = true


func leave_focus() -> void:
	has_focus_in = false


## Keys while the panel has focus; true when used. Cancel is handled by the Sidebar.
func handle(_event: InputEvent) -> bool:
	return false


## Q / E (LB / RB): the panel's tabs (heroes, Local / World).
func tab(_dir: int) -> void:
	pass


## The nav sub-line for this panel.
func nav_sub() -> String:
	return ""


## Helpers: is the event a press of any of these actions (echo allowed for held keys)?
static func pressed(event: InputEvent, actions: Array, echo: bool = false) -> bool:
	for a: String in actions:
		if InputMap.has_action(a) and event.is_action_pressed(a, echo):
			return true
	return false


static func dir_of(event: InputEvent) -> Vector2i:
	if pressed(event, ["ui_up", "move_up"], true):
		return Vector2i.UP
	if pressed(event, ["ui_down", "move_down"], true):
		return Vector2i.DOWN
	if pressed(event, ["ui_left", "move_left"], true):
		return Vector2i.LEFT
	if pressed(event, ["ui_right", "move_right"], true):
		return Vector2i.RIGHT
	return Vector2i.ZERO


static func is_confirm(event: InputEvent) -> bool:
	return pressed(event, ["ui_accept", "confirm"])
