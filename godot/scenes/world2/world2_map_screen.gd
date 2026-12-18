class_name World2MapScreen
extends Modal
## The full-map screen (M on the world map, or Map in the pause menu): the overview art
## (the map at half size) fitted to the window with linear filtering — the one place the
## game filters art — under the board's frame (WorldUI: compass, objective, cartouche,
## legend, scroll, scale bar, controls), parchment banners for discovered locations at
## labelScreen × 0.5 with their icons, the "YOU ARE HERE" pin, and a dotted gold route to
## the current objective. A discovered rest point can be travelled to (time, no encounters).

const ROUTE_POINTS: int = 40
const DOT := Color("#F2C24E")
const DOT_SPACING: float = 9.0
const ICON_SIZE: float = 24.0

var scene: WorldScene
var w2: Dictionary
var art: TextureRect
var frame: WorldUI
var route_layer: RouteLayer
var pin_node: YouAreHere
## Map pixels (full size) of the route to the objective, about ROUTE_POINTS of them.
var route: PackedVector2Array = PackedVector2Array()
## {id: Parchment} of the banners shown.
var banners: Dictionary[String, Control] = {}
var selected: String = ""
var _art_rect: Rect2 = Rect2(0, 0, 1920, 1080)


func _init(s: WorldScene) -> void:
	super._init(Rect2(0, 0, 0, 0), 1.0)
	scene = s
	w2 = s.data
	panel.visible = false
	art = TextureRect.new()
	art.texture = load(str(w2["overview"]["image"]))
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	route_layer = RouteLayer.new()
	route_layer.screen = self
	add_child(route_layer)
	frame = WorldUI.new()
	frame.to_ui = map_to_ui
	add_child(frame)
	pin_node = YouAreHere.new()
	pin_node.screen = self
	add_child(pin_node)


func _ready() -> void:
	frame.build_frame(frame_texts())
	var step: Dictionary = QuestLogic.objective(GameState)
	frame.set_objective(str(step.get("objective", "")), str(objective_location().get("name", "")))
	_build_banners()
	frame.actions.chosen.connect(_on_action)
	frame.actions.cancelled.connect(_deselect)
	_layout()
	route = objective_route()
	route_layer.queue_redraw()


## The board's texts (text.json world2.*), for the frame.
static func frame_texts() -> Dictionary:
	var legend: Array = []
	for k: String in ["main_quest", "side_quest", "ancient", "dungeon", "shop", "rest"]:
		legend.append([k, Data.text("world2.legend." + k)])
	return {"title": [Data.text("world2.name"), Data.text("world2.motto")], "legend": legend,
		"flavour": Data.text_list("world2.flavour"),
		"controls": [["Click", Data.text("world2.controls.travel")], ["Q", Data.text("world2.controls.legend")],
			["Tab", Data.text("world2.controls.quests")], ["Esc", Data.text("world2.controls.close")]]}


## The fitted overview's rect in UI units.
func _layout() -> void:
	var tex: Vector2 = art.texture.get_size()
	var box: Vector2 = size if size.x > 0.0 else Vector2(1920, 1080)
	var s: float = minf(box.x / tex.x, box.y / tex.y)
	_art_rect = Rect2((box - tex * s) / 2.0, tex * s)


## A full-size map pixel → UI (the overview is the map × overview.scale).
func map_to_ui(p: Vector2) -> Vector2:
	var k: float = float(w2["overview"]["scale"])
	return _art_rect.position + p * k * (_art_rect.size.x / art.texture.get_size().x)


func objective_location() -> Dictionary:
	return objective_location_of(w2)


## The world2 location of the active quests' current step (world2.json objective), or {}.
static func objective_location_of(w2: Dictionary) -> Dictionary:
	for q: String in w2.get("objective", {}):
		var st: Dictionary = GameState.quests.get(q, {})
		if st.get("state", "") != "active":
			continue
		var step: Dictionary = QuestLogic.current_step(GameState, q)
		var id: String = str(w2["objective"][q].get(str(step.get("id", "")), ""))
		if not id.is_empty():
			return World2Rules.location(w2, id)
	return {}


## The A* path from Aldric to the objective's trigger, resampled to about 40 points.
func objective_route() -> PackedVector2Array:
	var l: Dictionary = objective_location()
	if l.is_empty() or scene == null:
		return PackedVector2Array()
	var from := Vector2(scene.hero.sim.x, scene.hero.sim.y)
	var p: PackedVector2Array = scene.grid.find_path(from, scene.arrival_point(l), scene.body_radius)
	if p.is_empty():
		return PackedVector2Array()
	p.insert(0, from)
	var pts := PackedVector2Array()
	for q: Vector2 in resample(p, ROUTE_POINTS):
		pts.append(World2Rules.project(Vector3(q.x, q.y, scene.grid.floor_at(q.x, q.y))))
	return pts


## n points evenly spaced along a polyline (both ends included).
static func resample(p: PackedVector2Array, n: int) -> PackedVector2Array:
	var total: float = 0.0
	for i: int in range(1, p.size()):
		total += p[i - 1].distance_to(p[i])
	var out := PackedVector2Array()
	if p.size() < 2 or total <= 0.0:
		return p
	var seg: int = 1
	var acc: float = 0.0
	for k: int in n:
		var want: float = total * k / float(n - 1)
		while seg < p.size() - 1 and acc + p[seg - 1].distance_to(p[seg]) < want:
			acc += p[seg - 1].distance_to(p[seg])
			seg += 1
		var l: float = p[seg - 1].distance_to(p[seg])
		out.append(p[seg - 1].lerp(p[seg], clampf((want - acc) / l, 0.0, 1.0) if l > 0.0 else 0.0))
	return out


func _build_banners() -> void:
	var target: String = str(objective_location().get("id", ""))
	for l: Dictionary in w2["locations"]:
		var id: String = str(l["id"])
		if not GameState.is_discovered(id):
			continue
		var at := Vector2(float(l["labelScreen"][0]), float(l["labelScreen"][1]))
		var b: Control = frame.add_banner(str(l["name"]), str(l.get("subtitle", "")), at, str(l.get("kind", "")) == "town")
		b.set_meta("location", id)
		banners[id] = b
		var kinds: Array[String] = []
		if id == target:
			kinds.append("main_quest")
		if l.has("icon") and not kinds.has(str(l["icon"])):
			kinds.append(str(l["icon"]))
		if l.get("shop", false) and not kinds.has("shop"):
			kinds.append("shop")
		if l.get("rest", false):
			kinds.append("rest")
		frame.icon_layer.rows.append({"kinds": kinds, "banner": b, "size": ICON_SIZE, "at": Vector2.ZERO})


func _process(_delta: float) -> void:
	_layout()
	for r: Dictionary in frame.icon_layer.rows:
		var b: Control = r["banner"]
		r["at"] = b.position + Vector2(b.size.x + 8.0, (b.size.y - ICON_SIZE) / 2.0)
	pin_node.queue_redraw()
	route_layer.queue_redraw()


func location_at(ui_p: Vector2) -> String:
	for id: String in banners:
		if banners[id].get_global_rect().has_point(ui_p):
			return id
	return ""


## Lines of the info panel: examine text, rest/shop, the travel time from here.
func info_lines(l: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if l.has("examine"):
		out.append(str(l["examine"]))
	if l.get("rest", false):
		out.append(Data.text("world.status.rest"))
	if l.get("shop", false):
		out.append(Data.text("world.status.shop"))
	var h: float = travel_hours(l)
	if h >= 0.0 and l.get("rest", false):
		out.append(Data.text("world2.travel_time") % TimeOfDay.duration_text(h))
	elif h < 0.0:
		out.append(Data.text("world2.no_route"))
	return out


## Hours on foot from Aldric to a location (−1 when there is no way).
func travel_hours(l: Dictionary) -> float:
	var from := Vector2(scene.hero.sim.x, scene.hero.sim.y)
	var p: PackedVector2Array = scene.grid.find_path(from, scene.arrival_point(l), scene.body_radius)
	if p.is_empty():
		return -1.0
	return BakedRules.WalkGrid.path_length(from, p) * float(w2["time"]["hoursPerUnit"])


func select(id: String) -> void:
	selected = id
	var l: Dictionary = World2Rules.location(w2, id)
	var choices: Array[String] = []
	if l.get("rest", false) and travel_hours(l) >= 0.0:
		choices.append(Data.text("world2.travel"))
		choices.append(Data.text("world2.leave"))
	var at := Vector2(float(l["labelScreen"][0]), float(l["labelScreen"][1]))
	# Beside the banner and its icon row, not over them (the banner is centred on labelScreen).
	var gap: float = 56.0
	if banners.has(id):
		gap = banners[id].size.x / 2.0 + 16.0
		for r: Dictionary in frame.icon_layer.rows:
			if r["banner"] == banners[id]:
				for kind: String in r["kinds"]:
					gap += (40.0 if kind == "main_quest" else float(r["size"])) + WorldUI.ICON_GAP
	frame.show_info(l, info_lines(l), at, choices, gap)


func _deselect() -> void:
	selected = ""
	frame.hide_info()


func _on_action(i: int) -> void:
	if i == 0 and not selected.is_empty():
		var l: Dictionary = World2Rules.location(w2, selected)
		close()
		scene.travel_to(l)
	else:
		_deselect()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id: String = location_at(event.global_position)
		if not id.is_empty():
			select(id)
		elif not frame.info.get_global_rect().has_point(event.global_position):
			_deselect()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or event.is_action_pressed("map"):
		get_viewport().set_input_as_handled()
		if not selected.is_empty() and event.is_action_pressed("menu"):
			_deselect()
		else:
			close()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Q:
		frame.toggle_legend()
		get_viewport().set_input_as_handled()


## The dotted gold route, in UI units.
class RouteLayer:
	extends Control
	var screen: World2MapScreen

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var pts: PackedVector2Array = screen.route
		if pts.size() < 2:
			return
		var ui := PackedVector2Array()
		for p: Vector2 in pts:
			ui.append(screen.map_to_ui(p))
		var carry: float = 0.0
		for i: int in range(1, ui.size()):
			var a: Vector2 = ui[i - 1]
			var b: Vector2 = ui[i]
			var l: float = a.distance_to(b)
			var s: float = carry
			while s < l:
				var q: Vector2 = a.lerp(b, s / l).round()
				draw_rect(Rect2(q - Vector2(2, 2), Vector2(5, 5)), Color(0, 0, 0, 0.5))
				draw_rect(Rect2(q - Vector2(1.5, 1.5), Vector2(3, 3)), DOT)
				s += DOT_SPACING
			carry = s - l


## The "YOU ARE HERE" pin: Aldric's idle frame (×3, nearest) in a gold-rimmed frame with a
## pointer down to his map point, and the label under it.
class YouAreHere:
	extends Control
	var screen: World2MapScreen

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var h: BakedActor = screen.scene.hero
		var at: Vector2 = screen.map_to_ui(World2Rules.project(h.sim)).round()
		var box := Rect2(at + Vector2(-28, -76), Vector2(56, 56))
		draw_rect(box.grow(4), Color("#1A1208"))
		draw_rect(box.grow(2), Color("#C9A961"))
		draw_rect(box, Color("#141016"))
		draw_colored_polygon(PackedVector2Array([at + Vector2(-8, -18), at + Vector2(8, -18), at]), Color("#C9A961"))
		var tex: Texture2D = h.anims.frame("idle", "s", 0.0) if h.anims != null else null
		if tex != null:
			var s: Vector2 = tex.get_size() * 2.0
			draw_texture_rect(tex, Rect2(box.get_center() - s / 2.0, s), false)
		var f: Font = Palette.bold()
		var text: String = Data.text("world.you_are_here")
		var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var p := Vector2(round(at.x - w / 2.0), at.y + 18)
		draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color.BLACK)
		draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, DOT)
