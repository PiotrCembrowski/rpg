class_name SidebarRail
extends Control
## The closed sidebar: a 116-wide rail_gold column at left 24, centred (top 352): the emblem
## with "X MENU" under it and the three 88×88 rail buttons, 12 apart. Hovering a button shows
## its tooltip (name 26, sub-line 16, key cap) with a 12 px pointer; level-up notices queue
## beside Profile for 3 s each. Mouse only: the rail never takes keyboard focus.

signal chosen(panel_id: String)

const POS := Vector2(24, 352)
const WIDTH: float = 116.0
const PAD: float = 10.0
const GAP: float = 12.0
const NOTICE_S: float = 3.0
const KEYS: Dictionary[String, String] = {"profile": "1", "map": "2", "settings": "3"}

var buttons: Dictionary[String, SbRailButton] = {}
var tooltip: PanelContainer
var _tip_name: Label
var _tip_sub: Label
var _tip_key: SbKeyCap
var _tip_for: String = ""
var _pointer: Pointer
var notice: PanelContainer
var _notice_label: Label
var _notices: Array[String] = []
var _notice_left: float = 0.0
## Supplies a panel's tooltip sub-line (the Sidebar's nav_sub).
var sub_for: Callable


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", GAP)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := PanelContainer.new()
	box.theme_type_variation = &"SbRail"
	box.theme = Sb.theme()
	box.position = POS
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(col)
	add_child(box)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var em := Sb.pixel_rect(Sb.icon("emblem"), 2)
	em.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	head.add_child(em)
	var lbl := Sb.label(Sb.t("sidebar.rail.menu"), 13, Sb.c("muted"), "text", 2)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(lbl)
	col.add_child(head)
	for id: String in SidebarLogic.PANELS:
		var b := SbRailButton.new(id, KEYS[id])
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func() -> void: chosen.emit(id))
		b.mouse_entered.connect(func() -> void: show_tip(id))
		b.mouse_exited.connect(func() -> void: hide_tip(id))
		col.add_child(b)
		buttons[id] = b
	_build_tooltip()
	_build_notice()


func _ready() -> void:
	# Vertically centred: the design's top 352 at 1080.
	var box: Control = get_child(0)
	box.reset_size()
	box.position = Vector2(POS.x, round((1080.0 - box.size.y) / 2.0))


func _build_tooltip() -> void:
	tooltip = PanelContainer.new()
	tooltip.add_theme_stylebox_override("panel", Sb.box("SbTooltip"))
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var txt := VBoxContainer.new()
	txt.add_theme_constant_override("separation", 2)
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_name = Sb.label("", 26, Sb.c("ink"), "bold")
	_tip_sub = Sb.label("", 16, Sb.c("muted"))
	txt.add_child(_tip_name)
	txt.add_child(_tip_sub)
	row.add_child(txt)
	_tip_key = SbKeyCap.new("")
	_tip_key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_tip_key)
	tooltip.add_child(row)
	add_child(tooltip)
	_pointer = Pointer.new()
	_pointer.name = "Pointer"
	add_child(_pointer)


func _build_notice() -> void:
	notice = PanelContainer.new()
	notice.add_theme_stylebox_override("panel", Sb.box("SbRail"))
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chev := SbBadge.new("levelup")
	chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(chev)
	_notice_label = Sb.label("", 17, Sb.c("ink"))
	row.add_child(_notice_label)
	notice.add_child(row)
	add_child(notice)


func show_tip(id: String) -> void:
	_tip_for = id
	_tip_name.text = Sb.t("sidebar.nav." + id)
	_tip_sub.text = sub_for.call(id, true) if sub_for.is_valid() else ""
	_tip_key.get_child(0).text = KEYS[id]
	tooltip.visible = true
	tooltip.reset_size()
	var b: Control = buttons[id]
	var r: Rect2 = b.get_global_rect()
	tooltip.position = Vector2(round(r.end.x + 30), round(r.get_center().y - tooltip.size.y / 2.0))
	_pointer.visible = true
	_pointer.at = Vector2(tooltip.position.x, round(r.get_center().y))
	_pointer.queue_redraw()


func hide_tip(id: String) -> void:
	if _tip_for == id:
		tooltip.visible = false
		_pointer.visible = false
		_tip_for = ""


func hide_tooltip() -> void:
	tooltip.visible = false
	_pointer.visible = false
	_tip_for = ""


func set_badges(profile: bool, map: bool) -> void:
	buttons["profile"].set_badge("levelup" if profile else "")
	buttons["map"].set_badge("quest" if map else "")
	buttons["settings"].set_badge("")


func queue_notices(lines: Array[String]) -> void:
	_notices.append_array(lines)


func tick(delta: float) -> void:
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left <= 0.0:
			notice.visible = false
	if _notice_left <= 0.0 and not _notices.is_empty():
		_notice_label.text = _notices.pop_front()
		notice.visible = true
		notice.reset_size()
		var r: Rect2 = buttons["profile"].get_global_rect()
		notice.position = Vector2(round(r.end.x + 30), round(r.get_center().y - notice.size.y / 2.0))
		_notice_left = NOTICE_S


func notice_text() -> String:
	return _notice_label.text if notice.visible else ""


## The tooltip's 12 px pointer, on its left edge toward the button.
class Pointer:
	extends Control
	## The tooltip's left edge at the button's centre line.
	var at: Vector2 = Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		visible = false

	func _draw() -> void:
		var a: Vector2 = at
		draw_colored_polygon(PackedVector2Array([a + Vector2(1, -12), a + Vector2(1, 12), a + Vector2(-12, 0)]), Sb.c("outline"))
		draw_colored_polygon(PackedVector2Array([a + Vector2(3, -8), a + Vector2(3, 8), a + Vector2(-7, 0)]), Sb.c("gold_dark"))
