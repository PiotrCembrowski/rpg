class_name TownThief
extends BakedActor
## The Thief on the Ashford map at night (thief prompt §3; town_thief.json). He walks his
## route between the storeroom, the cottage and the library on the walk grid (the player's
## A* setup), waits 2–4 s at each point, and watches a 100° cone ahead of him. Seen: he
## unshutters the lantern, a "!" pops over him and he runs for the nearest town gate, where
## he is gone for the night. Caught (the player reaches him): a battle, an ambush when he never
## saw the player coming. A Bayer-dithered warm glow from his shuttered lantern sits on the
## ground under him, bigger once he is spotted.
##
## He never walks through a closed door or into an interior: the town walk grid holds only
## the streets, and his points are the door spawns outside. He only appears after the
## prologue, so never in the chapel square while it plays.

signal caught(unseen: bool)
signal escaped

enum Mode { PATROL, WAIT, SPOTTED, FLEE, GONE }

var cfg: Dictionary = {}
var scene: Node        # BakedScene
var mode: Mode = Mode.PATROL
var route: Array[Vector2] = []
var route_i: int = 0
var gates: Array[Dictionary] = []   # {id, at: Vector2}
var path: PackedVector2Array = PackedVector2Array()
var look: Vector2 = Vector2(1, 0)   # world-plane facing (vision cone)
var moving: bool = false
var rng := RandomNumberGenerator.new()
var _wait_left: float = 0.0
var _mark_left: float = 0.0
var _t: float = 0.0
var _tex_sneak: Texture2D
var _tex_spotted: Texture2D
var glow: GlowPatch
var mark: Node2D
var debug_view: DebugView


func _init() -> void:
	super._init("thief")
	preset = "thief"


## Places him at the first route point. `scene` is the BakedScene (grid, proj, hero).
func setup(s: Node, c: Dictionary = {}) -> void:
	scene = s
	cfg = c if not c.is_empty() else ThiefRules.cfg()
	_tex_sneak = load(str(cfg["sprites"]["sneak"])) as Texture2D
	_tex_spotted = load(str(cfg["sprites"]["spotted"])) as Texture2D
	sprite.texture = _tex_sneak
	Paint.dress(mat,preset,Vector2(size()))
	var spawns: Dictionary = scene.data.get("spawn", {})
	route.clear()
	for id: Variant in cfg.get("route", []):
		var p: Array = spawns[str(id)]
		route.append(scene.grid.nearest_free(Vector2(float(p[0]), float(p[1])), scene.body_radius))
	gates.clear()
	for id: Variant in cfg.get("escapeGates", []):
		var g: Array = spawns[str(id)]
		gates.append({"id": str(id), "at": scene.grid.nearest_free(Vector2(float(g[0]), float(g[1])), scene.body_radius)})
	# He starts at the route point farthest from where the player comes in (never on top of
	# him at a door); his position is not saved.
	route_i = 0
	var hp := Vector2(scene.hero.sim.x, scene.hero.sim.y) if scene.hero != null else Vector2.ZERO
	for i: int in route.size():
		if route[i].distance_to(hp) > route[route_i].distance_to(hp):
			route_i = i
	sim = Vector3(route[route_i].x, route[route_i].y, scene.grid.floor_at(route[route_i].x, route[route_i].y))
	glow = GlowPatch.new()
	glow.name = "Glow"
	add_child(glow)
	move_child(glow, 1)  # over the contact shadow, under the sprite
	mark = Node2D.new()
	mark.name = "Mark"
	mark.z_index = 2
	mark.visible = false
	mark.draw.connect(_draw_mark)
	add_child(mark)
	_next_point()


func pos() -> Vector2:
	return Vector2(sim.x, sim.y)


func walk_speed() -> float:
	return BakedRules.WALK_SPEED * float(cfg.get("speedMult", {}).get("patrol", 0.55))


func flee_speed() -> float:
	return BakedRules.WALK_SPEED * float(cfg.get("speedMult", {}).get("flee", 1.15))


func unseen() -> bool:
	return mode == Mode.PATROL or mode == Mode.WAIT


func _next_point() -> void:
	route_i = (route_i + 1) % route.size()
	if route.size() > 1 and route[route_i].distance_to(pos()) < 1.0:
		route_i = (route_i + 1) % route.size()
	path = scene.grid.find_path(pos(), route[route_i], scene.body_radius)
	mode = Mode.PATROL


## One frame: catch, vision, then movement. `player` is the hero's world position.
func tick(delta: float, player: Vector2) -> void:
	if mode == Mode.GONE:
		return
	_t += delta
	if pos().distance_to(player) <= float(cfg.get("catchRadiusUnits", 40)):
		var was_unseen: bool = unseen()
		mode = Mode.GONE
		caught.emit(was_unseen)
		return
	if unseen() and ThiefRules.sees(pos(), look, player, scene.grid, cfg):
		spot()
	match mode:
		Mode.PATROL:
			if not _follow(delta, walk_speed()):
				mode = Mode.WAIT
				var w: Array = cfg.get("waitAtPointSec", [2, 4])
				_wait_left = rng.randf_range(float(w[0]), float(w[1]))
		Mode.WAIT:
			moving = false
			_wait_left -= delta
			if _wait_left <= 0.0:
				_next_point()
		Mode.SPOTTED:
			moving = false
			_mark_left -= delta
			if _mark_left <= 0.0:
				mark.visible = false
				mode = Mode.FLEE
				path = scene.grid.find_path(pos(), nearest_gate()["at"], scene.body_radius)
		Mode.FLEE:
			if not _follow(delta, flee_speed()):
				vanish()
	lift = 1 if moving and int(_t / float(cfg.get("bobPeriodSec", 0.25))) % 2 == 1 else 0
	glow.queue_redraw()
	_update_debug_view()


## F1 · Thief: the cone and the route, while the toggle is on.
func _update_debug_view() -> void:
	if Debug.show_thief_view and debug_view == null:
		debug_view = DebugView.new()
		debug_view.thief = self
		debug_view.z_index = 4000
		get_parent().add_child(debug_view)
	elif not Debug.show_thief_view and debug_view != null:
		debug_view.queue_free()
		debug_view = null
	if debug_view != null:
		debug_view.queue_redraw()


## He sees the player: lantern open, a 1-frame "!" and away to the nearest gate.
func spot() -> void:
	if not unseen():
		return
	mode = Mode.SPOTTED
	sprite.texture = _tex_spotted
	_key = []
	_mark_left = float(cfg.get("spottedMarkSec", 0.5))
	mark.visible = true
	mark.queue_redraw()
	glow.queue_redraw()


func nearest_gate() -> Dictionary:
	var best: Dictionary = gates[0]
	for g: Dictionary in gates:
		if pos().distance_to(g["at"]) < pos().distance_to(best["at"]):
			best = g
	return best


## At the gate: gone into the dark for the night.
func vanish() -> void:
	if debug_view != null:
		debug_view.queue_free()
		debug_view = null
	mode = Mode.GONE
	moving = false
	visible = false
	escaped.emit()


## Along the path at `speed`; false once at its end.
func _follow(delta: float, speed: float) -> bool:
	if path.is_empty():
		moving = false
		return false
	var at: Vector2 = pos()
	var to: Vector2 = path[0]
	var d: float = at.distance_to(to)
	var s: float = speed * delta
	var step: Vector2 = (to - at) if d <= s else (to - at) / d * s
	if d <= s:
		path.remove_at(0)
	if step.length() > 0.0001:
		look = step.normalized()
		var sd: Vector2 = BakedScene.screen_dir(step)
		if absf(sd.x) > 0.001:
			flip = sd.x < 0.0
	var moved: Vector2 = at + step
	sim.x = moved.x
	sim.y = moved.y
	sim.z = scene.grid.floor_at(moved.x, moved.y)
	moving = true
	return true


func _draw_mark() -> void:
	# "!" in two pixels' width over his head, dark outline, warm fill.
	var s: Vector2i = size()
	var x: float = sprite.position.x + s.x / 2.0 - 1.0
	var y: float = sprite.position.y - 12.0
	mark.draw_rect(Rect2(x - 1, y - 1, 4, 9), Color("#0E0C10"))
	mark.draw_rect(Rect2(x - 1, y + 9, 4, 4), Color("#0E0C10"))
	mark.draw_rect(Rect2(x, y, 2, 7), Color(str(cfg.get("glow", {}).get("color", "#F2B65A"))))
	mark.draw_rect(Rect2(x, y + 10, 2, 2), Color(str(cfg.get("glow", {}).get("color", "#F2B65A"))))


## The lantern's glow on the ground: a 2:1 ellipse of Bayer-dithered warm pixels (radius ~10 px,
## alpha at most 0.35), denser at the centre; never a smooth gradient.
class GlowPatch:
	extends Node2D
	const BAYER: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

	func _draw() -> void:
		var t: TownThief = get_parent()
		if t.scene == null or not t.visible:
			return
		var g: Dictionary = t.cfg.get("glow", {})
		var spotted: bool = not t.unseen()
		var r: int = int(g.get("spottedRadiusPx" if spotted else "radiusPx", 10))
		var a: float = minf(0.35, float(g.get("spottedAlpha" if spotted else "alpha", 0.3)))
		var col := Color(str(g.get("color", "#F2B65A")), a)
		var feet: Vector2 = BakedRules.project(t.scene.proj, t.sim)
		# Under the lantern in his hand (glow.lanternOffsetPx from the feet, unflipped).
		var lx: int = int(g.get("lanternOffsetPx", 0))
		var fx: int = floori(feet.x) + (-lx if t.flip else lx)
		var fy: int = floori(feet.y)
		var fd: float = t.sim.x + t.sim.y + t.sim.z
		for dy: int in range(-r / 2, r / 2 + 1):
			for dx: int in range(-r, r + 1):
				var q: float = pow(dx / float(r), 2) + pow(dy / (r / 2.0), 2)
				if q > 1.0:
					continue
				var px: int = fx + dx
				var py: int = fy + dy
				# Density falls off with distance, in Bayer order.
				if float(BAYER[posmod(py, 4) * 4 + posmod(px, 4)]) / 16.0 >= 1.0 - q:
					continue
				# Hidden where the scene stands in front of the floor under him (the contact
				# shadow's rule: on the floor plane one screen row down is two units of x + y).
				var sdep: int = t.scene.depth.at(px, py)
				if sdep > 0 and float(sdep) > fd + 2.0 * (py - feet.y) + 2.0:
					continue
				draw_rect(Rect2(px, py, 1, 1), col)


## F1 debug: his vision cone and his route, on the ground.
class DebugView:
	extends Node2D
	var thief: TownThief

	func _draw() -> void:
		if thief == null or thief.scene == null:
			return
		var proj: Dictionary = thief.scene.proj
		var z: float = thief.sim.z
		var pts: Array[Vector2] = []
		for p: Vector2 in thief.route:
			pts.append(BakedRules.project(proj, Vector3(p.x, p.y, z)))
		for i: int in range(1, pts.size()):
			draw_line(pts[i - 1], pts[i], Color(0.9, 0.8, 0.3, 0.8), 1.0)
		for p: Vector2 in pts:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(0.9, 0.8, 0.3))
		var v: Dictionary = thief.cfg.get("vision", {})
		var rng_u: float = float(v.get("rangeUnits", 384))
		var half: float = deg_to_rad(float(v.get("coneDeg", 100)) / 2.0)
		var at: Vector2 = thief.pos()
		var poly := PackedVector2Array([BakedRules.project(proj, thief.sim)])
		for k: int in 13:
			var dir: Vector2 = thief.look.rotated(-half + 2.0 * half * k / 12.0)
			# Each ray stops at the first wall cell.
			var end: Vector2 = at + dir * rng_u
			var n: int = int(rng_u / (thief.scene.grid.cell / 2.0))
			for s: int in n + 1:
				var p: Vector2 = at + dir * rng_u * s / n
				if not thief.scene.grid.walkable_at(p.x, p.y):
					end = p
					break
			poly.append(BakedRules.project(proj, Vector3(end.x, end.y, z)))
		draw_colored_polygon(poly, Color(1.0, 0.7, 0.3, 0.18))
		draw_polyline(poly + PackedVector2Array([poly[0]]), Color(1.0, 0.7, 0.3, 0.6), 1.0)
