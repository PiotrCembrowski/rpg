class_name ManorMap
extends Modal
## Morlaine House map (M): Estate / Ground / Upper / Basement tabs over the 640×360 map art
## in a PixelStage. Unvisited rooms sit under a 70% #0B0A0D veil; the current room has a
## pulsing gold outline and a marker at its mapCenter; hovering a visited room names it;
## links (A–F) show as letters once both of their ends have been visited.

const FLOORS: Array[String] = ["estate", "ground", "upper", "basement"]
const VEIL := Color("#0B0A0D", 0.7)
const GOLD := Color("#C9A961")
const TAB_SIZE: int = 32
const LETTER_SIZE: int = 20

var floor_index: int = 0
var current: String = ""
var map_stage: PixelStage
var _art: Sprite2D
var _draw: MapDraw
var _tabs: Array[Label] = []
var _letters: Control
var _hover_box: ExamineBox
var _hover_id: String = ""
var _graph: LocationGraph


## Opens the map over `parent` (a UI Control) on the floor of `node_id`.
static func open(parent: Control, node_id: String) -> ManorMap:
	var m := ManorMap.new()
	m.current = node_id
	parent.add_child(m)
	return m


func _init() -> void:
	super._init(Rect2(0, 0, 0, 0), 0.85)
	panel.visible = false


func _ready() -> void:
	_graph = LocationGraph.shared()
	var f: String = str(_graph.node(current).get("floor", "estate"))
	floor_index = maxi(FLOORS.find(f), 0)
	map_stage = PixelStage.new(Vector2i(640, 360))
	add_child(map_stage)
	_art = Sprite2D.new()
	_art.centered = false
	map_stage.add_to_stage(_art)
	_draw = MapDraw.new()
	_draw.map = self
	map_stage.add_to_stage(_draw)
	_letters = Control.new()
	_letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letters.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_letters)
	_build_tabs()
	var hint := Label.new()
	hint.text = Data.text("map.hint")
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color("#A89F8E"))
	hint.add_theme_color_override("font_shadow_color", Color("#0A0908"))
	hint.position = Vector2(48, 1030)
	add_child(hint)
	_hover_box = ExamineBox.new()
	_hover_box.visible = false
	add_child(_hover_box)
	show_floor(floor_index)


func _build_tabs() -> void:
	var x: float = 48.0
	for i: int in FLOORS.size():
		var l := Label.new()
		l.text = Data.text("map." + FLOORS[i])
		l.add_theme_font_override("font", Palette.bold())
		l.add_theme_font_size_override("font_size", TAB_SIZE)
		l.add_theme_color_override("font_shadow_color", Color("#0A0908"))
		l.add_theme_constant_override("shadow_offset_x", 3)
		l.add_theme_constant_override("shadow_offset_y", 3)
		l.position = Vector2(x, 18)
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		var idx: int = i
		l.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				show_floor(idx))
		add_child(l)
		_tabs.append(l)
		x += Palette.bold().get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAB_SIZE).x + 48.0


func floor_name() -> String:
	return FLOORS[floor_index]


func show_floor(i: int) -> void:
	floor_index = posmod(i, FLOORS.size())
	_art.texture = load(str(Data.manor()["maps"][floor_name()])) as Texture2D
	for t: int in _tabs.size():
		_tabs[t].add_theme_color_override("font_color", GOLD if t == floor_index else Color("#6E6658"))
	_hover_box.close()
	_hover_id = ""
	_place_letters()
	_draw.queue_redraw()


## Nodes drawn on this floor: [{id, rect, centre, visited}].
func rooms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _graph.order:
		var n: Dictionary = _graph.node(id)
		if str(n.get("floor", "")) != floor_name() or not (n.get("mapRect") is Array):
			continue
		var r: Array = n["mapRect"]
		out.append({"id": id, "rect": Rect2(float(r[0]), float(r[1]), float(r[2]) - float(r[0]) + 1.0, float(r[3]) - float(r[1]) + 1.0),
			"centre": Vector2(float(n["mapCenter"][0]), float(n["mapCenter"][1])), "visited": GameState.visited.get(id, false)})
	return out


## Link letters (A, B1 … F) whose two ends have both been visited, at each end on this floor.
## TODO(design): "discovered" is read as both ends visited.
func letters() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in Data.manor().get("links", []):
		var id: String = str(l["id"])
		if id.length() > 2:
			continue
		var a: String = str(l["a"])
		var b: String = str(l["b"])
		if not (GameState.visited.get(a, false) and GameState.visited.get(b, false)):
			continue
		for end: String in [a, b]:
			var n: Dictionary = _graph.node(end)
			if str(n.get("floor", "")) == floor_name() and n.get("mapRect") is Array:
				out.append({"id": id, "at": Vector2(float(n["mapRect"][0]) + 3.0, float(n["mapRect"][1]) + 2.0)})
	return out


func _place_letters() -> void:
	for c: Node in _letters.get_children():
		c.queue_free()
	await get_tree().process_frame  # the stage lays out on its first frame
	for e: Dictionary in letters():
		var l := Label.new()
		l.text = e["id"]
		l.add_theme_font_override("font", Palette.bold())
		l.add_theme_font_size_override("font_size", LETTER_SIZE)
		l.add_theme_color_override("font_color", GOLD)
		l.add_theme_color_override("font_shadow_color", Color("#0A0908"))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.position = map_stage.stage_to_ui(e["at"]).round()
		_letters.add_child(l)


func _process(_delta: float) -> void:
	_draw.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var p: Vector2 = map_stage.ui_to_stage(event.position)
		var hit: String = ""
		var hit_rect := Rect2()
		for r: Dictionary in rooms():
			if r["visited"] and (r["rect"] as Rect2).has_point(p):
				hit = r["id"]
				hit_rect = r["rect"]
		if hit != _hover_id:
			_hover_id = hit
			if hit.is_empty():
				_hover_box.close()
			else:
				var a: Vector2 = map_stage.stage_to_ui(hit_rect.position)
				var b: Vector2 = map_stage.stage_to_ui(hit_rect.end)
				_hover_box.show_at(_graph.name_of(hit), Rect2(a, b - a), map_stage.stage_rect_ui())
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map") or event.is_action_pressed("cancel") or event.is_action_pressed("menu"):
		close()
	elif event.is_action_pressed("move_right") or event.is_action_pressed("next_target"):
		show_floor(floor_index + 1)
	elif event.is_action_pressed("move_left") or event.is_action_pressed("prev_target"):
		show_floor(floor_index - 1)
	else:
		return
	get_viewport().set_input_as_handled()


## Veils, the current room's outline and marker, drawn in stage pixels.
class MapDraw extends Node2D:
	var map: ManorMap
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta

	func _draw() -> void:
		for r: Dictionary in map.rooms():
			var rect: Rect2 = r["rect"]
			if not r["visited"]:
				draw_rect(rect, ManorMap.VEIL)
			if r["id"] == map.current:
				var pulse: float = 1.0 if Fx.capture_mode else 0.55 + 0.45 * (0.5 + 0.5 * sin(_t * TAU / 1.2))
				var c := Color(ManorMap.GOLD, pulse)
				draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 1), c)
				draw_rect(Rect2(rect.position.x, rect.end.y - 1, rect.size.x, 1), c)
				draw_rect(Rect2(rect.position.x, rect.position.y, 1, rect.size.y), c)
				draw_rect(Rect2(rect.end.x - 1, rect.position.y, 1, rect.size.y), c)
				var m: Vector2 = (r["centre"] as Vector2).round()
				var dark := Color("#0A0908")
				draw_rect(Rect2(m.x - 2, m.y - 2, 5, 5), dark)
				draw_rect(Rect2(m.x - 1, m.y - 1, 3, 3), ManorMap.GOLD)
