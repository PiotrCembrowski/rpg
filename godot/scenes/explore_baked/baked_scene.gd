class_name BakedScene
extends Place
## A rendered diorama with per-pixel depth (section 10): Ashford and its interiors.
## Characters live in world coordinates (x, y on the ground, z up); the background is
## drawn once and never animated; each character is depth-tested against depth.bin.

const STAGE := Vector2i(640, 360)
## The camera follows the body, not the feet (as the web build did).
const CAMERA_LIFT: float = 28.0
## cos of the widest angle between facing and an NPC that still counts as "facing them".
const TALK_FACING: float = 0.35
const NPC_BOB_PERIOD: float = 1.4
## The hero the player walks as in baked scenes (the Knight on the title screen).
const PLAYER_HERO: String = "aldric"
const NPC_HIT := Rect2(-12, -56, 24, 58)

var streets: HuntStreets
var scene_id: String = ""
var data: Dictionary = {}
var proj: Dictionary = {}
var ground_z: float = 0.0
var image_size: Vector2i = Vector2i.ZERO
var depth: BakedDepth
var grid: BakedRules.WalkGrid
var lights: Array = []
var ambient: Array = [0.0, 0.0, 0.0]
var light_index: BakedRules.LightIndex
var world_root: Node2D
var actors_root: Node2D
var camera: Camera2D
var cam_pos: Vector2 = Vector2.ZERO
var hero: BakedActor
var npcs: Array[BakedActor] = []
var exits: Array[Dictionary] = []  # {data, inside}
var facing: Vector2 = Vector2(1, 1).normalized()
var path: PackedVector2Array = PackedVector2Array()
var walking: bool = false
var frozen: bool = false
var control_enabled: bool = true
var marker: Vector3 = Vector3.INF
var prompt: InteractPrompt
var card: LocationCard
var marker_node: Node2D
var _clock: float = 0.0
var _leaving: bool = false
var _pending_exit: Dictionary = {}
var _pending_talk: BakedActor = null
var _cam_fixed: bool = false
## The Thief, on the Ashford map at night (null elsewhere or when he is gone for the night).
var thief: TownThief = null
## A hooligan gang outside the Ashen Cup at night (null elsewhere, by day, or once dealt with).
var gang: TownGang = null
## The stage, camera lift and camera lag; the world map (WorldScene) sets its own.
var stage_size: Vector2i = STAGE
var camera_lift: float = CAMERA_LIFT
var camera_lerp: float = BakedRules.CAMERA_LERP
var body_radius: float = BakedRules.BODY_RADIUS
var walk_speed: float = BakedRules.WALK_SPEED


func enter(t: Dictionary) -> void:
	super.enter(t)
	_load(t)
	make_stage(stage_size)
	stage.illuminate(scene_id)
	_build_world()
	_build_npcs()
	_build_hero(t)
	_build_ui()
	_entered(t)


## Reads the scene data, depth and walk grid.
func _load(t: Dictionary) -> void:
	scene_id = str(t.get("scene", ""))
	data = Data.scene_json(scene_id)
	walk_speed = float(data.get("walkSpeed", BakedRules.WALK_SPEED))
	proj = data["projection"]
	ground_z = float(data["groundZ"])
	image_size = Vector2i(int(data["size"][0]), int(data["size"][1]))
	lights = data.get("lights", [])
	ambient = data.get("ambient", [0.0, 0.0, 0.0])
	light_index = BakedRules.LightIndex.new(lights)
	depth = BakedDepth.from_file(_file(str(data["depth"]["bin"])), image_size.x, image_size.y)
	grid = BakedRules.WalkGrid.from_images(_image(str(data["walk"]["image"])), _image(str(data["floor"]["image"])),
		float(data["walk"]["cell"]))
	if scene_id == "ashford":
		HuntStreets.reserve_props(grid)
	grid.nav_grid(body_radius)  # built now (~150 ms in the town), not on the first click


## After building: exits, the camera, the first frame and the location card.
func _entered(t: Dictionary) -> void:
	if scene_id == "ashford":
		var front := preload("res://shops/frontage.gd").new()
		front.position = BakedRules.project(proj,spawn_point({"spawn":"herbalist_door"}))
		world_root.add_child(front)
		streets = HuntStreets.new()
		world_root.add_child(streets)
		world_root.move_child(streets,actors_root.get_index())
		streets.setup(self,t)
		if not Fx.capture_mode:
			preload("res://hunt/tracker.gd").new().setup(ui)
	if scene_id in ["herbalist","storeroom","tavern","chapel"] and Campaign.won("chapel") and not Fx.capture_mode:
		preload("res://scenes/campaign/route_link.gd").new().setup(self,scene_id)
	for e: Dictionary in data.get("exits", []):
		exits.append({"data": e, "inside": BakedRules.in_rect(e["rect"], hero.sim)})
	GameState.mark_visited(scene_id)
	if t.get("hide_hero", false):
		hero.visible = false
	if t.get("camera") is Array:
		cam_pos = Vector2(float(t["camera"][0]), float(t["camera"][1]))
		_cam_fixed = true
	else:
		cam_pos = clamp_camera(_camera_target())
	spawn_thief(bool(t.get("thief", false)))
	spawn_gang(bool(t.get("gang", false)))
	if _altar_beat_due():
		_altar_beat.call_deferred()
	_apply_camera()
	_update_actors(0.0)
	_update_location()
	if not Fx.capture_mode or t.get("card", false):
		card.show_card(str(data.get("title", scene_id)), "", Fx.capture_mode)
	if streets and t.has("district"):
		streets.navigate(t.district)
	if t.get("track_shop",false):
		track_shop()


func track_shop() -> void:
	for e: Dictionary in exits:
		if e.data.id == "herbalist_door":
			_cancel_order()
			_pending_exit = e
			var door := spawn_point({"spawn":"herbalist_door"})
			if BakedRules.in_rect(e.data.rect,hero.sim):
				take_exit(e.data)
			elif not order_move(Vector2(door.x,door.y)):
				Toast.show_on(ui,"The street is blocked. Move closer to the river.")
			return


func freeze_for_capture() -> void:
	frozen = true


func capture_ready() -> void:
	_update_actors(0.0)


func allows_autosave() -> bool:
	return control_enabled


func allows_save() -> bool:
	return control_enabled and GameState.busy_reason.is_empty()


func _file(rel: String) -> String:
	return JsonIO.sibling(str(data["_path"]), rel)


func _image(rel: String) -> Image:
	var img: Image = (load(_file(rel)) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	return img


# --- building ----------------------------------------------------------------

func _build_world() -> void:
	world_root = Node2D.new()
	world_root.name = "World"
	stage.add_to_stage(world_root)
	var bg := Node2D.new()
	bg.name = "Background"
	world_root.add_child(bg)
	if data.get("chunks") is Dictionary:
		var ch: Dictionary = data["chunks"]
		var sz: int = int(ch["size"])
		for row: int in int(ch["rows"]):
			for col: int in int(ch["cols"]):
				var s := Sprite2D.new()
				s.name = "bg_%d_%d" % [row, col]
				s.centered = false
				s.texture = load(_file(str(ch["dir"]) + "/" + str(ch["pattern"]).replace("{row}", str(row)).replace("{col}", str(col))))
				s.position = Vector2(col * sz, row * sz)
				bg.add_child(s)
	else:
		var s := Sprite2D.new()
		s.name = "bg"
		s.centered = false
		s.texture = load(_file(str(data["image"])))
		bg.add_child(s)
	if scene_id != "world2":
		Scenery.relief(bg,self)
	actors_root = Node2D.new()
	actors_root.name = "Actors"
	actors_root.z_index = 1
	world_root.add_child(actors_root)
	var md := MarkerDraw.new()
	md.scene = self
	marker_node = md
	marker_node.name = "Marker"
	marker_node.z_index = 4000
	world_root.add_child(marker_node)
	var map_id: String = MapMarkerFloat.map_for(self)  # the sidebar Map's saved marker
	if not map_id.is_empty():
		world_root.add_child(MapMarkerFloat.new(map_id))
	camera = Camera2D.new()
	camera.name = "Camera"
	camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	camera.position_smoothing_enabled = false
	world_root.add_child(camera)
	camera.make_current()


func _build_npcs() -> void:
	var i: int = 0
	for n: Dictionary in data.get("npcs", []):
		var a := BakedActor.new("npc%d_%s" % [i, n["preset"]], load(str(n["sprite"])))
		a.preset = str(n["preset"])
		Paint.dress(a.mat,a.preset,Vector2(a.size()))
		a.sim = Vector3(float(n["x"]), float(n["y"]), float(n["z"]))
		a.set_meta("phase", fmod(i * 0.61803, 1.0))
		actors_root.add_child(a)
		npcs.append(a)
		i += 1


func _build_hero(t: Dictionary) -> void:
	hero = BakedActor.new("player")
	hero.set_animations(AnimationSet.for_sprite(str(Data.hero(PLAYER_HERO)["file"])))
	var p: Vector3 = spawn_point(t)
	var free: Vector2 = grid.nearest_free(Vector2(p.x, p.y), body_radius)
	hero.sim = Vector3(free.x, free.y, p.z)
	actors_root.add_child(hero)


func _build_ui() -> void:
	prompt = InteractPrompt.new()
	ui.add_child(prompt)
	card = LocationCard.new()
	ui.add_child(card)


## Where the player appears: an explicit position, a named spawn, else spawn.start /
## spawn.door / the first.
func spawn_point(t: Dictionary) -> Vector3:
	var spawns: Dictionary = data.get("spawn", {})
	if t.get("position") is Array:
		var a: Array = t["position"]
		return Vector3(float(a[0]), float(a[1]), float(a[2]) if a.size() > 2 else ground_z)
	var key: String = str(t.get("spawn", ""))
	for k: String in [key, "start", "door"]:
		if spawns.has(k):
			var s: Array = spawns[k]
			return Vector3(float(s[0]), float(s[1]), float(s[2]))
	if not spawns.is_empty():
		var s: Array = spawns.values()[0]
		return Vector3(float(s[0]), float(s[1]), float(s[2]))
	return Vector3(grid.cols * grid.cell / 2.0, grid.rows * grid.cell / 2.0, ground_z)


# --- per frame ---------------------------------------------------------------

func _process(delta: float) -> void:
	if not frozen:
		_clock += delta
	if not frozen and not Router.busy and control_enabled and not _modal_open():
		_move_player(delta)
		if streets and not Router.busy and not get_tree().paused:
			streets.tick(delta)
		if thief != null and is_instance_valid(thief):
			thief.tick(delta, Vector2(hero.sim.x, hero.sim.y))
		if gang != null and is_instance_valid(gang) and GameState.busy_reason.is_empty():
			gang.tick(delta, Vector2(hero.sim.x, hero.sim.y), walking and Input.is_action_pressed("run"))
	_update_actors(delta)
	if not _cam_fixed:
		var k: float = 1.0 - pow(1.0 - camera_lerp, delta * 60.0)
		cam_pos = cam_pos.lerp(clamp_camera(_camera_target()), k)
	_apply_camera()
	if not frozen and not Router.busy and control_enabled:
		if _modal_open():
			prompt.hide_prompt()
		else:
			_check_exits()
			_update_prompt()
		_update_location()


func _move_player(delta: float) -> void:
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var speed: float = walk_speed * (BakedRules.RUN_FACTOR if Input.is_action_pressed("run") else 1.0)
	var step := Vector2.ZERO
	if v != Vector2.ZERO:
		_cancel_order()
		step = BakedRules.screen_to_world_dir(v) * speed * delta
	elif not path.is_empty():
		var at := Vector2(hero.sim.x, hero.sim.y)
		var to: Vector2 = path[0]
		var d: float = at.distance_to(to)
		var s: float = speed * delta
		step = (to - at) if d <= s else (to - at) / d * s
		if d <= s:
			path.remove_at(0)
			if path.is_empty():
				marker = Vector3.INF
				marker_node.queue_redraw()
	walking = step != Vector2.ZERO
	if walking:
		var at := Vector2(hero.sim.x, hero.sim.y)
		var moved: Vector2 = grid.move_circle(at, step, body_radius, _blockers())
		if moved == at and not path.is_empty():
			_cancel_order()  # an NPC stands on the path
		hero.sim.x = moved.x
		hero.sim.y = moved.y
		facing = step.normalized()
		hero.facing = AnimationSet.direction_of(screen_dir(step))
		hero.anim_t += delta * speed / BakedRules.WALK_SPEED
		if path.is_empty() and v == Vector2.ZERO:
			_on_arrived()
	var fz: float = grid.floor_at(hero.sim.x, hero.sim.y)
	hero.sim.z = lerpf(hero.sim.z, fz, minf(1.0, delta / BakedRules.Z_EASE_S)) if absf(fz - hero.sim.z) > 0.01 else fz


## A world-plane step as a screen direction (the 2:1 projection of BakedRules.project).
static func screen_dir(world_step: Vector2) -> Vector2:
	return Vector2(world_step.x - world_step.y, (world_step.x + world_step.y) / 2.0)


func _blockers() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for n: BakedActor in npcs:
		out.append(Vector2(n.sim.x, n.sim.y))
	if streets:
		for a in streets.actors:
			if a.visible:
				out.append(a.feet())
	return out


## Lift (bob), tint, depth crops and the x + y draw order of every character.
func _update_actors(_delta: float) -> void:
	var motion: bool = not frozen
	for n: BakedActor in npcs:
		n.lift = 1 if motion and fmod(_clock / NPC_BOB_PERIOD + float(n.get_meta("phase")), 1.0) < 0.5 else 0
	# The player's walk frames carry their own bob.
	hero.walking = walking and motion
	if not hero.walking:
		hero.anim_t = 0.0
	var all: Array[BakedActor] = npcs.duplicate()
	all.append(hero)
	if streets:
		all.append_array(streets.actors)
	if thief != null and is_instance_valid(thief) and thief.visible:
		all.append(thief)
	if gang != null and is_instance_valid(gang):
		for m: TownGang.GangMember in gang.members:
			if m.visible:
				all.append(m)
	all.sort_custom(func(a: BakedActor, b: BakedActor) -> bool: return a.sim.x + a.sim.y < b.sim.x + b.sim.y)
	for i: int in all.size():
		var a: BakedActor = all[i]
		a.z_index = i * 2
		a.refresh(proj, depth)
		a.set_tint(tint_at(a.sim))


func tint_at(p: Vector3) -> Color:
	var near: PackedInt32Array = light_index.near(p.x, p.y)
	if near.is_empty():
		return BakedRules.tint(ambient, [], p)
	var gain: Callable = Callable()
	if not frozen:
		var t: float = _clock
		gain = func(i: int) -> float:
			return 1.0 + BakedRules.FLICKER * BakedRules.flicker_noise(i, t) if BakedRules.is_warm(lights[i]) else 1.0
	return BakedRules.tint(ambient, lights, p, near, gain)


func _camera_target() -> Vector2:
	var feet: Vector2 = BakedRules.project(proj, hero.sim)
	return feet - Vector2(0, camera_lift) - Vector2(stage_size) / 2.0


## The camera's top-left clamped to the image (a smaller image is centred).
func clamp_camera(p: Vector2) -> Vector2:
	var out: Vector2 = p
	for axis: int in 2:
		var room: float = float(image_size[axis] - stage_size[axis])
		out[axis] = clampf(p[axis], 0.0, room) if room >= 0.0 else room / 2.0
	return out


## Applied in whole pixels.
func _apply_camera() -> void:
	camera.position = (cam_pos if _cam_fixed else clamp_camera(cam_pos)).round()
	stage.set_view_origin(camera.position)


## Recentre at once (after a transition).
func recentre() -> void:
	cam_pos = clamp_camera(_camera_target())
	_apply_camera()


func _update_location() -> void:
	GameState.location = {"kind": "baked", "scene_id": scene_id, "position": hero.sim,
		"name": str(data.get("title", scene_id))}


func _modal_open() -> bool:
	for c: Node in ui.get_children():
		if c is Modal or c is DialogueView:
			return true
	return false


# --- picking -------------------------------------------------------------------

## A stage pixel → background pixel.
func stage_to_bg(p: Vector2) -> Vector2:
	return p + camera.position


func bg_to_stage(p: Vector2) -> Vector2:
	return p - camera.position


func npc_at(bg: Vector2) -> BakedActor:
	var best: BakedActor = null
	for n: BakedActor in npcs:
		if n.screen_rect().has_point(bg) and (best == null or n.z_index > best.z_index):
			best = n
	return best


func exit_at(w: Vector3) -> Dictionary:
	for e: Dictionary in exits:
		if BakedRules.in_rect(e["data"]["rect"], w):
			return e
	return {}


func _unhandled_input(event: InputEvent) -> void:
	if not control_enabled or frozen or Router.busy or _modal_open():
		return
	if event is InputEventMouseMotion:
		var bgp: Vector2 = stage_to_bg(stage.ui_to_stage(event.position))
		Cursors.use("examine" if npc_at(bgp) != null else "default")
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var sp: Vector2 = stage.ui_to_stage(event.position)
		if not Rect2(Vector2.ZERO, Vector2(stage_size)).has_point(sp):
			return
		click_at(stage_to_bg(sp))
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact"):
		_interact()
		get_viewport().set_input_as_handled()


## Click to move (section 10.3): the point on the floor at groundZ, path-found and smoothed.
## On an NPC: walk up and talk. On an exit: walk in and take it.
func click_at(bg: Vector2) -> bool:
	_cancel_order()
	var who: BakedActor = npc_at(bg)
	if streets and not who:
		for enemy in streets.actors:
			if enemy.visible and enemy.hostile and enemy.screen_rect().has_point(bg):
				return order_move(enemy.feet())
	var w: Vector3 = BakedRules.unproject(proj, bg, ground_z)
	if who != null:
		_pending_talk = who
		var to := Vector2(who.sim.x, who.sim.y)
		var at := Vector2(hero.sim.x, hero.sim.y)
		if at.distance_to(to) <= BakedRules.TALK_RANGE:
			_on_arrived()
			return true
		w = Vector3(to.x + (at - to).normalized().x * 16.0, to.y + (at - to).normalized().y * 16.0, ground_z)
	else:
		_pending_exit = exit_at(w)
	return order_move(Vector2(w.x, w.y), who == null)


func order_move(to: Vector2, show_marker: bool = true) -> bool:
	var start := Vector2(hero.sim.x,hero.sim.y)
	var p := streets.path_around_people(start,to) if streets else grid.find_path(start,to,body_radius)
	if p.is_empty():
		_pending_exit = {}
		_pending_talk = null
		return false
	path = p
	if show_marker:
		var end: Vector2 = p[p.size() - 1]
		marker = Vector3(end.x, end.y, grid.floor_at(end.x, end.y))
	marker_node.queue_redraw()
	return true


func _cancel_order() -> void:
	path = PackedVector2Array()
	marker = Vector3.INF
	_pending_exit = {}
	_pending_talk = null
	if marker_node != null:
		marker_node.queue_redraw()


func _on_arrived() -> void:
	if _pending_talk != null:
		var who: BakedActor = _pending_talk
		_pending_talk = null
		_face(who)
		talk_to(who)
	elif not _pending_exit.is_empty():
		var e: Dictionary = _pending_exit
		_pending_exit = {}
		if BakedRules.in_rect(e["data"]["rect"], hero.sim):
			take_exit(e["data"])


func _face(who: BakedActor) -> void:
	var d := Vector2(who.sim.x - hero.sim.x, who.sim.y - hero.sim.y)
	if d.length() > 0.001:
		facing = d.normalized()
		hero.facing = AnimationSet.direction_of(screen_dir(d))


func _interact() -> void:
	var door := _exit_here()
	if not door.is_empty() and door.data.id == "herbalist_door":
		take_exit(door.data)
		return
	if altar_in_reach():
		use_altar()
		return
	if gang_in_reach() != null:
		talk_to_gang()
		return
	var who: BakedActor = npc_in_reach()
	if who != null:
		_face(who)
		talk_to(who)
		return
	var e: Dictionary = _exit_here()
	if not e.is_empty():
		take_exit(e["data"])


## The nearest NPC within TALK_RANGE that the player faces.
func npc_in_reach() -> BakedActor:
	var best: BakedActor = null
	var best_d: float = BakedRules.TALK_RANGE
	var at := Vector2(hero.sim.x, hero.sim.y)
	for n: BakedActor in npcs:
		var d: Vector2 = Vector2(n.sim.x, n.sim.y) - at
		var dist: float = d.length()
		if dist <= best_d and (dist < 0.001 or facing.dot(d / dist) >= TALK_FACING):
			best_d = dist
			best = n
	return best


func _exit_here() -> Dictionary:
	for e: Dictionary in exits:
		if e["inside"] and not e["data"].get("edge", false):
			return e
	return {}


func _update_prompt() -> void:
	var text: String = ""
	var who: BakedActor = npc_in_reach()
	var door := _exit_here()
	if not door.is_empty() and door.data.id == "herbalist_door":
		text = door.data.prompt
	elif altar_in_reach():
		text = str(ThiefRules.cfg().get("altar", {}).get("prompt", ""))
	elif gang_in_reach() != null:
		text = Data.text("town.hooligans.talk")
	elif who != null and streets and who.preset == "watchman":
		text = "Captain of the Watch"
	elif who != null:
		text = str(Data.doc("npc_lines").get("lines", {}).get(who.preset, {}).get("name", who.preset))
	else:
		var e: Dictionary = _exit_here()
		if not e.is_empty():
			text = str(e["data"].get("prompt", ""))
	if text.is_empty():
		prompt.hide_prompt()
		return
	var head: Vector2 = bg_to_stage(BakedRules.project(proj, hero.sim)) + Vector2(0, -float(hero.size().y) + 2.0)
	prompt.show_prompt(text, stage.stage_to_ui(head))


# --- the Thief -------------------------------------------------------------------

## Puts the Thief on the map when town_thief.json allows it (Ashford, night or midnight, after
## the prologue, not on a night that already ended with him). `force`: debug.
func spawn_thief(force: bool = false) -> TownThief:
	if thief != null and is_instance_valid(thief):
		return thief
	if not force and not ThiefRules.can_appear(scene_id, GameState.time_hours, GameState.flags):
		return null
	if scene_id != str(ThiefRules.cfg().get("scene", "ashford")):
		return null
	thief = preload("res://scenes/explore_baked/town_thief.tscn").instantiate() as TownThief
	actors_root.add_child(thief)
	thief.setup(self)
	thief.caught.connect(_on_thief_caught)
	thief.escaped.connect(_on_thief_escaped)
	return thief


## Caught: a battle on the street. Unseen gives an ambush; a group of 1–3 by the night.
func _on_thief_caught(unseen: bool) -> void:
	var c: Dictionary = ThiefRules.cfg()
	var n: int = ThiefRules.group_size(ThiefRules.night_index(GameState.flags), thief.rng)
	var ids: Array = []
	for i: int in n:
		ids.append(ThiefRules.DEF_ID)
	_cancel_order()
	prompt.hide_prompt()
	Router.go({"battle": {"enemies": ids, "arena": str(c.get("arena", {}).get("id", "graveyard")),
			"ambush": unseen and bool(c.get("ambushIfUnseen", true))},
		"return": {"scene": scene_id, "position": [hero.sim.x, hero.sim.y, hero.sim.z]}})


## Through a gate: gone into the dark for the night.
func _on_thief_escaped() -> void:
	GameState.set_flag(ThiefRules.FLAG_GONE)
	Toast.show_on(ui, str(ThiefRules.cfg().get("goneLine", Data.text("town.thief.gone"))))
	thief.queue_free()
	thief = null


# --- the hooligans -----------------------------------------------------------------

## Puts the gang outside the tavern when town_hooligans.json allows it (Ashford, night or
## midnight, after the prologue, from night 2, not again on a night that already ended with
## them). The gang comes from gangByNight. `force`: debug (night 2's gang when none is due).
func spawn_gang(force: bool = false, ids: Array = []) -> TownGang:
	if gang != null and is_instance_valid(gang):
		return gang
	var c: Dictionary = HumanRules.town_cfg()
	if scene_id != str(c.get("scene", "ashford")):
		return null
	if not force and (not GameState.busy_reason.is_empty() \
			or not HumanRules.can_appear(scene_id, GameState.time_hours, GameState.flags, c)):
		return null
	gang = TownGang.new()
	gang.rng.randomize()
	if ids.is_empty():
		ids = HumanRules.gang_for_night(ThiefRules.night_index(GameState.flags), gang.rng, c)
		if ids.is_empty():
			ids = c.get("gangByNight", {}).get(str(int(c.get("appears", {}).get("fromNight", 2))), ["hooligan", "hooligan"])
	add_child(gang)
	gang.setup(self, ids, c)
	gang.brawl.connect(_on_gang_brawl)
	gang.gone.connect(_on_gang_gone)
	return gang


## A gang member Aldric can talk to (in talkUnits, facing him, before they charge), or null.
func gang_in_reach() -> TownGang.GangMember:
	if gang == null or not is_instance_valid(gang):
		return null
	return gang.talk_target(Vector2(hero.sim.x, hero.sim.y), facing)


func talk_to_gang() -> void:
	_cancel_order()
	prompt.hide_prompt()
	var result: String = await gang.talk(ui)
	if result == "sent_home":
		HumanRules.talked_home(GameState, gang.ids.size())
	else:
		_on_gang_brawl()


## The fight: the whole gang, hooligans in front, the brawler behind while there is room.
func _on_gang_brawl() -> void:
	if gang == null:
		return
	var c: Dictionary = HumanRules.town_cfg()
	var ids: Array = gang.ids.duplicate()
	GameState.set_flag(HumanRules.FLAG_GONE)
	_cancel_order()
	prompt.hide_prompt()
	Router.go({"battle": {"enemies": ids, "arena": str(c.get("arena", {}).get("id", "graveyard")),
			"banner": str(c.get("banner", ""))},
		"return": {"scene": scene_id, "position": [hero.sim.x, hero.sim.y, hero.sim.z]}})


## Sent home: they walked off through a gate.
func _on_gang_gone() -> void:
	if gang != null:
		gang.queue_free()
	gang = null


# --- the chapel altar (the stolen candlestick) ---------------------------------------

func _altar() -> Dictionary:
	var a: Dictionary = ThiefRules.cfg().get("altar", {})
	return a if str(a.get("scene", "")) == scene_id else {}


## The player stands at the altar with the candlestick in the bag.
func altar_in_reach() -> bool:
	var a: Dictionary = _altar()
	if a.is_empty() or not GameState.has_item(ThiefRules.key_item()):
		return false
	var p: Array = a["point"]
	return Vector2(hero.sim.x, hero.sim.y).distance_to(Vector2(float(p[0]), float(p[1]))) <= float(a.get("radiusUnits", 44))


## The candlestick goes back: Malachai's line (a voice from the sacristy when he is not in the
## party), the quest ends and its reward (2 Holy Water) goes into the bag.
func use_altar() -> void:
	var line: String = ThiefRules.return_candlestick(GameState, GameState.party.has("malachai"))
	if not line.is_empty():
		await _say_line(line)


## A spared Thief brought it back himself: the beat plays the first time the party comes in.
func _altar_beat_due() -> bool:
	return not _altar().is_empty() and GameState.flag(ThiefRules.FLAG_RETURNED_BY_THIEF) \
		and not GameState.flag(ThiefRules.FLAG_RETURNED) and not GameState.has_item(ThiefRules.key_item())


func _altar_beat() -> void:
	if not _altar_beat_due():
		return
	await use_altar()


## One line in the dialogue box ("Name: \"text\"" splits into speaker and words).
func _say_line(line: String) -> void:
	_cancel_order()
	prompt.hide_prompt()
	var who: String = ""
	var text: String = line
	var k: int = line.find(": ")
	if k > 0 and k < 40:
		who = line.substr(0, k)
		text = line.substr(k + 2)
	var dv := DialogueView.new()
	dv.standalone = true
	ui.add_child(dv)
	await get_tree().process_frame
	await dv.say(who, text)
	dv.queue_free()


# --- talking -------------------------------------------------------------------

## The placeholder line of the NPC's preset (data/npc_lines.json; TODO(writing)).
func talk_to(who: BakedActor) -> void:
	if streets and who.preset == "watchman":
		_cancel_order()
		prompt.hide_prompt()
		preload("res://hunt/captain.gd").new().open()
		return
	if scene_id == "tavern" and who.preset == "barkeep":
		_cancel_order()
		prompt.hide_prompt()
		preload("res://recovery/inn.gd").new().open()
		return
	var line: Dictionary = Data.doc("npc_lines").get("lines", {}).get(who.preset, {})
	if line.is_empty():
		return
	_cancel_order()
	prompt.hide_prompt()
	var dv := DialogueView.new()
	dv.standalone = true
	ui.add_child(dv)
	await get_tree().process_frame  # the key that opened the box does not also close it
	var words := str(line.get("text", ""))
	if streets and CityHunt.safe(GameState):
		words = "Fresh fish on the stalls again. We owe you our thanks." if who.preset=="herbalist" else "The children are back in the park. Bless you, my lord."
	await dv.say(str(line.get("name", "")),words)
	dv.queue_free()


# --- exits ---------------------------------------------------------------------

func _check_exits() -> void:
	for e: Dictionary in exits:
		var inside: bool = BakedRules.in_rect(e["data"]["rect"], hero.sim)
		var entered: bool = inside and not e["inside"]
		e["inside"] = inside
		if entered and e["data"].get("edge", false):
			take_exit(e["data"])
		elif inside and _pending_exit == e and path.is_empty():
			_pending_exit = {}
			take_exit(e["data"])


func take_exit(d: Dictionary) -> void:
	if _leaving:
		return
	_leaving = true
	_cancel_order()
	prompt.hide_prompt()
	if scene_id == "ashford" and d.id == "herbalist_door":
		Router.go({"shop":"town","back":{"scene":"ashford","spawn":"herbalist_door"}})
		return
	if d.get("to") == "world" and Campaign.won("chapel"):
		var target := exit_target(d)
		target.world.return_to = {"scene":scene_id,"spawn":str(d.id)}
		Router.go(target)
		return
	Router.go(exit_target(d), Router.FADE)


## The Router target of an exit: the world map (with the road) or a scene and spawn.
func exit_target(d: Dictionary) -> Dictionary:
	var to: String = str(d.get("to", ""))
	if to == "world":
		return PlaceTargets.world_exit(d)
	var t: Dictionary = {"scene": to, "from": scene_id}
	if d.get("spawn") != null:
		t["spawn"] = d["spawn"]
	return t


## The click marker: a small gold diamond on the floor where the player is going.
class MarkerDraw:
	extends Node2D
	var scene: BakedScene

	func _draw() -> void:
		if scene == null or scene.marker == Vector3.INF:
			return
		var p: Vector2 = BakedRules.project(scene.proj, scene.marker).floor()
		var gold := Color("#C9A961")
		for o: Vector2i in [Vector2i(0, -2), Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			draw_rect(Rect2(p + Vector2(o), Vector2.ONE), gold)
