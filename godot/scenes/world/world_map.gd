class_name WorldMap
extends Place
## The world map (section 11): a 1920×1080 stage with the art at 1:1, light flicker,
## water shimmer and bats, the objective route and the player token; travel along the
## road graph with game time, encounters on dangerous roads, and arrival into scenes.

const STAGE := Vector2i(1920, 1080)
## The Knight's walk cycle runs this much faster on the map than in town, where his feet
## keep pace with the ground; on the map he covers ground at an abstract pace.
# TODO(design): 1.5× the flat-scene cycle (12 frames a second) at 120 px/s.
const TOKEN_STEP_RATE: float = 1.5
const PICK_RADIUS: float = 26.0
const FLICKER_STRENGTH: float = 0.10
const FLICKER_AMOUNT: float = 0.40
const RED_PERIOD: float = 3.2
const AMBUSH_SECONDS: float = 1.2

var world: Dictionary = {}
var graph: WorldGraph
var fx: WorldStageFx
var wui: WorldUI
var shimmer: ColorRect
var glows: Array[Dictionary] = []  # {rect, mat, kind, i}
var current: String = ""
var selected: String = ""
var token: Vector2 = Vector2.ZERO
var travelling: bool = false
var frozen: bool = false
var art_only: bool = false
var rng := RandomNumberGenerator.new()
## The route being travelled: {from, to, pts, s, legs: [{edge, from, to, start, end, rolled, timed}]}
var trip: Dictionary = {}
var _t: float = 0.0
var _hover: String = ""
var _acting: bool = false


func enter(t: Dictionary) -> void:
	super.enter(t)
	world = Data.world()
	graph = WorldGraph.shared()
	art_only = bool(t.get("art_only", false))
	rng.seed = int(t.get("seed", Time.get_ticks_usec()))
	if Fx.capture_mode:
		rng.seed = 1
	make_stage(STAGE)
	_build_stage()
	current = str(t.get("world", world.get("playerStart", "ashford")))
	if not graph.selectable(current):
		current = str(world.get("playerStart", "ashford"))
	token = graph.arrival_point(current, str(t.get("road", "")))
	if not art_only:
		wui = WorldUI.new()
		wui.map = self
		wui.stage = stage
		ui.add_child(wui)
		wui.build(world, graph)
		_place_icons()
	if t.get("travel") is Dictionary:
		_resume(t["travel"])
	_refresh()
	_update_location()


func arrived() -> void:
	if not trip.is_empty():
		travelling = true


func freeze_for_capture() -> void:
	frozen = true


func allows_autosave() -> bool:
	return not travelling and trip.is_empty()


func allows_save() -> bool:
	return allows_autosave() and GameState.busy_reason.is_empty()


## The pause menu offers Rest at a rest node when the token stands still.
func can_rest() -> bool:
	return allows_save() and bool(graph.node(current).get("rest", false)) if graph != null and not current.is_empty() else false


func return_target() -> Dictionary:
	var r: Dictionary = {"world": current}
	if not trip.is_empty():
		r["travel"] = {"from": trip["from"], "to": trip["to"], "s": trip["s"]}
	return r


# --- building ----------------------------------------------------------------

func _build_stage() -> void:
	var bg := Sprite2D.new()
	bg.name = "Art"
	bg.centered = false
	bg.texture = load(str(world["image"]))
	stage.add_to_stage(bg)
	if art_only:
		return
	shimmer = ColorRect.new()
	shimmer.name = "WaterShimmer"
	shimmer.size = Vector2(STAGE)
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/water_shimmer.gdshader")
	sm.set_shader_parameter("mask", load(str(world["waterMask"])))
	shimmer.material = sm
	shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_to_stage(shimmer)
	var amb: Dictionary = world.get("ambient", {})
	var i: int = 0
	for l: Dictionary in amb.get("lights", []):
		i += 1
		if str(l["kind"]) == "cold":
			continue
		var r: float = float(l["radius"])
		var rect := ColorRect.new()
		rect.size = Vector2(r * 2.0, r * 2.0)
		rect.position = (Vector2(float(l["at"][0]), float(l["at"][1])) - Vector2(r, r)).round()
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/dither_glow.gdshader")
		m.set_shader_parameter("center", Vector2(r, r))
		m.set_shader_parameter("radius", Vector2(r, r))
		m.set_shader_parameter("color", Color(str(l["color"])))
		m.set_shader_parameter("strength", FLICKER_STRENGTH)
		rect.material = m
		stage.add_to_stage(rect)
		glows.append({"mat": m, "kind": str(l["kind"]), "i": i})
	fx = WorldStageFx.new()
	fx.name = "Fx"
	stage.add_to_stage(fx)
	fx.setup(amb, 7)


## Icons per node: the quest icon from the quest state, then the node's type icon, a shop
## coin and a rest flame. Placed at iconsAt, else in a row under the banner or label.
func _place_icons() -> void:
	var quest: Dictionary = quest_icons()
	wui.icon_layer.rows.clear()
	for id: String in graph.order:
		var n: Dictionary = graph.node(id)
		var kinds: Array[String] = []
		if quest.has(id):
			kinds.append(quest[id])
		var own: String = str(n.get("icon", "")) if n.get("icon") != null else ""
		if own in ["location", "dungeon", "shop"] and not kinds.has(own):
			kinds.append(own)
		if n.get("shop", false) and not kinds.has("shop"):
			kinds.append("shop")
		if n.get("rest", false):
			kinds.append("rest")
		if kinds.is_empty():
			continue
		var size: float = 28.0 if n.get("banner") is Array else 26.0
		var at: Vector2
		if n.get("iconsAt") is Array:
			at = Vector2(float(n["iconsAt"][0]), float(n["iconsAt"][1]))
		else:
			var w: float = 0.0
			for k: String in kinds:
				w += (40.0 if k == "main_quest" else size) + WorldUI.ICON_GAP
			w -= WorldUI.ICON_GAP
			var below: Vector2 = _caption_bottom(id)
			at = Vector2(below.x - w / 2.0, below.y + 6.0)
		wui.icon_layer.rows.append({"kinds": kinds, "at": at, "size": size})


## The bottom centre (stage) of a node's banner or label.
func _caption_bottom(id: String) -> Vector2:
	for p: Dictionary in wui.pinned:
		var c: Control = p["node"]
		if c.has_meta("node") and c.get_meta("node") == id:
			var top_left: Vector2 = p["at"] - c.size * Vector2(p["anchor"])
			return top_left + Vector2(c.size.x / 2.0, c.size.y)
	return graph.at(id)


## node id -> "main_quest" / "side_quest" for the active quests' current markers.
func quest_icons() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for q: Dictionary in Data.quests():
		var step: Dictionary = QuestLogic.current_step(GameState, str(q["id"]))
		var node_id: String = marker_node(step)
		if not node_id.is_empty() and not out.has(node_id):
			out[node_id] = "main_quest" if q.get("kind", "") == "main" else "side_quest"
	return out


## The world node a quest step points at: marker.world, or the node that enters the
## manor for marker.manor.
func marker_node(step: Dictionary) -> String:
	var m: Dictionary = step.get("marker", {})
	if m.has("world"):
		return str(m["world"])
	if m.has("manor"):
		for id: String in graph.order:
			if graph.node(id).get("enter", {}) is Dictionary and graph.node(id).get("enter", {}).has("manorNode"):
				return id
	return ""


# --- per frame ---------------------------------------------------------------

func _process(delta: float) -> void:
	if art_only:
		return
	if not frozen:
		_t += delta
	_animate()
	if travelling and not frozen:
		_step_trip(delta)
	_refresh_stage()


func _animate() -> void:
	(shimmer.material as ShaderMaterial).set_shader_parameter("t", _t)
	shimmer.visible = not frozen
	for g: Dictionary in glows:
		var k: float = 1.0
		if not frozen:
			if g["kind"] == "red":
				k = 1.0 + FLICKER_AMOUNT * sin(TAU * _t / RED_PERIOD + float(g["i"]))
			else:
				k = 1.0 + FLICKER_AMOUNT * BakedRules.flicker_noise(int(g["i"]), _t)
		(g["mat"] as ShaderMaterial).set_shader_parameter("strength", FLICKER_STRENGTH * k)
	fx.t = _t
	fx.show_bats = not frozen


func _refresh_stage() -> void:
	fx.token_at = token
	fx.token_walking = travelling and not frozen
	fx.selected_at = graph.at(selected) if not selected.is_empty() and selected != current else Vector2.INF
	fx.queue_redraw()
	if wui != null:
		wui.place_you_are_here(fx.token_rect())


## Objective text, the route to it and the icons.
func _refresh() -> void:
	if art_only:
		return
	var step: Dictionary = QuestLogic.objective(GameState)
	var target: String = marker_node(step)
	var text: String = str(step.get("objective", world.get("ui", {}).get("objectiveDefault", "")))
	wui.set_objective(text, str(graph.node(target).get("name", "")) if not target.is_empty() else "")
	fx.route = PackedVector2Array()
	if not travelling and trip.is_empty() and not target.is_empty() and target != current:
		fx.route = graph.route_points(current, target)
		if not fx.route.is_empty():
			fx.route[0] = token
	_place_icons()


func _update_location() -> void:
	GameState.location = {"kind": "world", "world_node": current, "name": str(graph.node(current).get("name", current))}


# --- selection and input -----------------------------------------------------------

func node_at(stage_p: Vector2) -> String:
	var best: String = ""
	var best_d: float = PICK_RADIUS
	for id: String in graph.selectable_ids():
		var d: float = graph.at(id).distance_to(stage_p)
		if d < best_d:
			best_d = d
			best = id
	if best.is_empty() and wui != null:
		for p: Dictionary in wui.pinned:
			var c: Control = p["node"]
			if c.has_meta("node") and graph.selectable(str(c.get_meta("node"))) and c.get_global_rect().has_point(stage.stage_to_ui(stage_p)):
				return str(c.get_meta("node"))
	return best


func select(id: String) -> void:
	selected = id
	if id.is_empty():
		wui.hide_info()
		return
	_show_info(id)


func info_lines(id: String) -> PackedStringArray:
	var n: Dictionary = graph.node(id)
	var out := PackedStringArray()
	if n.has("examine"):
		out.append(str(n["examine"]))
	if id == current:
		out.append("[color=#F2C24E]%s[/color]" % Data.text("world.here"))
	else:
		var r: Array[Dictionary] = graph.route(current, id)
		if r.is_empty():
			out.append(Data.text("world.no_way"))
		else:
			var danger: int = 0
			for leg: Dictionary in r:
				danger = maxi(danger, int(leg["edge"]["danger"]))
			out.append(Data.text("world.travel_time") % WorldGraph.hours_text(graph.route_hours(current, id)))
			out.append("%s  {skulls:%d}" % [Data.text("world.danger"), danger])
	var quest: Dictionary = quest_icons()
	if quest.get(id, "") == "main_quest":
		out.append("[color=#F2C24E]%s[/color]" % Data.text("world.status.main"))
	elif quest.get(id, "") == "side_quest":
		out.append("[color=#6FB4E8]%s[/color]" % Data.text("world.status.side"))
	if n.get("rest", false):
		out.append(Data.text("world.status.rest"))
	if n.get("shop", false):
		out.append(Data.text("world.status.shop"))
	if id != current and not graph.route(current, id).is_empty():
		out.append("[color=#A89F8E]%s[/color]" % Data.text("world.travel_hint"))
	return out


func _show_info(id: String, choices: Array[String] = []) -> void:
	await wui.show_info(graph.node(id), info_lines(id), graph.at(id), choices)


func _unhandled_input(event: InputEvent) -> void:
	if _acting and event.is_action_pressed("interact") and wui.actions.visible:
		wui.actions.chosen.emit(wui.actions.selected)  # E confirms the arrival actions too
		get_viewport().set_input_as_handled()
		return
	if art_only or frozen or Router.busy or travelling or _acting or _modal_open():
		return
	if event is InputEventMouseMotion:
		var id: String = node_at(stage.ui_to_stage(event.position))
		if id != _hover:
			_hover = id
			Cursors.use("examine" if not id.is_empty() else "default")
			if not id.is_empty():
				_show_info(id)
			elif selected.is_empty():
				wui.hide_info()
			else:
				_show_info(selected)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id: String = node_at(stage.ui_to_stage(event.position))
		if not id.is_empty():
			if id == selected:
				travel_to(id)
			else:
				select(id)
			get_viewport().set_input_as_handled()
		return
	var dir := Vector2.ZERO
	for pair: Array in [["move_left", Vector2.LEFT], ["move_right", Vector2.RIGHT], ["move_up", Vector2.UP], ["move_down", Vector2.DOWN]]:
		if event.is_action_pressed(pair[0]):
			dir = pair[1]
	if dir != Vector2.ZERO:
		var from: String = selected if not selected.is_empty() else current
		var to: String = graph.neighbour_toward(from, dir)
		if not to.is_empty():
			select(to)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		travel_to(selected if not selected.is_empty() else current)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel") and not selected.is_empty():
		select("")
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Q:
		wui.toggle_legend()
		get_viewport().set_input_as_handled()


func _modal_open() -> bool:
	for c: Node in ui.get_children():
		if c is Modal:
			return true
	return false


# --- travel ----------------------------------------------------------------------

## Travels to `id` along the shortest road; to the current node, acts on it (enter/rest).
func travel_to(id: String) -> void:
	if id.is_empty() or not graph.selectable(id):
		return
	if id == current:
		arrive(id, "")
		return
	var r: Array[Dictionary] = graph.route(current, id)
	if r.is_empty():
		return
	_start_trip(current, id, 0.0)
	travelling = true
	wui.hide_info()


func _start_trip(from: String, to: String, s: float) -> void:
	var legs: Array[Dictionary] = []
	var pts := PackedVector2Array()
	var start: float = 0.0
	for leg: Dictionary in graph.route(from, to):
		var p: PackedVector2Array = graph.edge_points(leg["edge"], leg["from"])
		var l: float = WorldGraph.polyline_length(p)
		legs.append({"edge": leg["edge"], "from": leg["from"], "to": leg["to"], "start": start, "end": start + l,
			"pts": p, "rolled": start + l / 2.0 <= s, "timed": start + l <= s})
		for q: Vector2 in p:
			if pts.is_empty() or pts[pts.size() - 1].distance_to(q) > 0.01:
				pts.append(q)
		start += l
	trip = {"from": from, "to": to, "pts": pts, "s": s, "legs": legs}
	token = WorldGraph.point_along(pts, s)
	selected = to
	fx.route = PackedVector2Array()


## After a won battle: carry on from where the ambush happened.
func _resume(tr: Dictionary) -> void:
	var from: String = str(tr.get("from", current))
	_start_trip(from, str(tr.get("to", current)), float(tr.get("s", 0.0)))
	for leg: Dictionary in trip["legs"]:
		if leg["timed"]:
			current = leg["to"]


func _step_trip(delta: float) -> void:
	var s0: float = float(trip["s"])
	var total: float = WorldGraph.polyline_length(trip["pts"])
	var s1: float = minf(total, s0 + float(world["travel"]["pxPerSecond"]) * delta)
	trip["s"] = s1
	var was: Vector2 = token
	token = WorldGraph.point_along(trip["pts"], s1)
	if token.distance_squared_to(was) > 0.0001:
		fx.token_facing = AnimationSet.direction_of(token - was)
	fx.token_anim_t += delta * TOKEN_STEP_RATE
	fx.trail = PackedVector2Array()
	for leg: Dictionary in trip["legs"]:
		if s1 >= float(leg["start"]) and s1 < float(leg["end"]) and not leg["edge"].get("painted", true):
			fx.trail = leg["pts"]
		var mid: float = (float(leg["start"]) + float(leg["end"])) / 2.0
		if not leg["rolled"] and s1 >= mid:
			leg["rolled"] = true
			if _roll(int(leg["edge"]["danger"])):
				_ambush(int(leg["edge"]["danger"]))
				return
		if not leg["timed"] and s1 >= float(leg["end"]):
			leg["timed"] = true
			GameState.advance_hours(float(leg["edge"]["hours"]))
			current = leg["to"]
			_update_location()
	if s1 >= total:
		travelling = false
		fx.trail = PackedVector2Array()
		var last: Dictionary = trip["legs"][trip["legs"].size() - 1]
		var road: String = str(last["edge"].get("road", ""))
		trip = {}
		current = str(last["to"])
		token = graph.at(current)
		fx.token_facing = "s"  # arrived: he turns to face us again
		_update_location()
		_refresh()
		arrive(current, road)


func _roll(danger: int) -> bool:
	if Debug.encounters_off:
		return false
	return WorldGraph.roll_encounter(danger, float(Data.doc("encounters").get("rollPerDanger", 0.08)), rng)


func _ambush(danger: int) -> void:
	# TODO(design): the encounter is picked uniformly from the danger's pool (encounters.json).
	travelling = false
	var pool: Array[String] = WorldGraph.encounter_pool(Data.doc("encounters"), danger)
	var enc: String = pool[rng.randi_range(0, pool.size() - 1)]
	var banner := AmbushBanner.new()
	banner.text = Data.text("world.ambush")
	ui.add_child(banner)
	await get_tree().create_timer(AMBUSH_SECONDS, false).timeout
	Router.go({"battle": enc, "return": return_target()})


## Arriving: a node with `enter` leads into its place; otherwise its actions.
func arrive(id: String, road: String) -> void:
	var n: Dictionary = graph.node(id)
	var e: Variant = n.get("enter")
	if e is Dictionary:
		if e.has("scene"):
			var t: Dictionary = {"scene": str(e["scene"]), "from": "world"}
			if e.get("spawnByRoad") is Dictionary:
				var by: Dictionary = e["spawnByRoad"]
				var key: String = road if by.has(road) else str(by.keys()[0])
				t["spawn"] = str(by[key])
			Router.go(t)
			return
		if e.has("manorNode"):
			Router.go({"manor": str(e["manorNode"]), "from": "world"})
			return
	_acting = true
	selected = id
	var choices: Array[String] = []
	var acts: Array[String] = []
	if n.get("rest", false):
		choices.append(Data.text("world.rest"))
		acts.append("rest")
	if n.get("shop", false):
		choices.append(Data.text("world.shop"))
		acts.append("shop")
	choices.append(Data.text("world.leave"))
	acts.append("leave")
	await _show_info(id, choices)
	var r: Array = await _choose()
	_acting = false
	match acts[r[0]] if r[0] >= 0 else "leave":
		"rest":
			rest()
		"shop":
			# TODO(design): no shop exists yet; Trade shows a toast. The board draws a coin at Ashford, but its
			# data has no `shop`, and the data wins.
			Toast.show_on(ui, Data.text("world.shop_empty"))
	_show_info(id)


func _choose() -> Array:
	var out: Array = [-1]
	var done := func(i: int) -> void:
		out[0] = i
	wui.actions.chosen.connect(done, CONNECT_ONE_SHOT)
	wui.actions.cancelled.connect(func() -> void: out[0] = -1, CONNECT_ONE_SHOT)
	while out[0] == -1 and wui.actions.visible and is_inside_tree():
		await get_tree().process_frame
		if Input.is_action_just_pressed("cancel"):
			break
	if wui.actions.chosen.is_connected(done):
		wui.actions.chosen.disconnect(done)
	return out


## Rest until the next 06:00, restore HP, autosave.
func rest() -> void:
	GameState.rest_until_morning()
	SaveService.autosave()
	Toast.show_on(ui, Data.text("world.rested"), GameState.clock_text())


class AmbushBanner:
	extends Control
	var text: String = ""

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var f: Font = Palette.display()
		var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x + 120
		var r := Rect2((1920 - w) / 2.0, 470, w, 140)
		draw_rect(Rect2(0, 0, 1920, 1080), Color(0, 0, 0, 0.35))
		draw_rect(r.grow(5), Color("#C9A961"))
		draw_rect(r.grow(2), Color("#1A1208"))
		draw_rect(r, Color("#140F0C"))
		draw_string(f, Vector2(r.position.x + 60, r.position.y + 96), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 72, Color("#D9694F"))
