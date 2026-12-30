class_name MapPanel
extends SidebarPanel
## Map: the map's name, its subtitle and the time of day; tabs Local | World (LB / RB, Q / E).
##
## Local: the map at 1:1 (Ashford 1120×657, nearest) in a 6 px #3A3530 frame, numbered gold
## pins, the exits with arrows, YOU (projected with the scene's own projection × scale; an
## interior uses its door on the parent map, "(inside)"), the main quest's marker (inside, or
## on the exit toward it), the player's own marker (Z), PLACES and LEGEND on the right, and
## the objectives under the map. A place with no local map (Morlaine House, the world map)
## opens on World with Local greyed. A new local map needs only a localMaps entry.
##
## World: the world overview fitted to the window's width (the one place art is filtered,
## as on the old full map), discovered locations, the quest location, YOU, the route to the
## objective and fast travel to discovered rest points when on the world map.

const WIN := Vector2(1132, 669)
const VIEW := Vector2(1120, 657)
const FRAME: float = 6.0
const RIGHT_X: float = 1132.0 + 12.0
const RIGHT_W: float = 336.0
const SNAP: float = 24.0
const CURSOR_STEP: float = 8.0

var tab_name: String = "local"
var map_id: String = ""
var map: Dictionary = {}
var view: Control
var art: TextureRect
var overlay: Overlay
var right_col: VBoxContainer
var strip: ScrollContainer
var strip_box: VBoxContainer
var tab_buttons: Dictionary[String, Button] = {}
var hints: VBoxContainer
## Snap points in view pixels: [{px, name, id}].
var points: Array[Dictionary] = []
var cursor: Vector2 = Vector2.INF
var player_px: Variant = null
var quest: Dictionary = {}
var _opts: Dictionary = {}


func _init() -> void:
	super._init()
	var frame := ColorRect.new()
	frame.color = Sb.c("map_frame")
	frame.size = WIN
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(frame)
	view = Control.new()
	view.position = Vector2(FRAME, FRAME)
	view.size = VIEW
	view.clip_contents = true
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	view.gui_input.connect(_on_view_input)
	body.add_child(view)
	var bg := ColorRect.new()
	bg.color = Color("#0A0A0D")
	bg.size = VIEW
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_child(bg)
	art = TextureRect.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	view.add_child(art)
	overlay = Overlay.new()
	overlay.panel = self
	overlay.size = VIEW
	view.add_child(overlay)
	right_col = VBoxContainer.new()
	right_col.position = Vector2(RIGHT_X, 0)
	right_col.size = Vector2(RIGHT_W, WIN.y)
	right_col.add_theme_constant_override("separation", 10)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(right_col)
	strip = ScrollContainer.new()
	strip.position = Vector2(0, WIN.y + 20)
	strip.size = Vector2(WIN.x, body.size.y - WIN.y - 20)
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ProfilePanel._style_scrollbar(strip)
	body.add_child(strip)
	strip_box = VBoxContainer.new()
	strip_box.add_theme_constant_override("separation", 8)
	strip_box.custom_minimum_size = Vector2(WIN.x - 14, 0)
	strip.add_child(strip_box)
	hints = VBoxContainer.new()
	hints.add_theme_constant_override("separation", 8)
	hints.position = Vector2(RIGHT_X, WIN.y + 20)
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(hints)


func apply_opts(opts: Dictionary) -> void:
	_opts = opts


func nav_sub() -> String:
	return SidebarLogic.location_name(Router.current)


func refresh() -> void:
	var place: Node = Router.current
	map_id = SidebarData.local_map_id(SidebarLogic.scene_id_of(place))
	map = SidebarData.local_map(map_id)
	var want: String = str(_opts.get("tab", GameState.ui.get("map_tab", "local")))
	_opts = {}
	if map.is_empty():
		want = "world"
	SidebarLogic.mark_map_seen()
	show_tab(want)


func has_local() -> bool:
	return not map.is_empty()


func tab(dir: int) -> void:
	var next: String = "world" if tab_name == "local" else "local"
	if dir != 0 and (next == "world" or has_local()):
		show_tab(next)


func show_tab(t: String) -> void:
	tab_name = "local" if t == "local" and has_local() else "world"
	GameState.ui["map_tab"] = tab_name
	_build_tabs()
	if tab_name == "local":
		_build_local()
	else:
		_build_world()
	_build_strip()
	_build_hints()
	cursor = player_px if player_px is Vector2 else VIEW / 2.0
	overlay.queue_redraw()
	if sidebar != null:
		sidebar.refresh_nav()


func _build_tabs() -> void:
	clear(header_right)
	tab_buttons.clear()
	header_right.add_child(ProfilePanel._cap("LB"))
	for t: String in ["local", "world"]:
		var b := Button.new()
		b.text = Sb.t("sidebar.map.tab." + t)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(100, 48)
		b.add_theme_font_size_override("font_size", 20)
		b.theme_type_variation = &"SbSelectedButton" if t == tab_name else &"SbButton"
		if t == "local" and not has_local():
			b.disabled = true
			b.tooltip_text = Sb.t("sidebar.map.no_local")
			b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.pressed.connect(func() -> void: show_tab(t))
		header_right.add_child(b)
		tab_buttons[t] = b
	header_right.add_child(ProfilePanel._cap("RB"))
	_layout_header()


# --- Local -------------------------------------------------------------------------------

func _clear_chart() -> void:
	art.material = null
	for layer: Node in art.get_children():
		layer.queue_free()


func _build_local() -> void:
	_clear_chart()
	var place: Node = Router.current
	set_header(str(map["title"]), "%s · %s" % [str(map["subtitle"]), Sb.t("time." + GameState.time_of_day())])
	art.texture = load(str(map["image"]))
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.position = Vector2.ZERO
	art.size = art.texture.get_size()
	if map_id == "ashford":
		Apothecary.at("town").pin(art,Vector2(450,311),_track_shop)
	points.clear()
	if map_id == "ashford" and not GameState.flag("ashford_safe"):
		if not GameState.flag("ashford_accepted") or CityHunt.safe(GameState):
			_hunt_pin("captain",CityHunt.CAPTAIN,"Captain of the Watch  ·  The Restless Dead")
		else:
			for z: HuntTerritory in CityHunt.ZONES.values():
				var remaining := z.survivors(GameState).size()
				if remaining:
					_hunt_pin(z.id,z.center,"%s  ·  %d remaining  ·  Follow road" % [z.title,remaining])
	for p: Dictionary in map["places"]:
		points.append({"px": Vector2(float(p["px"][0]), float(p["px"][1])), "name": str(p["name"]), "id": str(int(p["n"]))})
	var pos: Variant = place.hero.sim if place is BakedScene and place.hero != null else null
	var at: Dictionary = SidebarLogic.player_on_map(map_id, SidebarLogic.scene_id_of(place), pos)
	player_px = at.get("px")
	overlay.inside = bool(at.get("inside", false))
	quest = SidebarLogic.quest_marker(map_id)
	clear(right_col)
	right_col.add_child(Sb.caps(Sb.t("sidebar.map.places"), 14))
	var near: int = SidebarLogic.nearest_place(map, player_px) if player_px is Vector2 else -1
	for i: int in map["places"].size():
		var p: Dictionary = map["places"][i]
		right_col.add_child(_list_row(str(int(p["n"])), str(p["name"]), i == near))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 14)
	right_col.add_child(sp)
	right_col.add_child(Sb.caps(Sb.t("sidebar.map.legend"), 14))
	right_col.add_child(_legend_row("you", Sb.t("sidebar.map.legend_you") % _leader_name()))
	right_col.add_child(_legend_row("quest", Sb.t("sidebar.map.legend_quest")))
	right_col.add_child(_legend_row("exit", Sb.t("sidebar.map.legend_exit")))
	right_col.add_child(_legend_row("marker", Sb.t("sidebar.map.legend_marker")))


static func _leader_name() -> String:
	var ids: Array[String] = SidebarLogic.hero_ids()
	return str(Data.hero(ids[0]).get("name", ids[0])) if not ids.is_empty() else ""


func _list_row(n: String, text: String, highlight: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pin := SbMapPin.new(n)
	pin.custom_minimum_size = Vector2(SbMapPin.SIZE, SbMapPin.SIZE)
	row.add_child(pin)
	var l := Sb.label(text, 18, Sb.c("gold_light") if highlight else Sb.c("secondary"), "bold" if highlight else "text")
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	return row


func _legend_row(kind: String, text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sw := LegendSwatch.new()
	sw.kind = kind
	row.add_child(sw)
	var l := Sb.label(text, 18, Sb.c("secondary"))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	return row


# --- World -------------------------------------------------------------------------------

# TODO(design): the prompt names no title for the World tab; "World Map · Discovered lands".
func _build_world() -> void:
	var place: Node = Router.current
	var w2: Dictionary = Data.doc("world2")
	set_header(Sb.t("sidebar.map.world_name"), "%s · %s" % [Sb.t("sidebar.map.world_sub"), Sb.t("time." + GameState.time_of_day())])
	_clear_chart()
	art.texture = Paint.sheet("kingdom")
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.size = Vector2(VIEW.x,VIEW.x*9/16)
	var mat := ShaderMaterial.new()
	mat.shader = KingdomChart.LAND
	mat.set_shader_parameter("kingdom",art.texture)
	mat.set_shader_parameter("survey",KingdomChart.registration())
	mat.set_shader_parameter("extent",Vector2(3840,2160))
	mat.set_shader_parameter("rich",false)
	art.material = mat
	var layer := Node2D.new()
	art.add_child(layer)
	layer.scale = Vector2.ONE*VIEW.x/3840.0
	KingdomChart.decorate(layer,false)
	art.position = Vector2(0, round((VIEW.y - art.size.y) / 2.0))
	points.clear()
	var target: String = SidebarLogic.quest_world_location()
	for l: Dictionary in w2.get("locations", []):
		if not GameState.is_discovered(str(l["id"])) and str(l["id"]) != target:
			continue
		var c: Array = l["trigger"]["center"]
		points.append({"px": world_px(Vector3(float(c[0]), float(c[1]), float(c[2]) if c.size() > 2 else 0.0)),
			"name": str(l["name"]), "id": str(l["id"]), "rest": bool(l.get("rest", false)),
			"discovered": GameState.is_discovered(str(l["id"])), "quest": str(l["id"]) == target})
	var anchor: Vector3 = SidebarLogic.world_anchor(place)
	player_px = world_px(anchor) if anchor != Vector3.INF else null
	overlay.inside = false
	quest = {}
	var step: Dictionary = QuestLogic.objective(GameState)
	if not target.is_empty():
		for p: Dictionary in points:
			if p["id"] == target:
				quest = {"px": p["px"], "label": p["name"], "inside": true, "objective": str(step.get("objective", ""))}
	overlay.route = _route(place, w2)
	clear(right_col)
	right_col.add_child(Sb.caps(Sb.t("sidebar.map.discovered"), 14))
	var near: String = _nearest_point(player_px) if player_px is Vector2 else ""
	var n: int = 0
	for p: Dictionary in points:
		if not p["discovered"]:
			continue
		n += 1
		right_col.add_child(_list_row(str(n), str(p["name"]), p["id"] == near))
		p["n"] = str(n)
	if n == 0:
		right_col.add_child(Sb.label(Sb.t("sidebar.map.none_yet"), 17, Sb.c("muted")))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 14)
	right_col.add_child(sp)
	right_col.add_child(Sb.caps(Sb.t("sidebar.map.legend"), 14))
	right_col.add_child(_legend_row("you", Sb.t("sidebar.map.legend_you") % _leader_name()))
	right_col.add_child(_legend_row("quest", Sb.t("sidebar.map.legend_quest")))
	right_col.add_child(_legend_row("marker", Sb.t("sidebar.map.legend_marker")))
	if _manor_node(place) != "":
		var b := Button.new()
		b.text = Sb.t("sidebar.map.house_plan")
		b.theme_type_variation = &"SbButton"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(RIGHT_W - 20, 48)
		b.pressed.connect(open_house_plan)
		right_col.add_child(b)


## A world point → World-tab view pixels.
func world_px(p: Vector3) -> Vector2:
	return bg_to_view(World2Rules.project(p))


## The dotted route to the objective (world map only), in view pixels.
func _route(place: Node, w2: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not (place is WorldScene):
		return out
	var l: Dictionary = World2MapScreen.objective_location_of(w2)
	if l.is_empty():
		return out
	var from := Vector2(place.hero.sim.x, place.hero.sim.y)
	var p: PackedVector2Array = place.grid.weighted_path(from, place.arrival_point(l), place.body_radius)
	if p.is_empty():
		return out
	p.insert(0, from)
	for q: Vector2 in p:
		out.append(world_px(Vector3(q.x, q.y, place.grid.floor_at(q.x, q.y))))
	return out


func _nearest_point(px: Vector2) -> String:
	var best: String = ""
	var best_d: float = INF
	for p: Dictionary in points:
		var d: float = px.distance_squared_to(p["px"])
		if p.get("discovered", true) and d < best_d:
			best_d = d
			best = str(p["id"])
	return best


static func _manor_node(place: Node) -> String:
	if place is FlatScene:
		return str(place.get("manor_node"))
	return ""


func open_house_plan() -> void:
	var place: Node = Router.current
	var node: String = _manor_node(place)
	if node.is_empty() or sidebar == null:
		return
	sidebar.close()
	ManorMap.open(place.ui, node)


# --- objectives and hints ----------------------------------------------------------------

func _build_strip() -> void:
	clear(strip_box)
	var q: Dictionary = QuestLogic.main_quest(GameState)
	if not q.is_empty():
		var step: Dictionary = QuestLogic.current_step(GameState, str(q["id"]))
		strip_box.add_child(_objective_row(Sb.t("sidebar.map.main_quest") + " · " + str(q.get("title", "")),
			str(step.get("objective", "")), true))
	for side: Dictionary in Data.quests():
		if side.get("kind", "") != "side":
			continue
		var st: Dictionary = QuestLogic.current_step(GameState, str(side["id"]))
		if st.is_empty():
			continue
		strip_box.add_child(_objective_row(Sb.t("sidebar.map.side_quest") + " · " + str(side.get("title", "")),
			(CityHunt.progress(GameState)+"   ·   "+str(st.objective)) if side.id == CityHunt.ID else str(st.get("objective", "")), false))


func _objective_row(head: String, text: String, main: bool) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Sb.box("SbCard"))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	if main:
		var bang := SbBadge.new("quest")
		bang.custom_minimum_size = Vector2(36, 36)
		bang.size = Vector2(36, 36)
		bang.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bang)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(Sb.caps(head, 14 if main else 12, Sb.c("gold") if main else Sb.c("label"), 3))
	var t := Sb.label(text, 22 if main else 17, Sb.c("ink") if main else Sb.c("secondary"))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(WIN.x - 120, 0)
	col.add_child(t)
	row.add_child(col)
	return box


func _build_hints() -> void:
	clear(hints)
	if tab_name == "local" and map_id == "ashford" and not GameState.flag("ashford_safe"):
		hints.add_child(SbKeyCap.hint(["Enter"],"Follow quest pin"))
	hints.add_child(SbKeyCap.hint(["Z"], Sb.t("sidebar.map.set_marker")))
	if tab_name == "world" and Router.current is WorldScene:
		hints.add_child(SbKeyCap.hint(["Enter"], Sb.t("sidebar.map.travel")))
	hints.add_child(SbKeyCap.hint(["X"], Sb.t("sidebar.back")))


# --- cursor and markers ------------------------------------------------------------------

func enter_focus() -> void:
	super.enter_focus()
	if cursor == Vector2.INF:
		cursor = VIEW / 2.0
	overlay.queue_redraw()


func leave_focus() -> void:
	super.leave_focus()
	overlay.queue_redraw()


## The snap point within SNAP px of the cursor, or {}.
func snapped_point() -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = SNAP
	for p: Dictionary in points:
		var d: float = cursor.distance_to(p["px"])
		if d <= best_d:
			best_d = d
			best = p
	return best


func handle(event: InputEvent) -> bool:
	var d: Vector2i = SidebarPanel.dir_of(event)
	if d != Vector2i.ZERO:
		move_cursor(Vector2(d) * CURSOR_STEP)
		return true
	if event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		if absf(m.axis_value) > 0.4 and (m.axis == JOY_AXIS_LEFT_X or m.axis == JOY_AXIS_LEFT_Y):
			move_cursor((Vector2(m.axis_value, 0) if m.axis == JOY_AXIS_LEFT_X else Vector2(0, m.axis_value)) * CURSOR_STEP)
			return true
	if SidebarPanel.pressed(event, ["ui_accept", "confirm"]):
		if tab_name == "local" and snapped_point().has("hunt"):
			_track_hunt(snapped_point().hunt)
			return true
		if tab_name == "local" and map_id == "ashford" and snapped_point().get("id","") == "3":
			_track_shop()
			return true
		var k: InputEventKey = event as InputEventKey
		if tab_name == "world" and k != null and k.keycode == KEY_ENTER and _try_travel():
			return true
		toggle_marker()
		return true
	return false


func move_cursor(by: Vector2) -> void:
	cursor = (cursor + by).clamp(Vector2.ZERO, VIEW - Vector2.ONE)
	var p: Dictionary = snapped_point()
	if not p.is_empty() and by.length() <= CURSOR_STEP:
		cursor = p["px"]
	overlay.queue_redraw()


func marker_key() -> String:
	return map_id if tab_name == "local" else "world"


## Background pixels of the map's scene ↔ view pixels (markers are saved in the former).
func view_to_bg(px: Vector2) -> Vector2:
	if tab_name == "local":
		return px / float(map["scale"])
	return (px - art.position) / (VIEW.x / 3840.0)


func bg_to_view(bg: Vector2) -> Vector2:
	if tab_name == "local":
		return bg * float(map["scale"])
	return bg * (VIEW.x / 3840.0) + art.position


func marker_px() -> Variant:
	var m: Variant = GameState.ui.get("map_markers", {}).get(marker_key())
	if m is Array and (m as Array).size() >= 2:
		return bg_to_view(Vector2(float(m[0]), float(m[1])))
	return null


## Z: places the map's one marker at the cursor, or removes it when the cursor is on it.
func toggle_marker() -> void:
	var cur: Variant = marker_px()
	if cur is Vector2 and (cur as Vector2).distance_to(cursor) <= SNAP:
		GameState.ui["map_markers"].erase(marker_key())
	else:
		var bg: Vector2 = view_to_bg(cursor)
		GameState.ui["map_markers"][marker_key()] = [snappedf(bg.x, 0.1), snappedf(bg.y, 0.1)]
	overlay.queue_redraw()


## Enter on a discovered rest point (world map only): travel there after a confirm.
func _hunt_pin(id: String, pos: Vector2, hint: String) -> void:
	var px := SidebarLogic.project_to_map(map,Vector3(pos.x,pos.y,6))
	if id == "park":
		px += Vector2(-45,10) # Keep the monument’s numbered pin visible.
	var current := Router.current
	var selected: bool = current is BakedScene and current.streets != null and current.streets.focus == id
	points.append({"px":px,"name":hint,"id":"hunt_"+id,"hunt":id})
	art.add_child(preload("res://hunt/pin.gd").new(id,hint,px,selected,_track_hunt))


func _track_hunt(id: String) -> void:
	sidebar.close()
	if Router.current is BakedScene and Router.current.streets:
		Router.current.streets.navigate(id)
	else:
		Router.go({"scene":"ashford","spawn":"start","district":id})


func _track_shop() -> void:
	sidebar.close()
	if Router.current is BakedScene and Router.current.scene_id == "ashford":
		Router.current.track_shop()
	else:
		Router.go({"scene":"ashford","spawn":"start","track_shop":true})


func _try_travel() -> bool:
	var place: Node = Router.current
	var p: Dictionary = snapped_point()
	if not (place is WorldScene) or p.is_empty() or not p.get("rest", false) or not p.get("discovered", false):
		return false
	var l: Dictionary = World2Rules.location(place.data, str(p["id"]))
	_travel(place, l)
	return true


func _travel(place: WorldScene, l: Dictionary) -> void:
	var d := ConfirmDialog.new(Sb.t("sidebar.map.travel_q") % str(l["name"]), Data.text("confirm.yes"), Data.text("confirm.no"))
	Router.add_overlay(d)
	if await d.answered:
		sidebar.close()
		place.travel_to(l)


func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if sidebar != null and sidebar.zone != "panel":
			sidebar.set_zone("panel")
		cursor = (event as InputEventMouseButton).position
		move_cursor(Vector2.ZERO)
		if tab_name == "world" and _try_travel():
			return
		toggle_marker()
		view.accept_event()


## Everything drawn over the map: pins, exits, the quest marker, YOU, the marker, the cursor.
class Overlay:
	extends Control
	var panel: MapPanel
	var inside: bool = false
	var route: PackedVector2Array = PackedVector2Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if panel.tab_name == "local":
			_draw_local()
		else:
			_draw_world()
		var m: Variant = panel.marker_px()
		if m is Vector2:
			MapPanel.draw_diamond(self, (m as Vector2).round())
		if panel.player_px is Vector2:
			_draw_you(panel.player_px)
		if panel.has_focus_in:
			_draw_cursor()

	func _draw_local() -> void:
		var q: Dictionary = panel.quest
		for e: Dictionary in panel.map["exits"]:
			if str(e["id"]) == str(q.get("exit", "-")):
				continue
			_exit_tag(Vector2(float(e["px"][0]), float(e["px"][1])), str(e["label"]), str(e["side"]), false)
		for p: Dictionary in panel.map["places"]:
			_pin(Vector2(float(p["px"][0]), float(p["px"][1])), str(int(p["n"])))
		if q.has("px"):
			if q.get("inside", false):
				_quest_inside(q["px"], str(q["label"]))
			else:
				_exit_tag(q["px"], str(q["label"]), str(q.get("side", "right")), true)

	func _draw_world() -> void:
		var carry: float = 0.0
		for i: int in range(1, route.size()):
			var a: Vector2 = route[i - 1]
			var b: Vector2 = route[i]
			var l: float = a.distance_to(b)
			var s: float = carry
			while s < l:
				var p: Vector2 = a.lerp(b, s / l).round()
				draw_rect(Rect2(p - Vector2(2, 2), Vector2(5, 5)), Color(0, 0, 0, 0.5))
				draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), Color("#F2C24E"))
				s += 9.0
			carry = s - l
		for p: Dictionary in panel.points:
			if not p.get("discovered", false):
				continue
			_pin(p["px"], str(p.get("n", "")))
		if panel.quest.has("px"):
			_quest_inside(panel.quest["px"], str(panel.quest["label"]))

	func _pin(px: Vector2, n: String) -> void:
		var r := Rect2((px - Vector2(14, 14)).round(), Vector2(28, 28))
		draw_rect(r, Sb.c("outline"))
		draw_rect(r.grow(-3), Sb.c("gold"))
		var f: Font = Sb.font("bold")
		var w: float = f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string(f, r.position + Vector2(round((28 - w) / 2.0), 20), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Sb.c("outline"))

	## An exit's tag: the label in a dark box with an arrow pointing out of the map. A quest
	## exit has a red border and the red "!" at the edge, the label inward.
	func _exit_tag(px: Vector2, text: String, side: String, is_quest: bool) -> void:
		var f: Font = Sb.font("text")
		var tw: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var w: float = tw + 24.0 + (0.0 if is_quest else 22.0)
		var h: float = 32.0
		var x: float
		if is_quest:
			var bang := Rect2((px - Vector2(14, 14)).round(), Vector2(28, 28))
			x = bang.position.x - 10.0 - w if side == "right" else bang.end.x + 10.0
			_bang(bang)
		else:
			x = px.x + 20.0 - w if side == "right" else px.x - 20.0
		var r := Rect2(Vector2(x, px.y - h / 2.0).round(), Vector2(w, h))
		r.position = r.position.clamp(Vector2(4, 4), panel.VIEW - r.size - Vector2(4, 4))
		draw_rect(r, Sb.c("quest") if is_quest else Sb.c("outline"))
		draw_rect(r.grow(-2), Color("#0D0C11"))
		var tx: float = r.position.x + 12.0
		if not is_quest:
			var g: Texture2D = Sb.glyph("arrow_left" if side == "left" else "arrow_right")
			var gs: Vector2 = g.get_size() * Sb.GLYPH_SCALE
			var gx: float = r.position.x + 10.0 if side == "left" else r.end.x - 10.0 - gs.x
			draw_texture_rect(g, Rect2(Vector2(gx, round(r.get_center().y - gs.y / 2.0)), gs), false, Sb.c("ink"))
			if side == "left":
				tx += gs.x + 8.0
		draw_string(f, Vector2(round(tx), round(r.position.y + 22)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Sb.c("ink"))

	func _bang(r: Rect2) -> void:
		draw_rect(r, Sb.c("outline"))
		draw_rect(r.grow(-3), Sb.c("quest"))
		var f: Font = Sb.font("bold")
		var w: float = f.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(f, r.position + Vector2(round((r.size.x - w) / 2.0), 21), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Sb.c("ink"))

	## A quest target inside the map: the "!" with its label beside it, away from the edge.
	func _quest_inside(px: Vector2, text: String) -> void:
		var bang := Rect2((px - Vector2(14, 14)).round(), Vector2(28, 28))
		_bang(bang)
		var f: Font = Sb.font("text")
		var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 24.0
		var right: bool = px.x < panel.VIEW.x / 2.0
		var r := Rect2(Vector2(bang.end.x + 8.0 if right else bang.position.x - 8.0 - w, px.y - 16.0).round(), Vector2(w, 32))
		r.position = r.position.clamp(Vector2(4, 4), panel.VIEW - r.size - Vector2(4, 4))
		draw_rect(r, Sb.c("quest"))
		draw_rect(r.grow(-2), Color("#0D0C11"))
		draw_string(f, r.position + Vector2(12, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Sb.c("ink"))

	## YOU: a light flag with a pointer over a 14 px red square with an ink border.
	func _draw_you(px: Vector2) -> void:
		var p: Vector2 = px.round()
		draw_rect(Rect2(p - Vector2(7, 7), Vector2(14, 14)), Sb.c("ink"))
		draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Sb.c("quest"))
		var text: String = Sb.t("sidebar.map.you") + (" " + Sb.t("sidebar.map.inside") if inside else "")
		var f: Font = Sb.font("bold")
		var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0
		var r := Rect2(Vector2(round(p.x - w / 2.0), p.y - 44), Vector2(w, 26))
		draw_rect(r.grow(2), Sb.c("outline"))
		draw_rect(r, Sb.c("ink"))
		draw_colored_polygon(PackedVector2Array([Vector2(p.x - 6, r.end.y), Vector2(p.x + 6, r.end.y), Vector2(p.x, r.end.y + 8)]), Sb.c("ink"))
		draw_string(f, r.position + Vector2(8, 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Sb.c("outline"))

	func _draw_cursor() -> void:
		var c: Vector2 = panel.cursor.round()
		var gold: Color = Sb.c("gold_light")
		for r: Rect2 in [Rect2(-17, -2, 12, 5), Rect2(6, -2, 12, 5), Rect2(-2, -17, 5, 12), Rect2(-2, 6, 5, 12)]:
			draw_rect(Rect2(c + r.position, r.size), Sb.c("outline"))
		draw_rect(Rect2(c + Vector2(-16, -1), Vector2(10, 3)), gold)
		draw_rect(Rect2(c + Vector2(7, -1), Vector2(10, 3)), gold)
		draw_rect(Rect2(c + Vector2(-1, -16), Vector2(3, 10)), gold)
		draw_rect(Rect2(c + Vector2(-1, 7), Vector2(3, 10)), gold)
		var p: Dictionary = panel.snapped_point()
		if p.is_empty():
			return
		var text: String = str(p["name"])
		var f: Font = Sb.font("text")
		var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 24.0
		var r := Rect2(Vector2(c.x + 22, c.y - 44), Vector2(w, 32))
		r.position = r.position.clamp(Vector2(4, 4), panel.VIEW - r.size - Vector2(4, 4))
		draw_rect(r, Sb.c("gold_dark"))
		draw_rect(r.grow(-2), Color("#0D0C11"))
		draw_string(f, r.position + Vector2(12, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Sb.c("ink"))


## The player's marker: a gold diamond with a dark rim.
static func draw_diamond(ci: CanvasItem, p: Vector2) -> void:
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -14), p + Vector2(11, 0), p + Vector2(0, 14), p + Vector2(-11, 0)]), Sb.c("outline"))
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -10), p + Vector2(7, 0), p + Vector2(0, 10), p + Vector2(-7, 0)]), Sb.c("gold"))
	ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -10), p + Vector2(0, 0), p + Vector2(-7, 0)]), Sb.c("gold_light"))


## A legend swatch (28×28): YOU, the quest "!", an exit arrow or the marker diamond.
class LegendSwatch:
	extends Control
	var kind: String = ""

	func _init() -> void:
		custom_minimum_size = Vector2(28, 28)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		match kind:
			"you":
				draw_rect(Rect2(7, 7, 14, 14), Sb.c("ink"))
				draw_rect(Rect2(9, 9, 10, 10), Sb.c("quest"))
			"quest":
				draw_rect(Rect2(2, 2, 24, 24), Sb.c("outline"))
				draw_rect(Rect2(5, 5, 18, 18), Sb.c("quest"))
				draw_string(Sb.font("bold"), Vector2(11, 20), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Sb.c("ink"))
			"exit":
				var g: Texture2D = Sb.glyph("arrow_left")
				draw_texture_rect(g, Rect2(Vector2(8, 3), g.get_size() * Sb.GLYPH_SCALE), false, Sb.c("ink"))
			"marker":
				MapPanel.draw_diamond(self, Vector2(14, 14))
