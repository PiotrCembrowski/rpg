class_name FlatScene
extends Place
## A 640×360 screen-space scene: background, Y-sorted props and actors, foreground layer,
## walk mask navigation (click and keys), light-map tint, hotspots, exits, ambient effects.

const STAGE := Vector2i(640, 360)
const INTERACT_RANGE: float = 32.0

var scene_id: String = ""
var manor_node: String = ""
var data: Dictionary = {}
var mask: WalkMask
var nav: NavGrid
var light_img: Image
var hero: FlatActor
var actors: Dictionary[String, FlatActor] = {}
var hotspots: Array[Dictionary] = []  # {id, poly, point, text, bounds}
var exits: Array[Dictionary] = []  # {data, poly, inside}
var sorted_root: Node2D
var fg_props: Node2D
var ambient: FlatAmbient
var stage_ui: FlatStageUI
var examine: ExamineBox
var card: LocationCard
var prompt: InteractPrompt
## Player control: false while a cutscene directs the scene.
var control_enabled: bool = true
var frozen: bool = false
var marker: Vector2 = Vector2.INF
var tab_index: int = -1
## NPC talk lines after a cutscene: actor id -> {name, text, portrait...}
var talkers: Dictionary[String, Dictionary] = {}
## Called before leaving by an exit; may await. Returns false to cancel.
var exit_hook: Callable = Callable()
var _leaving: bool = false
var _room_fx: Array[Callable] = []
var _time: float = 0.0


func enter(t: Dictionary) -> void:
	super.enter(t)
	_load(t)
	make_stage(STAGE)
	stage.illuminate(scene_id if scene_id else manor_node,true)
	_build_layers()
	_build_props()
	Scenery.decorate(self,stage.viewport.get_node("Background"))
	_build_hero(t)
	_build_ui()
	FlatRoomFx.attach(self)
	if not manor_node.is_empty() and Campaign.won("foyer") and not Fx.capture_mode:
		preload("res://scenes/campaign/route_link.gd").new().setup(self, "house")
	if not scene_id.is_empty():
		GameState.mark_visited(scene_id)
	if not manor_node.is_empty():
		GameState.mark_visited(manor_node)
	_update_location()
	if t.has("order"):
		order_move(Vector2(float(t["order"][0]), float(t["order"][1])))
	refresh_objective()
	if t.get("hide_hero", false):  # capture: compare a room with its reference, hero aside
		hero.visible = false
	if t.has("stage_cast"):
		_stage_opening_cast(str(t["stage_cast"]))
	if not t.has("cutscene") and (not Fx.capture_mode or t.get("card", false)):
		card.show_card(str(data.get("name", "")), str(data.get("subtitle", "")), Fx.capture_mode)


func arrived() -> void:
	if target.has("cutscene"):
		_start_cutscene(str(target["cutscene"]))


## The prologue starts on black: the Router leaves the fade up and the script fades in.
func wants_black_entry() -> bool:
	return target.has("cutscene")


func allows_autosave() -> bool:
	return control_enabled


func allows_save() -> bool:
	return control_enabled and GameState.busy_reason.is_empty()


## Morlaine House rest points (manor.json restPoints: G16; G18 once reconsecrated).
func can_rest() -> bool:
	return allows_save() and not manor_node.is_empty() and LocationGraph.shared().is_rest_point(manor_node, GameState)


func freeze_for_capture() -> void:
	frozen = true


func capture_ready() -> void:
	if ambient != null:
		ambient.frozen = true
		ambient.queue_redraw()


# --- building ----------------------------------------------------------------

## Sets scene_id, manor_node and data. Generated rooms override this.
func _load(t: Dictionary) -> void:
	scene_id = str(t.get("scene", ""))
	var entry: Dictionary = Data.scene_entry(scene_id)
	manor_node = str(entry.get("manorNode", t.get("manor", "")))
	data = Data.scene_json(scene_id)


func _file(key: String) -> String:
	return JsonIO.sibling(str(data["_path"]), str(data["layers"][key]))


## A layer's texture (background, foreground, walkMask, lightMap).
func _texture(key: String) -> Texture2D:
	return load(_file(key)) as Texture2D


func _build_layers() -> void:
	var bg := Sprite2D.new()
	bg.name = "Background"
	bg.centered = false
	bg.texture = _texture("background")
	stage.add_to_stage(bg)
	sorted_root = Node2D.new()
	sorted_root.name = "Sorted"
	sorted_root.y_sort_enabled = true
	stage.add_to_stage(sorted_root)
	fg_props = Node2D.new()
	fg_props.name = "ForegroundProps"
	fg_props.z_index = 10
	stage.add_to_stage(fg_props)
	if data["layers"].has("foreground"):
		var fg := Sprite2D.new()
		fg.name = "Foreground"
		fg.centered = false
		fg.z_index = 20
		fg.texture = _texture("foreground")
		stage.add_to_stage(fg)
	ambient = FlatAmbient.new()
	ambient.name = "Ambient"
	ambient.z_index = 30
	ambient.frozen = Fx.capture_mode
	stage.add_to_stage(ambient)
	ambient.setup(data.get("lights", {}), hash(scene_id))
	stage_ui = FlatStageUI.new()
	stage_ui.name = "StageUI"
	stage_ui.z_index = 40
	stage_ui.scene = self
	stage.add_to_stage(stage_ui)
	mask = WalkMask.from_image(_texture("walkMask").get_image())
	nav = NavGrid.from_mask(mask)
	light_img = _texture("lightMap").get_image()
	if light_img.is_compressed():
		light_img.decompress()
	for h: Dictionary in data.get("hotspots", []):
		var poly: PackedVector2Array = FlatRules.to_polygon(h["polygon"])
		hotspots.append({"id": h["id"], "poly": poly, "point": Vector2(float(h["interactPoint"][0]), float(h["interactPoint"][1])),
			"text": str(h["examine"]), "bounds": FlatRules.polygon_bounds(poly)})
	for e: Dictionary in data.get("exits", []):
		exits.append({"data": e, "poly": FlatRules.to_polygon(e["polygon"]), "inside": false})


func _build_props() -> void:
	add_props(data, sorted_root, fg_props)


static func add_props(room: Dictionary, sorted: Node2D, foreground: Node2D) -> void:
	for p: Dictionary in room.get("props", []):
		var holder := Node2D.new()
		holder.name = "Prop_" + str(p["id"])
		holder.position = Vector2(float(p["x"]), float(p["baseY"]))
		var spr := Sprite2D.new()
		spr.centered = false
		spr.texture = load(JsonIO.sibling(str(room["_path"]), str(p["sprite"])))
		spr.offset = Vector2(0, float(p["y"]) - float(p["baseY"]))
		holder.add_child(spr)
		holder.set_meta("prop", p)
		if p.get("foreground", false):
			foreground.add_child(holder)
		else:
			sorted.add_child(holder)


func _build_hero(t: Dictionary) -> void:
	var hero_id: String = str(data.get("player", {}).get("hero", "aldric"))
	hero = add_actor(hero_id, str(Data.hero(hero_id).get("file", "res://assets/heroes/aldric.png")), spawn_point(t))
	var sel: Dictionary = data.get("ui", {}).get("selectionCircle", {})
	hero.set_ring(true, PixelGlyphs.raster_ring(int(sel.get("w", 36)), int(sel.get("h", 13))),
		Color(str(sel.get("outer", "#C9A961"))), Color(str(sel.get("inner", "#786439"))))
	for e: Dictionary in exits:
		e["inside"] = FlatRules.point_in_polygon(hero.sim_pos, e["poly"])


func _build_ui() -> void:
	examine = ExamineBox.new()
	examine.visible = false
	ui.add_child(examine)
	prompt = InteractPrompt.new()
	ui.add_child(prompt)
	card = LocationCard.new()
	ui.add_child(card)


## Where the player appears: an explicit position, the exit that leads back to where they
## came from, player.start, else the first exit's spawn point.
func spawn_point(t: Dictionary) -> Vector2:
	if t.get("position") is Array:
		return Vector2(float(t["position"][0]), float(t["position"][1]))
	var from: String = str(t.get("from", ""))
	if not from.is_empty():
		for e: Dictionary in data.get("exits", []):
			if str(e.get("to", "")) == from:
				return Vector2(float(e["spawnPoint"][0]), float(e["spawnPoint"][1]))
	if data.get("player", {}).get("start") is Dictionary:
		var s: Dictionary = data["player"]["start"]
		return Vector2(float(s["x"]), float(s["y"]))
	var ex: Array = data.get("exits", [])
	if not ex.is_empty():
		return Vector2(float(ex[0]["spawnPoint"][0]), float(ex[0]["spawnPoint"][1]))
	return Vector2(STAGE) / 2.0


func add_actor(id: String, texture_path: String, feet: Vector2) -> FlatActor:
	var a := FlatActor.new(id, texture_path, int(Data.doc("heroes").get("feetRow", 60)))
	sorted_root.add_child(a)
	a.place(feet)
	actors[id] = a
	_tint(a)
	return a


func remove_actor(id: String) -> void:
	if actors.has(id) and actors[id] != hero:
		actors[id].queue_free()
		actors.erase(id)


# --- per frame ---------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	for fx: Callable in _room_fx:
		fx.call(delta)
	if frozen or Router.busy:
		_refresh_tints()
		return
	if control_enabled and not _modal_open():
		var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var dir: Vector2 = FlatRules.snap8(v)
		if dir != Vector2.ZERO:
			_cancel_order()
			examine.close()
			var step: Vector2 = dir * FlatActor.SPEED * delta
			hero.sim_pos = FlatRules.move_with_collision(mask, hero.sim_pos, step)
			hero.position = hero.sim_pos.round()
			hero.facing = AnimationSet.direction_of(dir)
			hero.walking = true
		elif hero.path.is_empty():
			hero.walking = false
	for a: FlatActor in actors.values():
		if a.step_path(delta) and a == hero:
			marker = Vector2.INF
			stage_ui.queue_redraw()
			_on_hero_arrived()
	_refresh_tints()
	if control_enabled:
		_check_exits()
		_update_prompt()
		_update_location()


func _refresh_tints() -> void:
	for a: FlatActor in actors.values():
		_tint(a)


func _tint(a: FlatActor) -> void:
	var px: Vector2i = Vector2i(a.sim_pos.round())
	px = px.clamp(Vector2i.ZERO, Vector2i(light_img.get_width() - 1, light_img.get_height() - 1))
	var level: float = light_img.get_pixelv(px).r * 255.0
	var f: float = FlatRules.light_factor(level) * light_scale(Vector2(px))
	a.set_tint(f)


## Room effects can scale the light (the library's green pulse).
var light_scale_fn: Callable = Callable()


func light_scale(p: Vector2) -> float:
	return light_scale_fn.call(p) if light_scale_fn.is_valid() else 1.0


func _update_location() -> void:
	GameState.location = {"kind": "flat", "scene_id": scene_id, "position": hero.sim_pos,
		"name": str(data.get("name", scene_id))}
	if not manor_node.is_empty():
		GameState.location["manor_node"] = manor_node


func _modal_open() -> bool:
	for c: Node in ui.get_children():
		if c is Modal or c is DialogueView:
			return true
	return false


# --- orders --------------------------------------------------------------------

var _pending_hotspot: Dictionary = {}
var _pending_exit: Dictionary = {}
var _pending_talk: String = ""


func order_move(p: Vector2) -> bool:
	_pending_hotspot = {}
	_pending_exit = {}
	_pending_talk = ""
	return _walk_to(p, true)


func _walk_to(p: Vector2, show_marker: bool) -> bool:
	var dest: Vector2 = nav.resolve_destination(hero.sim_pos, p)
	if dest == Vector2.INF:
		return false
	var path: PackedVector2Array = nav.find_path(hero.sim_pos, dest)
	if path.is_empty():
		if hero.sim_pos.distance_to(dest) < 1.0:
			_on_hero_arrived()
		return false
	hero.walk_path(path)
	marker = dest if show_marker else Vector2.INF
	stage_ui.queue_redraw()
	return true


func _cancel_order() -> void:
	hero.stop()
	marker = Vector2.INF
	_pending_hotspot = {}
	_pending_exit = {}
	_pending_talk = ""
	stage_ui.queue_redraw()


func _on_hero_arrived() -> void:
	if not _pending_hotspot.is_empty():
		var h: Dictionary = _pending_hotspot
		_pending_hotspot = {}
		hero.facing = AnimationSet.direction_of(h["bounds"].get_center() - hero.sim_pos)
		examine_hotspot(h)
	elif not _pending_talk.is_empty():
		var who: String = _pending_talk
		_pending_talk = ""
		talk_to(who)


## Examining a hotspot shows its text; generated rooms add a "Take" choice.
func examine_hotspot(h: Dictionary) -> void:
	show_examine(h["text"], h["bounds"])


func show_examine(text: String, stage_rect: Rect2) -> void:
	var a: Vector2 = stage.stage_to_ui(stage_rect.position)
	var b: Vector2 = stage.stage_to_ui(stage_rect.end)
	examine.show_at(text, Rect2(a, b - a), stage.stage_rect_ui())


func hotspot_at(p: Vector2) -> Dictionary:
	for h: Dictionary in hotspots:
		if FlatRules.point_in_polygon(p, h["poly"]):
			return h
	return {}


func exit_at(p: Vector2) -> Dictionary:
	for e: Dictionary in exits:
		if FlatRules.point_in_polygon(p, e["poly"]):
			return e
	return {}


func actor_at(p: Vector2) -> String:
	for id: String in talkers:
		for r: Rect2 in talkers[id].get("rects", []):
			if r.has_point(p):
				return id
		if actors.has(id):
			var a: FlatActor = actors[id]
			if Rect2(a.sim_pos + Vector2(-12, -56), Vector2(24, 58)).has_point(p):
				return id
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if not control_enabled or frozen or Router.busy or _modal_open():
		return
	if event is InputEventMouseMotion:
		var p: Vector2 = stage.ui_to_stage(event.position)
		Cursors.use("examine" if not hotspot_at(p).is_empty() or not actor_at(p).is_empty() else "default")
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = stage.ui_to_stage(event.position)
		if not Rect2(Vector2.ZERO, Vector2(STAGE)).has_point(p):
			return
		if examine.visible:
			examine.close()
		tab_index = -1
		var who: String = actor_at(p)
		var h: Dictionary = hotspot_at(p)
		var e: Dictionary = exit_at(p)
		if not who.is_empty():
			var spot: Vector2 = actors[who].sim_pos if actors.has(who) else p
			_walk_to(spot + Vector2(0, 14), false)
			_pending_talk = who
			if hero.path.is_empty():
				talk_to(who)
		elif not h.is_empty():
			_pending_exit = {}
			_pending_talk = ""
			_pending_hotspot = h
			if not _walk_to(h["point"], false):
				_on_hero_arrived()
		elif not e.is_empty():
			if not LockRules.is_open(GameState, e["data"].get("locked")):
				show_examine(str(e["data"]["locked"]), FlatRules.polygon_bounds(e["poly"]))
			else:
				var centre: Vector2 = FlatRules.polygon_bounds(e["poly"]).get_center()
				order_move(centre)
				_pending_exit = e
		else:
			order_move(p)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("map") and not manor_node.is_empty():
		examine.close()
		_cancel_order()
		ManorMap.open(ui, manor_node)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("cancel") and examine.visible:
		examine.close()
		get_viewport().set_input_as_handled()
	# TODO(design): Tab is both "cycle hotspots" (flat scenes) and "quest log"; in a flat scene with
	# hotspots the key cycles them, and the log stays on gamepad Y and in the pause menu.
	elif event.is_action_pressed("quests") and not hotspots.is_empty() and event is InputEventKey:
		tab_index = (tab_index + 1) % hotspots.size()
		stage_ui.queue_redraw()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		if examine.visible:
			examine.close()
		elif tab_index >= 0:
			var h: Dictionary = hotspots[tab_index]
			examine_hotspot(h)
		else:
			_interact_nearest()
		get_viewport().set_input_as_handled()


func _interact_nearest() -> void:
	var who: String = _talker_in_reach()
	if not who.is_empty():
		talk_to(who)
		return
	var best: Dictionary = {}
	var best_d: float = INTERACT_RANGE
	for h: Dictionary in hotspots:
		var d: float = hero.sim_pos.distance_to(h["point"])
		if d < best_d:
			best_d = d
			best = h
	if not best.is_empty():
		examine_hotspot(best)


func _talker_in_reach() -> String:
	var best: String = ""
	var best_d: float = INTERACT_RANGE
	for id: String in talkers:
		var spots: Array[Vector2] = []
		if actors.has(id):
			spots.append(actors[id].sim_pos)
		for r: Rect2 in talkers[id].get("rects", []):
			spots.append(Vector2(r.get_center().x, r.end.y))
		for p: Vector2 in spots:
			var d: float = hero.sim_pos.distance_to(p)
			if d < best_d:
				best_d = d
				best = id
	return best


func _update_prompt() -> void:
	var who: String = _talker_in_reach()
	if who.is_empty() or examine.visible:
		prompt.hide_prompt()
		return
	prompt.show_prompt(str(talkers[who].get("prompt", talkers[who].get("name", who))), stage.stage_to_ui(hero.sim_pos + Vector2(0, -64)))


# --- talking (after the prologue) ------------------------------------------

func talk_to(who: String) -> void:
	if not talkers.has(who):
		return
	var line: Dictionary = talkers[who]
	var dv := DialogueView.new()
	dv.standalone = true
	ui.add_child(dv)
	await get_tree().process_frame  # the key that opened the box does not also close it
	await dv.say(line.get("name", ""), str(line.get("text", "")), line.get("portrait_tex"), line.get("portrait"))
	dv.queue_free()


# --- exits -------------------------------------------------------------------

func _check_exits() -> void:
	for e: Dictionary in exits:
		var inside: bool = FlatRules.point_in_polygon(hero.sim_pos, e["poly"])
		var entered: bool = inside and not e["inside"]
		e["inside"] = inside
		if entered or (inside and _pending_exit == e and hero.path.is_empty()):
			_pending_exit = {}
			_try_exit(e)


func _try_exit(e: Dictionary) -> void:
	if _leaving:
		return
	var d: Dictionary = e["data"]
	if not LockRules.is_open(GameState, d.get("locked")):
		_cancel_order()
		show_examine(str(d["locked"]), FlatRules.polygon_bounds(e["poly"]))
		return
	_leaving = true
	_cancel_order()
	var go_on: bool = await _on_leave(d)
	if go_on and exit_hook.is_valid():
		go_on = await exit_hook.call(d)
	if not go_on:
		_leaving = false
		return
	if scene_id == "chapel_square" and d.get("to") == "ashford" and Campaign.available("chapel"):
		Router.go(Campaign.encounter("chapel", "town"), Router.FADE_FLAT_EXIT)
		return
	if Campaign.won("foyer"):
		if d.get("to") == "B9" and Campaign.available("crypt"):
			Router.go(Campaign.encounter("crypt","house"))
			return
		if d.get("to") == "U2" and not Campaign.won("count"):
			if Campaign.available("count"):
				Router.go(Campaign.encounter("count","house"))
			else:
				_leaving = false
				show_examine("A blood seal bars the door. Break it in the basement.", FlatRules.polygon_bounds(e["poly"]))
			return
	Router.go(exit_target(d), Router.FADE_FLAT_EXIT)


## The Router target an exit leads to: the world map, a scene id, or a manor node.
func exit_target(d: Dictionary) -> Dictionary:
	var to: String = str(d.get("to", ""))
	var here: String = manor_node if not manor_node.is_empty() else scene_id
	if to == "world":
		return PlaceTargets.world_exit(d)
	if not Data.scene_entry(to).is_empty():
		var t: Dictionary = {"scene": to, "from": here}
		if d.get("spawn") != null:
			t["spawn"] = d["spawn"]
		return t
	return {"manor": to, "from": here}


# --- cutscenes -----------------------------------------------------------------

## The exit id the active quest step points at in this scene ("" for none).
var objective_exit: String = ""


func refresh_objective() -> void:
	objective_exit = ""
	var step: Dictionary = QuestLogic.objective(GameState)
	var ex: String = str(step.get("marker", {}).get("exit", ""))
	for e: Dictionary in exits:
		if e["data"]["id"] == ex:
			objective_exit = ex
	if stage_ui != null:
		stage_ui.queue_redraw()


func _start_cutscene(id: String) -> void:
	var player := CutscenePlayer.new()
	add_child(player)
	await player.start(self, Data.cutscene(id))


func begin_cutscene() -> void:
	control_enabled = false
	_cancel_order()
	hero.set_ring(false)
	prompt.hide_prompt()


## The `control` command: the player takes `actor_id`; the rest of the cast stays on
## their marks as people to talk to (afterControl.talk), and blocks movement.
func end_cutscene(actor_id: String, script: Dictionary) -> void:
	if actors.has(actor_id):
		hero = actors[actor_id]
	var sel: Dictionary = data.get("ui", {}).get("selectionCircle", {})
	hero.set_ring(true, PixelGlyphs.raster_ring(int(sel.get("w", 36)), int(sel.get("h", 13))))
	setup_talkers(script)
	control_enabled = true
	GameState.busy_reason = ""
	for e: Dictionary in exits:
		e["inside"] = FlatRules.point_in_polygon(hero.sim_pos, e["poly"])
	refresh_objective()
	_update_location()
	SaveService.autosave()


## Talk lines for the cast left on stage and for townsfolk props (figure_*).
func setup_talkers(script: Dictionary) -> void:
	var talk: Dictionary = script.get("afterControl", {}).get("talk", {})
	var cast: Dictionary = script.get("cast", {})
	for id: String in talk:
		var c: Dictionary = cast.get(id, {})
		var entry: Dictionary = {"name": str(c.get("name", id)), "text": str(talk[id]), "portrait": c.get("portrait"),
			"portrait_tex": load(str(c["sprite"])) if c.get("sprite") != null else null}
		if actors.has(id) and actors[id] != hero:
			entry["prompt"] = str(c.get("name", id))
			talkers[id] = entry
		elif c.get("sprite") == null:
			var rects: Array[Rect2] = []
			for p: Node in sorted_root.get_children():
				if p.has_meta("prop") and str(p.get_meta("prop")["id"]).begins_with("figure") and p.visible:
					var spr: Sprite2D = p.get_child(0)
					rects.append(Rect2(p.position + spr.offset, spr.texture.get_size()))
			entry["rects"] = rects
			entry["prompt"] = str(c.get("name", id))
			talkers[id] = entry
	_block_npcs()


## NPC footprints (16×6 around the feet) become walls for walking and pathfinding.
func _block_npcs() -> void:
	var changed: bool = false
	for id: String in talkers:
		if actors.has(id):
			var f: Vector2 = actors[id].sim_pos.round()
			for y: int in range(int(f.y) - 3, int(f.y) + 3):
				for x: int in range(int(f.x) - 8, int(f.x) + 8):
					if x >= 0 and y >= 0 and x < mask.width and y < mask.height:
						mask.bits[y * mask.width + x] = 0
						changed = true
	if changed:
		nav = NavGrid.from_mask(mask)


## A story actor placed on a mark takes the place of any townsfolk figure (figure_* prop)
## standing on its feet: the figure is hidden, as in reference/prologue/prologue_cast.
## TODO(design): the data puts Garron's mark inside two painted townsfolk; hiding them is
## the simplest reading of the reference image.
func make_room_for(a: FlatActor) -> void:
	var feet := Rect2(a.sim_pos - Vector2(8, 3), Vector2(16, 6))
	for p: Node in sorted_root.get_children():
		if p.has_meta("prop") and str(p.get_meta("prop")["id"]).begins_with("figure"):
			var spr: Sprite2D = p.get_child(0)
			if Rect2(p.position + spr.offset, spr.texture.get_size()).intersects(feet):
				p.visible = false


## Capture/debug: put the cast on the opening marks of a cutscene without running it.
func _stage_opening_cast(id: String) -> void:
	var sc: Dictionary = Data.cutscene(id)
	var player := CutscenePlayer.new()
	add_child(player)
	player.ctx = CutsceneContext.new(player, self, sc)
	for raw: Dictionary in sc.get("script", []):
		if raw.get("cmd") == "place":
			CutsceneCommand.make(raw).apply_skip(player.ctx)
	hero.set_ring(false)
	player.queue_free()


## Puts people back where the story left them (after the prologue, until the party leaves).
func restore_story_cast(script_id: String, done_flag: String, gone_flag: String) -> void:
	if not GameState.flag(done_flag) or GameState.flag(gone_flag) or target.has("cutscene"):
		return
	var sc: Dictionary = Data.cutscene(script_id)
	var player := CutscenePlayer.new()
	add_child(player)
	player.ctx = CutsceneContext.new(player, self, sc)
	var hero_pos: Vector2 = hero.sim_pos
	for raw: Dictionary in sc.get("script", []):
		if raw.get("cmd") in ["place", "move"]:
			CutsceneCommand.make(raw).apply_skip(player.ctx)
	hero.place(hero_pos)
	player.queue_free()
	setup_talkers(sc)


## exit.onLeave (data): {caption, seconds, setTime, partyLeaves, setFlag}.
func _on_leave(d: Dictionary) -> bool:
	var ol: Dictionary = d.get("onLeave", {})
	if ol.is_empty():
		return true
	if ol.has("once") and GameState.flag(str(ol["once"])):
		return true
	if ol.get("partyLeaves", false):
		var tw := create_tween().set_parallel(true)
		for id: String in talkers.keys():
			if actors.has(id):
				tw.tween_property(actors[id], "modulate:a", 0.0, 0.5)
		await tw.finished
	if ol.has("setFlag"):
		GameState.set_flag(str(ol["setFlag"]))
	if ol.has("once"):
		GameState.set_flag(str(ol["once"]))
	if ol.has("setTime"):
		GameState.time_hours = float(ol["setTime"])
	if ol.has("caption"):
		await Router.fade_to(1.0, 0.3)
		var layer := CanvasLayer.new()
		layer.layer = 55
		add_child(layer)
		var card_c := LocationCard.new()
		layer.add_child(card_c)
		card_c.show_caption(str(ol["caption"]))
		card_c.modulate.a = 0.0
		var tw2 := create_tween()
		tw2.tween_property(card_c, "modulate:a", 1.0, 0.4)
		tw2.tween_interval(float(ol.get("seconds", 2.5)))
		tw2.tween_property(card_c, "modulate:a", 0.0, 0.4)
		await tw2.finished
		layer.queue_free()
	return true
