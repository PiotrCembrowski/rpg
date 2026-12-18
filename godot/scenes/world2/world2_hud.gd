class_name World2Hud
extends Control
## The world map's HUD (UI layer, small, never over the middle): the region and the time
## top-left ("Night · 01:40"), the current objective top-right, and a controls hint at the
## bottom that fades after HINT_IDLE_S without input.

const HINT_IDLE_S: float = 6.0
const HINT_FADE_S: float = 0.6
const TEXT := Color("#ECE4D3")
const MUTED := Color("#A89F8E")

var scene: WorldScene
var region_label: Label
var time_label: Label
var objective_title: Label
var objective_label: Label
var objective_panel: PanelContainer
var hint: PanelContainer
var left: PanelContainer
var _idle: float = 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	left = _panel(Vector4(18, 10, 22, 12))
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 2)
	region_label = _label("", Palette.display(), 30, TEXT)
	time_label = _label("", Palette.regular(), 18, MUTED)
	lv.add_child(region_label)
	lv.add_child(time_label)
	left.add_child(lv)
	left.position = Vector2(30, 26)
	add_child(left)
	objective_panel = _panel(Vector4(18, 12, 18, 14))
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 6)
	objective_title = _label(Data.text("world.objective"), Palette.regular(), 14, MUTED)
	ov.add_child(objective_title)
	objective_label = _label("", Palette.regular(), 19, TEXT)
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.custom_minimum_size = Vector2(400, 0)
	ov.add_child(objective_label)
	objective_panel.add_child(ov)
	add_child(objective_panel)
	hint = _panel(Vector4(22, 9, 22, 9))
	hint.add_child(_label(Data.text("world2.hint"), Palette.regular(), 18, Color("#C8BFAE")))
	add_child(hint)
	refresh()


func _panel(pad: Vector4) -> PanelContainer:
	var p := PanelContainer.new()
	var s: StyleBoxFlat = WorldUI.dark_box()
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(text: String, f: Font, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Any input brings the hint back.
func poke() -> void:
	_idle = 0.0


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		poke()


func _process(delta: float) -> void:
	if not (Fx.capture_mode and scene != null and scene.frozen):
		_idle += delta
	refresh()


func refresh() -> void:
	if scene == null or region_label == null:
		return
	region_label.text = str(scene.region.get("name", ""))
	# The region card shows the same name in the same corner; the box gives way to it.
	left.modulate.a = 1.0 - (scene.card.modulate.a if scene.card != null else 0.0)
	time_label.text = Data.text("world2.time") % [Data.text("time." + GameState.time_of_day()), GameState.clock_text()]
	var step: Dictionary = QuestLogic.objective(GameState)
	var text: String = str(step.get("objective", ""))
	objective_panel.visible = not text.is_empty()
	objective_label.text = text
	objective_panel.size = objective_panel.get_combined_minimum_size()
	objective_panel.position = Vector2(1920 - 30 - objective_panel.size.x, 26)
	hint.size = hint.get_combined_minimum_size()
	hint.position = Vector2(round((1920 - hint.size.x) / 2.0), 1080 - 30 - hint.size.y)
	hint.modulate.a = clampf(1.0 - (_idle - HINT_IDLE_S) / HINT_FADE_S, 0.0, 1.0)
