class_name WorldScene
extends BakedScene
## The live atlas retains the original isometric simulation, region and encounter
## data. Stage coordinates are local to the zoomed Camera2D. All save points,
## trigger radii, A* waypoints and travel times remain in ground coordinates.
@export_group("Terrain speed")
@export_range(0.1, 2.0, 0.05) var road := 1.20
@export_range(0.1, 2.0, 0.05) var grassland := 1.0
@export_range(0.1, 2.0, 0.05) var forest := 0.75
@export_range(0.1, 2.0, 0.05) var mountain := 0.65
@export_range(0.1, 2.0, 0.05) var marsh := 0.50
@export_group("Atlas camera")
@export_range(0.5, 2.0, 0.05) var maximum_zoom := 1.1
const FIT := 0.25
var zoom := FIT
var zoom_goal := FIT
var follow := true
var panning := false
var focus_px := Vector2.ZERO
var miniature: WorldMiniature
var heading := Vector2.DOWN
var velocity := Vector2.ZERO
var atlas: World2MapScreen
var back: Dictionary = {}
var selected := ""
var pharmacy := ""
var route_visible := true

const SCENE_ID: String = "world2"
## Sprite centre above the feet: the camera follows this point.
const BODY_LIFT: float = 11.0
const REGION_HOLD_S: float = 0.5
const AUTOSAVE_HOURS: float = 2.0
const FLASH_S: float = 0.4
## Marsh wading: a ring every RIPPLE_EVERY seconds while moving, each growing for RIPPLE_LIFE.
const RIPPLE_EVERY: float = 0.4
const RIPPLE_LIFE: float = 0.6
const RIPPLE_COLOR := Color("#9AB0C4")
## Distance between footstep sounds (world units).
var recovery := preload("res://recovery/recovery.tres")
const ROW_DIRECTION: Dictionary[String, String] = {"down": "s", "left": "w", "right": "e", "up": "n"}

## The parsed world2.json, its grid and depth: shared by every visit (the A* grid of a
## million cells takes a moment to build).
static var _shared: Dictionary = {}

var locations: Array = []
var regions: Array = []
var row: String = "down"
var region: Dictionary = {}
var trigger: Dictionary = {}
var art_only: bool = false
var rng := RandomNumberGenerator.new()
const Journey = preload("res://wilderness/journey.gd")
var encounter_clock: Journey
## Arrival grace in ground units, consumed only by physical movement.
var grace: float = 0.0
var encountering: bool = false
var fx: World2Fx
var ripple: RippleDraw
var living: LivingFx
var particles: PixelParticles
## Shoreline warning effects and sign particles.
var signs: PixelParticles
## Near-water lookups (near_water.png, near_water_kind.png) and the bridge crossing.
var near_img: Image
var kind_img: Image
var bridge_watch := World2Rules.BridgeWatch.new()
var _lurk_t: float = 4.0
var _zone_overlay: Sprite2D
var _roads_overlay: Sprite2D
var _zone_cells: int = -1
## "full" / "reduced" / "off" from the target (captures), or "" to follow Settings.
var motion_target: String = ""
var deadzone: Vector2 = Vector2(48, 28)
var run_mult: float = 1.6
var _region_pending: String = ""
var _region_t: float = 0.0
var _hours_pending: float = 0.0
var _hours_since_save: float = 0.0
var _stride: float = 0.0
var _flash_layer: CanvasLayer
var _flash_rect: ColorRect


# --- loading -------------------------------------------------------------------

## world2.json, its depth and walk grid, built once per run.
static func shared() -> Dictionary:
	if not _shared.is_empty():
		return _shared
	var d: Dictionary = Data.doc("world2").duplicate()
	d["_path"] = Data.path_of("world2")
	var w: Dictionary = d["walk"]
	var grid: BakedRules.WalkGrid = World2Rules.make_grid(d, _img(str(w["image"])), _img(str(w["terrain"])), _img(str(w["floor"])))
	grid.nav_grid(World2Rules.body_radius(d))
	var dp: Dictionary = d["depth"]
	_shared = {"data": d, "grid": grid, "depth": BakedDepth.from_file(str(dp["bin"]), int(dp["width"]), int(dp["height"])),
		"lights": World2Rules.lights(d)}
	_shared["light_index"] = BakedRules.LightIndex.new(_shared["lights"])
	var pts: Variant = JsonIO.read(str(d["fx"]["points"]))
	_shared["fx_points"] = pts if pts is Dictionary else {}
	var wd: Dictionary = d["encounters"]["water"]
	_shared["near_water"] = _img(str(wd["nearWater"]))
	_shared["near_water_kind"] = _img(str(wd["nearWaterKind"]))
	return _shared


static func _img(path: String) -> Image:
	var img: Image = (load(path) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	return img


func _load(t: Dictionary) -> void:
	scene_id = SCENE_ID
	var sh: Dictionary = shared()
	data = sh["data"]
	grid = sh["grid"]
	grid.set_speeds(PackedFloat32Array([0.0,road,grassland,forest,marsh,road,grassland,mountain]))
	var state: Dictionary = t.get("world",{})
	zoom = clampf(float(state.get("zoom",FIT)),FIT,maximum_zoom)
	zoom_goal = zoom
	heading = Vector2.RIGHT.rotated(int(state.get("sector",2))*PI/4)
	back = state.get("return_to",{})
	route_visible = bool(state.get("route",true))
	depth = sh["depth"]
	lights = sh["lights"]
	light_index = sh["light_index"]
	near_img = sh["near_water"]
	kind_img = sh["near_water_kind"]
	proj = World2Rules.PROJ
	image_size = Vector2i(int(data["size"][0]), int(data["size"][1]))
	ambient = data["ambient"]["color"]
	locations = data["locations"]
	regions = data["regions"]
	stage_size = Vector2i(int(data["stage"]["size"][0]), int(data["stage"]["size"][1]))
	camera_lift = BODY_LIFT
	camera_lerp = float(data["camera"]["follow"])
	deadzone = Vector2(float(data["camera"]["deadzone"][0]), float(data["camera"]["deadzone"][1]))
	body_radius = World2Rules.body_radius(data)
	walk_speed = float(data["player"]["walkSpeed"])
	run_mult = float(data["player"]["runMult"])
	art_only = bool(t.get("art_only", false))
	motion_target = str(t.get("motion", "off" if art_only else ""))
	rng.seed = int(t.get("seed", Time.get_ticks_usec()))
	if Fx.capture_mode:
		rng.seed = 1
	encounter_clock = Journey.new(GameState.wilderness,rng.seed)
	bridge_watch.crossing = GameState.wilderness.get("bridge",false)
	grace = float(GameState.wilderness.get("arrival",recovery.step_distance))


func _build_world() -> void:
	super._build_world()
	stage.painted = true
	stage.viewport.snap_2d_transforms_to_pixel = false
	stage.viewport.snap_2d_vertices_to_pixel = false
	stage.grade.set_shader_parameter("fog",0.15)
	stage.grade.set_shader_parameter("patina",0.0)
	stage.grade.set_shader_parameter("edge",0.27)
	stage.relayout()
	# Rain belongs to the individual scenes. The atlas has local weather.
	stage.weather.modulate.a = 0.0
	marker_node.visible = false
	living = LivingFx.new()
	living.name = "LivingFx"
	add_child(living)
	living.setup(world_root.get_node("Background"),data["fx"],Paint.sheet("kingdom"))
	var roads := KingdomChart.road_mask(grid)
	for material: ShaderMaterial in living.materials:
		material.set_shader_parameter("roads",roads)
		material.set_shader_parameter("show_roads",true)
	if not motion_target.is_empty():
		living.motion_override = {"full": 1.0, "reduced": 0.5, "off": 0.0}.get(motion_target, 1.0)
	particles = PixelParticles.new()
	particles.name = "Particles"
	particles.wind = living.wind
	world_root.add_child(particles)
	world_root.move_child(particles, 1)  # over the background, under the actors
	var warm: Array[Vector2] = []
	for l: Dictionary in lights:
		if BakedRules.is_warm(l):
			warm.append(World2Rules.project(Vector3(l["x"], l["y"], l["z"])).round())
	particles.setup(data["fx"]["particles"], shared()["fx_points"], warm, int(rng.seed % 100000))
	if art_only:
		KingdomChart.decorate(world_root)
	else:
		fx = World2Fx.new()
		fx.name = "Ambient"
		fx.z_index = 3
		world_root.add_child(fx)
		fx.setup(self)
	signs = PixelParticles.new()
	signs.name = "WaterSigns"
	signs.emitting = false
	signs.cap = 120
	signs.z_index = 2999
	world_root.add_child(signs)
	ripple = RippleDraw.new()
	ripple.name = "Ripple"
	ripple.scene = self
	ripple.z_index = 3000
	world_root.add_child(ripple)
	_flash_layer = CanvasLayer.new()
	_flash_layer.layer = 5
	stage.add_to_stage(_flash_layer)
	_flash_rect = ColorRect.new()
	_flash_rect.size = Vector2(stage_size)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://wilderness/veil.gdshader")
	m.set_shader_parameter("motion",Settings.motion_level)
	_flash_rect.material = m
	_flash_rect.visible = false
	_flash_layer.add_child(_flash_rect)


func _build_hero(t: Dictionary) -> void:
	hero = BakedActor.new("player")
	var pl: Dictionary = data["player"]
	hero.feet_row = int(pl["feetRow"])
	hero.set_shadow_size(Vector2i(int(pl["shadow"][0]), int(pl["shadow"][1])))
	hero.set_silhouette(true)
	hero.set_animations(walker_animations(pl))
	var p: Vector3 = spawn_point(t)
	var free: Vector2 = grid.nearest_free(Vector2(p.x, p.y), body_radius)
	hero.sim = Vector3(free.x, free.y, grid.floor_at(free.x, free.y))
	var w: Variant = t.get("world")
	if w is Dictionary and ROW_DIRECTION.has(str(w.get("facing", ""))):
		row = str(w["facing"])
	hero.facing = ROW_DIRECTION[row]
	actors_root.add_child(hero)
	hero.visible = false
	miniature = WorldMiniature.new()
	miniature.visible = not art_only
	miniature.z_index = 6
	world_root.add_child(miniature)
	if not (w is Dictionary and w.has("sector")):
		heading = {"down":Vector2.DOWN,"up":Vector2.UP,"left":Vector2.LEFT,"right":Vector2.RIGHT}[row]


## The walker sheet cut into frames (rows down/left/right/up; idle, then the walk frames).
static func walker_animations(pl: Dictionary) -> AnimationSet:
	var sheet: Image = _img(str(pl["sheet"]))
	var fw: int = int(pl["frame"][0])
	var fh: int = int(pl["frame"][1])
	var a := AnimationSet.new()
	a.fps = float(pl["fps"])
	var rows: Array = pl["rows"]
	var ncols: int = (pl["cols"] as Array).size()
	for r: int in rows.size():
		var dir: String = ROW_DIRECTION[str(rows[r])]
		var idle: Array[Texture2D] = []
		var walk: Array[Texture2D] = []
		for c: int in ncols:
			var tex := ImageTexture.create_from_image(sheet.get_region(Rect2i(c * fw, r * fh, fw, fh)))
			if c == 0:
				idle.append(tex)
			else:
				walk.append(tex)
		a.add("idle", dir, idle)
		a.add("walk", dir, walk)
		if r == 0:
			a.fallback = idle[0]
	return a


func _build_ui() -> void:
	super._build_ui()
	if art_only:
		return
	atlas = World2MapScreen.new(self)
	ui.add_child(atlas)
	ui.move_child(atlas,0)

## {"world": {"pos": [...]}} or {"world": {"spawn": id}}; else the east gate of Ashford.
func spawn_point(t: Dictionary) -> Vector3:
	var w: Variant = t.get("world", {})
	if w is Dictionary:
		if w.get("pos") is Array:
			var a: Array = w["pos"]
			return Vector3(float(a[0]), float(a[1]), float(a[2]) if a.size() > 2 else 0.0)
		if data["spawns"].has(str(w.get("spawn", ""))):
			return World2Rules.spawn(data, str(w["spawn"]))
	return World2Rules.spawn(data, PlaceTargets.DEFAULT_WORLD_SPAWN)


func _entered(t: Dictionary) -> void:
	if t.get("camera") is Array:
		zoom = 1.0
		zoom_goal = zoom
		cam_pos = Vector2(t.camera[0],t.camera[1])
		_cam_fixed = true
	else:
		cam_pos = clamp_camera(_camera_target())
	_apply_camera()
	_update_actors(0.0)
	region = World2Rules.region_at(regions, hero.sim.x, hero.sim.y)
	_region_pending = str(region.get("id",""))
	trigger = World2Rules.trigger_at(locations,hero.sim.x,hero.sim.y)
	if not trigger.is_empty():
		GameState.discover(trigger.id)
	_update_location()


func arrived() -> void:
	grace = float(GameState.wilderness.get("arrival",recovery.step_distance))
	GameState.wilderness.arrival = grace


## Opening from a menu restores the last expedition. Physical exits use
## their own gate spawn. Return targets never nest other atlas states.
static func expedition(origin: Dictionary) -> Dictionary:
	var world: Dictionary = GameState.flags.get("atlas_position",{"spawn":PlaceTargets.DEFAULT_WORLD_SPAWN}).duplicate(true)
	world["return_to"] = origin
	return {"world":world}


func close_atlas(chapter := "") -> void:
	_cancel_order()
	var state: Dictionary = return_target().world
	state.erase("return_to")
	GameState.flags["atlas_position"] = state
	if chapter != "":
		Router.go({"campaign":chapter,"return_to":return_target()})
	elif not back.is_empty() and not back.has("campaign"):
		Router.go(back)
	else:
		Router.go({"scene":"ashford","spawn":"gate_east"})


func allows_autosave() -> bool:
	return control_enabled and not encountering and not art_only


func allows_save() -> bool:
	return allows_autosave() and GameState.busy_reason.is_empty()


## Rest from the pause menu where a rest location's trigger holds the feet.
func can_rest() -> bool:
	return allows_save() and bool(trigger.get("rest", false))


## Back here, as he stands now (after a battle).
func return_target() -> Dictionary:
	return {"world":{"pos":[hero.sim.x,hero.sim.y,hero.sim.z],"facing":row,
		"sector":miniature.sector,"zoom":zoom_goal,"route":route_visible,"return_to":back}}


func _update_location() -> void:
	GameState.location = {"kind": "world", "world": return_target()["world"], "name": str(region.get("name", ""))}


# --- per frame ---------------------------------------------------------------

func _process(delta: float) -> void:
	if not frozen:
		_clock += delta
	var active: bool = not frozen and not art_only and not Router.busy and control_enabled and not encountering \
		and not _modal_open() and not get_tree().paused
	walking = false
	if active:
		_move_player(delta)
	_update_actors(delta)
	_update_wading()
	if not _cam_fixed:
		_move_camera(delta)
	_apply_camera()
	var view := Rect2(cam_pos,Vector2(stage_size)/zoom)
	if fx:
		fx.advance(delta,view,World2Rules.project(hero.sim),living.motion_level())
	if active:
		_update_trigger()
		_update_region(delta)
	elif not art_only:
		prompt.hide_prompt()
	if not art_only:
		_update_location()
	_update_particles()
	signs.view = view
	signs.set_process(not frozen and not Fx.capture_mode)
	if active:
		_lurk(delta)
	_update_zone_overlay()
	_update_roads_overlay()
	ripple.advance(delta, walking and hero.wade_rows > 0 and not frozen)
	ripple.queue_redraw()


## The particles see the camera view, the wind and the clock; "Ambient motion" Full only.
func _update_particles() -> void:
	var lvl: String = motion_target if not motion_target.is_empty() else Settings.ambient_motion
	var on: bool = zoom > 0.44 and Settings.graphics == "high" and lvl == "full" and Debug.fx_particles and not frozen and not Fx.capture_mode and not art_only
	particles.visible = on
	particles.set_process(on and not Debug.fx_freeze)
	particles.emitting = on
	if not on and particles.count() > 0:
		particles.clear()
	particles.view = Rect2(cam_pos.round(),Vector2(stage_size)/zoom)
	particles.night = World2Rules.is_night(data, GameState.time_hours)


func ground() -> Vector2:
	return Vector2(hero.sim.x,hero.sim.y)


func _update_actors(delta: float) -> void:
	hero.walking = walking
	miniature.pose(World2Rules.project(hero.sim),heading,walking,Input.is_action_pressed("run"),
		delta, living.time*living.motion_level(),zoom,hero.wade_rows)


func _cancel_order() -> void:
	super._cancel_order()
	pharmacy = ""
	selected = ""
	velocity = Vector2.ZERO


func order_move(to: Vector2, show_marker: bool = true) -> bool:
	_cancel_order()
	var goal := grid.nearest_free(to,body_radius)
	if not grid.circle_free(goal.x,goal.y,body_radius):
		return false
	if atlas and not atlas.guide.is_empty() and atlas.guide[-1] == goal and grid.segment_free(ground(),atlas.guide[0],body_radius):
		path = atlas.guide.duplicate()
	else:
		path = grid.weighted_path(ground(),goal,body_radius)
	if path.is_empty():
		return false
	follow = true
	if show_marker:
		marker = Vector3(goal.x,goal.y,grid.floor_at(goal.x,goal.y))
	return true


## Manual steering accelerates over 50 ms. Short collision substeps prevent
## tunnelling on low frame rates and let automatic travel follow narrow bends.
func _move_player(delta: float) -> void:
	var v := Input.get_vector("move_left","move_right","move_up","move_down")
	var initial := ground()
	var factor := grid.speed_at(hero.sim.x,hero.sim.y)*(run_mult if Input.is_action_pressed("run") else 1.0)
	var speed := walk_speed * factor
	if v != Vector2.ZERO:
		if not path.is_empty() or selected != "" or pharmacy != "":
			_cancel_order()
		follow = true
		velocity = velocity.move_toward(BakedRules.screen_to_world_dir(v)*speed,speed*delta*20)
	else:
		velocity = velocity.move_toward(Vector2.ZERO,speed*delta*16)
	var budget := (speed if not path.is_empty() else velocity.length()) * minf(delta,0.12)
	var at := initial
	var dist := 0.0
	var moved := 0.0
	while budget > 0.0001:
		var auto := not path.is_empty()
		var step := path[0]-at if auto else velocity
		if auto and step.length() < 0.0001:
			path.remove_at(0)
			if path.is_empty():
				break
			continue
		# Sample terrain at each completed step, even at a low frame rate.
		var remaining := recovery.step_distance-encounter_clock.walked-dist
		step = step.limit_length(minf(remaining,minf(budget,1.5)))
		if step.is_zero_approx():
			break
		# The path planner verifies each segment with the same circle and step rule.
		var next := at+step if auto and grid.segment_free(at,at+step,body_radius) else grid.move_circle(at,step,body_radius)
		if next.distance_to(at) < 0.00001:
			if auto:
				_cancel_order()
			break
		moved += at.distance_to(next)
		dist += at.distance_to(next)
		budget -= step.length()
		at = next
		if dist+encounter_clock.walked >= recovery.step_distance-0.0002:
			hero.sim = Vector3(at.x,at.y,grid.floor_at(at.x,at.y))
			walked(dist)
			dist = 0.0
			if encountering:
				return
		if auto and at.distance_to(path[0]) < 0.001:
			path.remove_at(0)
			if path.is_empty():
				break
	if path.is_empty():
		selected = ""
		marker = Vector3.INF
	walking = moved>0.0001
	if walking:
		var dir := at-initial
		hero.sim.x = at.x
		hero.sim.y = at.y
		row = World2Rules.facing_row(dir,row)
		hero.facing = ROW_DIRECTION[row]
		heading = Vector2(dir.x-dir.y,dir.x+dir.y)
		hero.anim_t += delta*factor
	var fz := grid.floor_at(at.x,at.y)
	hero.sim.z = lerpf(hero.sim.z,fz,minf(1.0,delta/BakedRules.Z_EASE_S))
	if walking:
		walked(dist)
		grace = maxf(0,grace-moved)
		GameState.wilderness.arrival = grace


## After `dist` units on foot: time, footsteps, the encounter roll, the 2-hour autosave.
func walked(dist: float) -> void:
	if not is_finite(dist) or dist <= 0 or encountering or frozen or get_tree().paused or _modal_open():
		return
	var gains: Dictionary = recovery.walk(dist)
	if atlas and not gains.is_empty():
		atlas.show_recovery(gains)
	var h: float = dist * float(data["time"]["hoursPerUnit"])
	_hours_pending += h
	_hours_since_save += h
	if _hours_pending >= 1.0 / 60.0:
		GameState.advance_hours(_hours_pending)
		_hours_pending = 0.0
	_stride += dist
	if _stride >= recovery.step_distance:
		_stride = fmod(_stride, recovery.step_distance)
		var tdef: Dictionary = World2Rules.terrain_def(data, grid.terrain_at(hero.sim.x, hero.sim.y))
		Audio.sfx("step_" + str(tdef.get("footstep", "grass")))
	var code: int = grid.terrain_at(hero.sim.x, hero.sim.y)
	var wa: Dictionary = water_here()
	var night: bool = is_night()
	var zone: bool = World2Rules.in_water_zone(data, int(wa["near"]))
	var here := World2Rules.region_at(regions,hero.sim.x,hero.sim.y)
	var open := _rolls_open() and int(here.get("danger",0))>0 and Debug.encounter_rate>0
	var chance := encounter_clock.risk(data,here,code,zone,GameState.time_hours+_hours_pending,Debug.encounter_rate) if open else 0.0
	var on_bridge := code==World2Rules.code_of("bridge")
	var allowed := open and not encounter_clock.protected() and Journey.CONFIG.encounter_frequency_multiplier>0
	var bridge_hit := bridge_watch.step(data,on_bridge,night,allowed,encounter_clock.random)
	GameState.wilderness.bridge = bridge_watch.crossing
	var hostile := not HumanRules.on_road(data,code) and not on_bridge
	if encounter_clock.travel(dist,chance,hostile) or bridge_hit:
		ambush(encounter_target(wa,zone or bridge_hit,night,bridge_hit))
		return
	if _hours_since_save >= AUTOSAVE_HOURS and allows_save() and not Fx.capture_mode:
		_hours_since_save = 0.0
		_update_location()
		SaveService.autosave()


func danger() -> int:
	return int(World2Rules.region_at(regions, hero.sim.x, hero.sim.y).get("danger", 0))


## No rolls with encounters off, in the grace time, on bridges, inside a location, in UI.
## (Bridges have their own once-per-crossing ambush roll, under the same other rules.)
func encounters_allowed() -> bool:
	if grid.terrain_at(hero.sim.x, hero.sim.y) == World2Rules.code_of("bridge"):
		return false
	return _rolls_open()


func _rolls_open() -> bool:
	if Debug.encounters_off or Router.busy or grace > 0.0 or encountering or _modal_open():
		return false
	if not GameState.busy_reason.is_empty() or not control_enabled:
		return false
	return World2Rules.trigger_at(locations, hero.sim.x, hero.sim.y).is_empty()


## The water under Aldric: {near, kind} (near_water.png at his walk cell).
func water_here() -> Dictionary:
	return World2Rules.water_at(data, near_img, kind_img, hero.sim.x, hero.sim.y, grid.cell)


func is_night() -> bool:
	return World2Rules.is_night(data, GameState.time_hours)


## Marsh: the bottom rows are under water; a ripple ring at the feet while moving.
func _update_wading() -> void:
	var tdef: Dictionary = World2Rules.terrain_def(data, grid.terrain_at(hero.sim.x, hero.sim.y))
	hero.wade_rows = int(tdef.get("wading", 0))


func _camera_target() -> Vector2:
	return World2Rules.project(hero.sim) - Vector2(0,22) - Vector2(stage_size)/(2*zoom)


func clamp_camera(p: Vector2) -> Vector2:
	return p.clamp(Vector2.ZERO,(Vector2(image_size)-Vector2(stage_size)/zoom).max(Vector2.ZERO))


func _move_camera(delta: float) -> void:
	var k := 1.0-exp(-10.0*delta)
	var old := zoom
	zoom = lerpf(zoom,zoom_goal,k)
	if absf(zoom-zoom_goal) < 0.0003:
		zoom = zoom_goal
	cam_pos += focus_px*(1.0/old-1.0/zoom)
	if follow and not panning:
		cam_pos = cam_pos.lerp(clamp_camera(_camera_target()),k)
	cam_pos = clamp_camera(cam_pos)


func _apply_camera() -> void:
	camera.zoom = Vector2.ONE*zoom
	camera.position = cam_pos
	stage.set_view_origin(cam_pos*zoom)


func stage_to_bg(p: Vector2) -> Vector2:
	return cam_pos + p/zoom


func bg_to_stage(p: Vector2) -> Vector2:
	return (p-cam_pos)*zoom


func change_zoom(amount: float, point: Vector2) -> void:
	focus_px = point
	zoom_goal = clampf(zoom_goal*amount,FIT,maximum_zoom)
	follow = false


## Discovery the first time a trigger holds the feet.
func _update_trigger() -> void:
	var l: Dictionary = World2Rules.trigger_at(locations, hero.sim.x, hero.sim.y)
	if str(l.get("id", "")) == str(trigger.get("id", "")):
		return
	trigger = l
	if not l.is_empty() and GameState.discover(str(l["id"])):
		Toast.show_on(ui, Data.text("world2.discovered") % str(l["name"]))


## Delay the region name slightly to avoid flicker at borders.
func _update_region(delta: float) -> void:
	var r: Dictionary = World2Rules.region_at(regions, hero.sim.x, hero.sim.y)
	var id: String = str(r.get("id", ""))
	if id == str(region.get("id", "")):
		_region_pending = id
		return
	if id != _region_pending:
		_region_pending = id
		_region_t = 0.0
	_region_t += delta
	if _region_t >= REGION_HOLD_S:
		region = r


# --- interaction ---------------------------------------------------------------

## "Enter Ashford", "Look around: The Fallen Shrine"; "" where there is nothing to do.
static func prompt_text(l: Dictionary) -> String:
	if l.is_empty():
		return ""
	if l.get("enter") is Dictionary:
		return Data.text("world2.enter") % str(l["name"])
	if l.get("panel", false):
		return Data.text("world2.look") % str(l["name"])
	return ""


func allows_pause() -> bool:
	return not encountering


func _input(event: InputEvent) -> void:
	if panning and event.is_action_released("map_pan"):
		panning = false


func _unhandled_input(event: InputEvent) -> void:
	if art_only or not control_enabled or frozen or Router.busy or encountering or _modal_open():
		return
	if event.is_action("map_pan"):
		panning = event.pressed
		if panning:
			follow = false
	elif event is InputEventMouseMotion and panning:
		cam_pos = clamp_camera(cam_pos - event.relative*Vector2(stage_size)/stage.display.size/zoom)
	elif event.is_action_pressed("map_zoom_in") or event.is_action_pressed("map_zoom_out"):
		change_zoom(1.32 if event.is_action_pressed("map_zoom_in") else 1/1.32,stage.ui_to_stage(event.position))
	elif event.is_action_pressed("map_stop"):
		_cancel_order()
	elif event.is_action_pressed("map_walk"):
		var sp := stage.ui_to_stage(event.position)
		if not Rect2(Vector2.ZERO,Vector2(stage_size)).has_point(sp):
			return
		var id := atlas.location_at(event.position)
		if id != "":
			choose_destination(id)
		else:
			click_at(stage_to_bg(sp))
	elif event.is_action_pressed("map_center"):
		# Space is also Interact outside the atlas.
		follow = true
		panning = false
	elif event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("legend"):
		atlas.frame.toggle_legend()
	elif event.is_action_pressed("map_route"):
		route_visible = not route_visible
	elif event.is_action_pressed("map"):
		open_map()
	elif event.is_action_pressed("map_fast_travel") and selected != "":
		var l := World2Rules.location(data,selected)
		if can_fast_travel(l):
			travel_to(l)
	elif event.is_action_pressed("menu"):
		close_atlas()
	else:
		return
	get_viewport().set_input_as_handled()


const SHOPS := {"ashford":"town","watchers_keep":"city","greenholt":"village"}


func track_world_shop(id: String) -> void:
	if trigger.get("id","") == id:
		pharmacy = id
		interact()
	elif order_move(arrival_point(atlas.locations[id])):
		pharmacy = id
		selected = id


func choose_destination(id: String) -> void:
	var l := World2Rules.location(data,id)
	if l.is_empty():
		return
	if trigger.get("id","") == id:
		_cancel_order()
		interact()
	elif order_move(arrival_point(l)):
		selected = id


func click_at(bg: Vector2) -> bool:
	var w := World2Rules.click_to_floor(grid,bg,hero.sim.z)
	if not grid.walkable_at(w.x,w.y):
		return false
	return order_move(Vector2(w.x,w.y))


func chapter_here() -> String:
	if trigger.is_empty():
		return ""
	var chapter: String = {"stonebridge":"town","splitwood":"wood","watchers_keep":"city"}.get(trigger.id,"")
	return chapter if chapter != "" and Campaign.accessible(chapter) else ""


func can_fast_travel(l: Dictionary) -> bool:
	return bool(l.get("rest",false)) and GameState.is_discovered(l.id)


## E inside a trigger: enter the place, or open its panel.
func interact() -> void:
	var l: Dictionary = trigger
	if l.is_empty():
		if atlas and path.is_empty():
			var target := atlas.objective_location()
			if not target.is_empty():
				choose_destination(target.id)
		return
	if pharmacy == l.id:
		_cancel_order()
		if l.id == "ashford":
			var saved: Dictionary = return_target().world
			saved.erase("return_to")
			GameState.flags["atlas_position"] = saved
			var town := enter_target(l,hero.sim)
			town.track_shop = true
			Router.go(town)
		else:
			Router.go({"shop":SHOPS[l.id],"back":return_target()})
		return
	_cancel_order()
	var chapter := chapter_here()
	if chapter != "":
		close_atlas(chapter)
		return
	var e: Variant = l.get("enter")
	if e is Dictionary:
		prompt.hide_prompt()
		if e.has("manorNode") and Campaign.won("chapel") and not Campaign.won("foyer"):
			close_atlas("house" if Campaign.accessible("house") else ("wood" if Campaign.accessible("wood") else "town"))
			return
		var position_save: Dictionary = return_target().world
		position_save.erase("return_to")
		GameState.flags["atlas_position"] = position_save
		Router.go(enter_target(l,hero.sim))
	else:
		if l.id == "old_mill" and not QuestLogic.current_step(GameState,"q_hollin_boy").is_empty():
			GameState.set_flag("mill_searched")
		prompt.hide_prompt()
		var p := LocationPanel.new(l)
		p.rest_chosen.connect(rest)
		ui.add_child(p)


## Where entering a location leads: Ashford at the gate nearest to p, a scene's start,
## or the manor node (Morlaine's estate gate, E1).
static func enter_target(l: Dictionary, p: Vector3) -> Dictionary:
	var e: Dictionary = l["enter"]
	if e.has("manorNode"):
		return {"manor": str(e["manorNode"]), "from": "world"}
	var t: Dictionary = {"scene": str(e["scene"]), "from": "world"}
	if e.get("spawnFromGate", false):
		t["spawn"] = World2Rules.nearest_gate(Data.doc("world2"), p)["town"]
	return t


## Rest: the next 06:00, HP restored, autosave.
func rest() -> void:
	GameState.rest_until_morning()
	SaveService.autosave()
	Toast.show_on(ui, Data.text("world.rested"), GameState.clock_text())


func open_map() -> void:
	if _modal_open():
		return
	follow = true
	focus_px = Vector2(stage_size)*0.5
	zoom_goal = FIT if zoom_goal > FIT else 0.74


## Fast travel (map screen): time for the path, no encounters, arrival beside the trigger.
func travel_to(l: Dictionary) -> bool:
	var goal: Vector2 = arrival_point(l)
	var p := path if not path.is_empty() and path[-1] == goal else grid.weighted_path(ground(),goal,body_radius)
	if p.is_empty():
		return false
	var length: float = BakedRules.WalkGrid.path_length(Vector2(hero.sim.x, hero.sim.y), p)
	GameState.advance_hours(length * float(data["time"]["hoursPerUnit"]))
	_cancel_order()
	var dest := return_target()
	dest.world.pos = [goal.x,goal.y,grid.floor_at(goal.x,goal.y)]
	Router.go(dest)
	return true


## The walkable spot nearest to a location's trigger centre (fast-travel arrival).
func arrival_point(l: Dictionary) -> Vector2:
	var c: Array = l["trigger"]["center"]
	return grid.nearest_free(Vector2(float(c[0]), float(c[1])), body_radius)


# --- encounters ----------------------------------------------------------------

## Warning and transition are cosmetic. Skipping never rerolls the encounter.
func ambush(bt: Dictionary = {}) -> void:
	if encountering:
		return
	encountering = true
	_cancel_order()
	walking = false
	prompt.hide_prompt()
	if bt.is_empty():
		bt = encounter_target()
	var fight: Dictionary = bt.battle
	encounter_clock.remember(fight.enemies)
	_flash_rect.visible = true
	var duration := FLASH_S
	if Settings.danger_warnings:
		duration = 1.65
		if fight.get("drowned",false):
			Toast.show_on(ui,"From Beneath the Water","Pale hands break the surface as the water begins to ripple.")
			var at: Variant = nearest_water_px(12)
			if at!=null and Settings.motion_level>0:
				_splash(at,data.encounters.water.beat)
		elif fight.get("bandits",false):
			Toast.show_on(ui,"Ambush!","A branch snaps behind you. Steel glints in the shadows.")
		else:
			Toast.show_on(ui,"The Restless Dead","A sudden chill passes through the trees. Something is moving.")
	var t := 0.0
	while t<duration and is_inside_tree():
		var k := smoothstep(0,duration*0.7,t)
		miniature.mantle.set_shader_parameter("flash",sin(PI*t/duration)*0.25*Settings.motion_level)
		(_flash_rect.material as ShaderMaterial).set_shader_parameter("amount",k)
		await get_tree().process_frame
		if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("ui_cancel"):
			break
		t += get_process_delta_time()
	if not is_inside_tree():
		return
	miniature.mantle.set_shader_parameter("flash",0.0)
	_flash_rect.visible = false
	Router.go(bt)


## Shoreline priority, then woodland parties, road bandits or regional undead.
func encounter_target(wa: Dictionary = {}, zone: bool = false, night: bool = false, bridge: bool = false) -> Dictionary:
	var here := World2Rules.region_at(regions,hero.sim.x,hero.sim.y)
	var code := grid.terrain_at(hero.sim.x,hero.sim.y)
	var dg := clampi(World2Rules.water_danger(data,danger(),zone,night),1,3)
	var dice := encounter_clock.random
	var water := bridge or (zone and World2Rules.water_pool_choice(data,wa.get("kind",""),dice.randf())=="water")
	var woods: bool = (code==World2Rules.code_of("forest") or here.id in Journey.CONFIG.wooded_regions) and here.id not in data.encounters.bandits.noRegions
	var form: Array
	var level := int(GameState.party.aldric.level)
	var cfg := encounter_clock.balance
	# Large packs of Drowned and crossbowmen can overwhelm a new party
	# well before reaching the more dangerous regions.
	var tier := mini(dg,2) if level<cfg.full_group_from_level else dg
	if water:
		var pool: Array = data.encounters.water.pools[str(tier)]
		if level<cfg.ranged_from_level:
			pool = cfg.early_water_groups
		form = encounter_clock.pool(pool,night)
	elif woods:
		form = encounter_clock.forest(level,dg,night)
	elif HumanRules.pool_choice(data,here,code,TimeOfDay.phase(GameState.time_hours),dice.randf())=="bandits":
		var pool: Array = data.encounters.bandits.pools[str(tier)]
		if level<cfg.ranged_from_level:
			pool = cfg.early_road_groups
		form = encounter_clock.pool(pool,night)
	else:
		form = encounter_clock.pool(data.encounters.pools[str(dg)],night)
	var b := {"enemies":form,"arena":"graveyard"}
	if form.has("bandit"):
		b.bandits = true
		b.arena = HumanRules.arena(data)
	if water:
		var ar: Dictionary = data["encounters"]["water"]["arena"]
		b = {"enemies": form, "arena": str(ar["use"]), "drowned": true, "bridge": bridge,
			"variant": {"id": str(ar["variant"]), "fogColor": str(ar["fogColor"])}}
	return {"battle":b,"return":return_target(),"wilderness":true,"woodland":woods and not water}


# --- water: warnings and the ambush beat (drowned prompt §4) ------------------------------

## The nearest water cell (near = 0) within `cells` of Aldric, as a map pixel, or null.
func nearest_water_px(cells: int) -> Variant:
	var cx: int = floori(hero.sim.x / grid.cell)
	var cy: int = floori(hero.sim.y / grid.cell)
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: int = 1 << 30
	for dy: int in range(-cells, cells + 1):
		for dx: int in range(-cells, cells + 1):
			var x: int = cx + dx
			var y: int = cy + dy
			if x < 0 or y < 0 or x >= near_img.get_width() or y >= near_img.get_height():
				continue
			if near_img.get_pixel(x, y).r8 == 0 and dx * dx + dy * dy < best_d:
				best_d = dx * dx + dy * dy
				best = Vector2i(x, y)
	if best.x < 0:
		return null
	return _cell_px(best)


func _cell_px(c: Vector2i) -> Vector2:
	var wx: float = (c.x + 0.5) * grid.cell
	var wy: float = (c.y + 0.5) * grid.cell
	return World2Rules.project(Vector3(wx, wy, grid.floor_at(wx, wy))).round()


## 0.9 s before a drowned fight: Aldric stops, the nearest water within searchCells (or the
## water under the bridge) splashes, 2–3 hands break the surface among rings, and one intro
## line shows. Confirm skips the rest. Out of view: only the line.
func _splash(at: Vector2, beat: Dictionary) -> void:
	var n_spray: int = rng.randi_range(int(beat["splash"][0]), int(beat["splash"][1]))
	for i: int in n_spray:
		signs.spawn("spray", at + Vector2(rng.randi_range(-6, 6), rng.randi_range(-2, 2)),
			{"v": Vector2(rng.randf_range(-24, 24), -rng.randf_range(30, 60)), "life": 0.6})
	for i: int in rng.randi_range(int(beat["hands"][0]), int(beat["hands"][1])):
		var hp: Vector2 = at + Vector2(rng.randi_range(-10, 10), rng.randi_range(-4, 4))
		signs.spawn("hand", hp.round(), {"life": float(beat["seconds"])})
		signs.spawn("ripple", hp.round() + Vector2(0, 1), {"life": float(beat["seconds"]), "c": PixelParticles.RING, "grow": 4})


## At night in the zone, every 4–9 s: ripples and sometimes a pale hand in water within
## `radius` px of Aldric.
func _lurk(delta: float) -> void:
	if not Settings.danger_warnings:
		return
	var lurk: Dictionary = data["encounters"]["water"]["lurk"]
	if bool(lurk.get("onlyAtNight", true)) and not is_night():
		return
	if not World2Rules.in_water_zone(data, int(water_here()["near"])):
		return
	_lurk_t -= delta
	if _lurk_t > 0.0:
		return
	var ev: Array = lurk["rippleEverySeconds"]
	_lurk_t = rng.randf_range(float(ev[0]), float(ev[1]))
	var me: Vector2 = BakedRules.project(proj, hero.sim)
	var radius: float = float(lurk["radius"])
	var cells: int = ceili(radius / grid.cell)
	for i: int in 24:
		var c := Vector2i(floori(hero.sim.x / grid.cell) + rng.randi_range(-cells, cells),
			floori(hero.sim.y / grid.cell) + rng.randi_range(-cells, cells))
		if c.x < 0 or c.y < 0 or c.x >= near_img.get_width() or c.y >= near_img.get_height() or near_img.get_pixel(c.x, c.y).r8 != 0:
			continue
		var p: Vector2 = _cell_px(c)
		if p.distance_to(me) > radius:
			continue
		for k: int in rng.randi_range(1, 2):
			signs.spawn("ripple", p + Vector2(k * 3, k), {"life": float(lurk["rippleLifeS"]), "c": PixelParticles.RING, "grow": 3 + k})
		if rng.randf() < float(lurk["handChance"]):
			signs.spawn("hand", p, {"life": float(lurk["handLifeS"])})
		return


## F1 → Water: the near-water zone tinted like reference/water/near_water_zone_debug.png
## (land within nearWaterCells of water, red at half strength). Rebuilt when the setting moves.
func _update_zone_overlay() -> void:
	var want: bool = Debug.show_water_zone and not art_only
	if not want:
		if _zone_overlay != null:
			_zone_overlay.visible = false
		return
	var n: int = int(data["encounters"]["water"]["nearWaterCells"])
	if _zone_overlay == null or _zone_cells != n:
		_zone_cells = n
		if _zone_overlay == null:
			_zone_overlay = Sprite2D.new()
			_zone_overlay.centered = false
			_zone_overlay.name = "WaterZone"
			world_root.add_child(_zone_overlay)
			world_root.move_child(_zone_overlay, 1)
		_zone_overlay.texture = ImageTexture.create_from_image(zone_image(n))
	_zone_overlay.visible = true


## F1 → Humans: the road and paved cells where a fight may be bandits (allowed regions,
## danger ≥ 1), tinted amber. Built once.
func _update_roads_overlay() -> void:
	var want: bool = Debug.show_bandit_roads and not art_only
	if not want:
		if _roads_overlay != null:
			_roads_overlay.visible = false
		return
	if _roads_overlay == null:
		_roads_overlay = Sprite2D.new()
		_roads_overlay.centered = false
		_roads_overlay.name = "BanditRoads"
		world_root.add_child(_roads_overlay)
		world_root.move_child(_roads_overlay, 1)
		_roads_overlay.texture = ImageTexture.create_from_image(roads_image())
	_roads_overlay.visible = true


func roads_image() -> Image:
	var img := Image.create_empty(image_size.x, image_size.y, false, Image.FORMAT_RGBA8)
	var col := Color(0.95, 0.66, 0.2, 0.55)
	for cy: int in grid.rows:
		for cx: int in grid.cols:
			var code: int = grid.terrain_cell(cx, cy)
			if not HumanRules.on_road(data, code):
				continue
			var wx: float = (cx + 0.5) * grid.cell
			var wy: float = (cy + 0.5) * grid.cell
			if not HumanRules.bandits_allowed(data, World2Rules.region_at(regions, wx, wy), code):
				continue
			var p: Vector2 = _cell_px(Vector2i(cx, cy))
			img.fill_rect(Rect2i(int(p.x) - 4, int(p.y) - 2, 8, 4).intersection(Rect2i(Vector2i.ZERO, image_size)), col)
	return img


func zone_image(n: int) -> Image:
	var img := Image.create_empty(image_size.x, image_size.y, false, Image.FORMAT_RGBA8)
	var col := Color(0.86, 0.16, 0.12, 0.5)
	var bytes: PackedByteArray = near_img.get_data()
	var w: int = near_img.get_width()
	var fmt_step: int = bytes.size() / (w * near_img.get_height())
	for i: int in range(0, w * near_img.get_height()):
		var v: int = bytes[i * fmt_step]
		if v == 0 or v > n:
			continue
		var p: Vector2 = _cell_px(Vector2i(i % w, i / w))
		img.fill_rect(Rect2i(int(p.x) - 4, int(p.y) - 2, 8, 4).intersection(Rect2i(Vector2i.ZERO, image_size)), col)
	return img


# --- drawing ---------------------------------------------------------------------

## The marsh ripple: a 2-pixel ring at the feet that grows every RIPPLE_PERIOD while moving.
class RippleDraw:
	extends Node2D
	var scene: WorldScene
	## Live rings: {at: Vector2 (map px), age: float}.
	var rings: Array[Dictionary] = []
	var _since: float = 99.0

	## A new ring every RIPPLE_EVERY seconds while wading and moving; each grows for RIPPLE_LIFE.
	func advance(dt: float, wading: bool) -> void:
		_since += dt
		for r: Dictionary in rings:
			r["age"] = float(r["age"]) + dt
		rings = rings.filter(func(r: Dictionary) -> bool: return float(r["age"]) < RIPPLE_LIFE)
		if wading and _since >= RIPPLE_EVERY:
			_since = 0.0
			rings.append({"at": BakedRules.project(scene.proj, scene.hero.sim).floor(), "age": 0.0})

	## 2-pixel rings in #9AB0C4, Bayer-dithered to 50%.
	func _draw() -> void:
		for r: Dictionary in rings:
			var p: Vector2 = r["at"]
			var k: float = float(r["age"]) / RIPPLE_LIFE
			var rx: float = 3.0 + 6.0 * k
			var ry: float = maxf(1.0, rx / 2.0)
			var last := Vector2i(-99999, -99999)
			for i: int in 28:
				var a: float = TAU * i / 28.0
				var q := Vector2i(roundi(p.x + cos(a) * rx), roundi(p.y + sin(a) * ry))
				if q != last and Fx.bayer(q.x, q.y) < 0.5:
					draw_rect(Rect2(Vector2(q), Vector2(2, 1)), RIPPLE_COLOR)
				last = q
