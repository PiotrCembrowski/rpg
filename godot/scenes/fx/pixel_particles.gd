class_name PixelParticles
extends Node2D
## Whole-pixel particles in map pixels (living-water prompt §5), drawn with draw_rect at
## integer positions (GPUParticles2D is unreliable for 1-pixel art under pixel snapping).
## Spawns only inside `view` grown by `margin`, never past `cap` live particles, and drops
## particles that leave that area. Emitters read source points (fx_points.json, made by
## handoff/tools/water/export_fx_points.py) bucketed by 128 px cells:
##   spray + mist   waterfall feet          bubbles  marsh water
##   debris         rivers (per component)  leaves   lower canopy edges (autumn or green)
##   fireflies      grass near water / forest edges, at night   moths  warm lights
## Rates and caps come from world2.json fx.particles. Reusable: a scene supplies the points,
## lights and view. The drowned "lurk" signs and splashes spawn through spawn() too.

const BUCKET: int = 128
const GRAVITY: float = 120.0
const SPRAY := Color("#C4D0DA")
const RING := Color("#9AB0C4")
const DEBRIS := Color("#1E1A16")
const LEAF_AUTUMN := Color("#9A7034")
const LEAF_GREEN := Color("#46683A")
const FIREFLY := Color("#E8D890")
const MOTH := Color("#B8B0A0")
const HAND := Color("#B8BCAE")

var cfg: Dictionary = {}
var cap: int = 400
var margin: float = 32.0
var view: Rect2 = Rect2()
var night: bool = true
var emitting: bool = true
var wind: WorldWind = null
var time: float = 0.0
var rng := RandomNumberGenerator.new()
## Live particles: {kind, p: Vector2, v: Vector2, age, life, c: Color, ...}.
var parts: Array[Dictionary] = []
## Source points per emitter: {data: PackedInt32Array, stride: int, buckets: {Vector2i: PackedInt32Array}}.
var sources: Dictionary = {}
var lights: Array[Vector2] = []
var _acc: Dictionary = {}
var _moths: Dictionary = {}  # light index → live moths


func setup(p_cfg: Dictionary, points: Dictionary, p_lights: Array[Vector2], seed_value: int = 5) -> void:
	cfg = p_cfg
	cap = int(cfg.get("cap", 400))
	margin = float(cfg.get("margin", 32))
	rng.seed = seed_value
	lights = p_lights
	for k: String in ["falls", "marsh", "river", "leaves", "flies"]:
		var stride: int = {"falls": 3, "marsh": 2, "river": 4, "leaves": 3, "flies": 2}[k]
		add_source(k, PackedInt32Array(points.get(k, [])), stride)


## Registers a flat [x, y, ...] list of `stride` ints per point, bucketed for view queries.
func add_source(key: String, data: PackedInt32Array, stride: int) -> void:
	var buckets: Dictionary = {}
	for i: int in range(0, data.size(), stride):
		var cell := Vector2i(data[i] / BUCKET, data[i + 1] / BUCKET)
		if not buckets.has(cell):
			buckets[cell] = []  # a plain Array: a packed array taken from a Dictionary is a copy
		(buckets[cell] as Array).append(i)
	sources[key] = {"data": data, "stride": stride, "buckets": buckets}


## Indices (into the source's data) of the points inside `r`.
func points_in(key: String, r: Rect2) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not sources.has(key):
		return out
	var s: Dictionary = sources[key]
	var data: PackedInt32Array = s["data"]
	var buckets: Dictionary = s["buckets"]
	for cy: int in range(floori(r.position.y / BUCKET), floori(r.end.y / BUCKET) + 1):
		for cx: int in range(floori(r.position.x / BUCKET), floori(r.end.x / BUCKET) + 1):
			var b: Variant = buckets.get(Vector2i(cx, cy))
			if b == null:
				continue
			for i: int in b:
				if r.has_point(Vector2(data[i], data[i + 1])):
					out.append(i)
	return out


func spawn_area() -> Rect2:
	return view.grow(margin)


## Adds a particle when there is room and `p` is inside the view margin. Returns whether it did.
func spawn(kind: String, p: Vector2, extra: Dictionary = {}) -> bool:
	if parts.size() >= cap or not spawn_area().has_point(p):
		return false
	var d: Dictionary = {"kind": kind, "p": p, "v": Vector2.ZERO, "age": 0.0, "life": 1.0, "c": SPRAY}
	d.merge(extra, true)
	parts.append(d)
	return true


func count(kind: String = "") -> int:
	if kind.is_empty():
		return parts.size()
	return parts.filter(func(d: Dictionary) -> bool: return d["kind"] == kind).size()


func clear() -> void:
	parts.clear()
	_moths.clear()


func _process(delta: float) -> void:
	step(delta)
	queue_redraw()


## Emits, moves and retires particles.
func step(dt: float) -> void:
	time += dt
	if emitting:
		_emit(dt)
	var area: Rect2 = spawn_area()
	var keep: Array[Dictionary] = []
	for d: Dictionary in parts:
		d["age"] = float(d["age"]) + dt
		_move(d, dt)
		if float(d["age"]) < float(d["life"]) and area.has_point(d["p"]):
			keep.append(d)
		elif d["kind"] == "moth":
			_moths[int(d["light"])] = maxi(0, int(_moths.get(int(d["light"]), 1)) - 1)
	parts = keep


func _rate(key: String, per_second: float, dt: float) -> int:
	var a: float = float(_acc.get(key, 0.0)) + per_second * dt
	var n: int = floori(a)
	_acc[key] = a - n
	return n


func _emit(dt: float) -> void:
	var area: Rect2 = view
	var r: Dictionary = cfg.get("rates", {})
	# Waterfall spray and mist at each foot in view.
	var feet: PackedInt32Array = points_in("falls", area.grow(margin))
	var fd: PackedInt32Array = sources["falls"]["data"] if sources.has("falls") else PackedInt32Array()
	for i: int in feet:
		var base := Vector2(fd[i], fd[i + 1])
		var w: int = maxi(1, fd[i + 2])
		var per16: float = float(w) / 16.0  # rates are per 16 px of foot width
		for k: int in _rate("spray%d" % i, float(r.get("spray", 20.0)) * per16, dt):
			var up: float = rng.randf_range(4.0, 10.0)
			spawn("spray", base + Vector2(rng.randi_range(-w / 2, w / 2), 0), {"v": Vector2(rng.randf_range(-14, 14), -sqrt(2.0 * GRAVITY * up)), "life": 0.6})
		for k: int in _rate("mist%d" % i, float(r.get("mist", 2.0)) * per16, dt):
			spawn("mist", base + Vector2(rng.randi_range(-w / 2, w / 2), -1), {"v": Vector2(0, -20), "life": 0.6})
	# Marsh bubbles near the camera.
	for k: int in _rate("bubble", float(r.get("bubbles", 2.5)), dt):
		var p: Variant = _random_point("marsh", area)
		if p != null:
			spawn("bubble", p, {"life": 0.5, "c": RING})
	# River debris: one per few seconds per visible river.
	var comps: Dictionary = {}
	var rd: PackedInt32Array = sources["river"]["data"] if sources.has("river") else PackedInt32Array()
	for i: int in points_in("river", area):
		var c: int = rd[i + 3]
		if not comps.has(c):
			comps[c] = []
		(comps[c] as Array).append(i)
	for c: int in comps:
		if _rate("debris%d" % c, 1.0 / float(r.get("debrisEveryS", 3.0)), dt) > 0:
			var pick: Array = comps[c]
			var i: int = pick[rng.randi_range(0, pick.size() - 1)]
			var ang: float = rd[i + 2] / 255.0 * TAU
			spawn("debris", Vector2(rd[i], rd[i + 1]), {"v": Vector2(cos(ang), sin(ang)) * float(r.get("debrisSpeed", 6.0)),
				"life": 30.0, "c": DEBRIS, "size": rng.randi_range(1, 2)})
	# Falling leaves.
	for k: int in _rate("leaf", 1.0 / float(r.get("leafEveryS", 2.0)), dt):
		var i: int = _random_index("leaves", area)
		if i >= 0:
			var ld: PackedInt32Array = sources["leaves"]["data"]
			var fall: float = rng.randf_range(20.0, 40.0)
			spawn("leaf", Vector2(ld[i], ld[i + 1] + 1), {"v": Vector2(0, 12), "life": fall / 12.0,
				"c": LEAF_AUTUMN if ld[i + 2] == 1 else LEAF_GREEN, "zig": rng.randf() * TAU})
	# Fireflies at night, near water and forest edges.
	if night and count("firefly") < int(r.get("firefliesMax", 20)):
		for k: int in _rate("fly", float(r.get("fireflies", 3.0)), dt):
			var p: Variant = _random_point("flies", area)
			if p != null:
				spawn("firefly", p, {"life": rng.randf_range(8.0, 14.0), "c": FIREFLY, "on": 0.0,
					"off": rng.randf_range(1.0, 3.0), "v": Vector2(rng.randf_range(-2, 2), rng.randf_range(-1.5, 1.5))})
	# Moths circling warm lights in view, at most a few per light.
	for li: int in lights.size():
		var lp: Vector2 = lights[li]
		if not area.has_point(lp) or int(_moths.get(li, 0)) >= int(r.get("mothsPerLight", 3)):
			continue
		if _rate("moth%d" % li, 0.5, dt) > 0 and spawn("moth", lp, {"light": li, "c": MOTH, "life": rng.randf_range(6.0, 12.0),
				"rad": rng.randf_range(6.0, 10.0), "ang": rng.randf() * TAU, "w": rng.randf_range(2.0, 4.0) * (1 if rng.randf() < 0.5 else -1)}):
			_moths[li] = int(_moths.get(li, 0)) + 1


func _random_index(key: String, r: Rect2) -> int:
	var idx: PackedInt32Array = points_in(key, r)
	return -1 if idx.is_empty() else idx[rng.randi_range(0, idx.size() - 1)]


func _random_point(key: String, r: Rect2) -> Variant:
	var i: int = _random_index(key, r)
	if i < 0:
		return null
	var data: PackedInt32Array = sources[key]["data"]
	return Vector2(data[i], data[i + 1])


func _move(d: Dictionary, dt: float) -> void:
	match str(d["kind"]):
		"spray":
			d["v"] = Vector2(d["v"]) + Vector2(0, GRAVITY * dt)
			d["p"] = Vector2(d["p"]) + Vector2(d["v"]) * dt
		"leaf":
			var drift: float = (wind.dir.x * wind.strength * 8.0) if wind != null else 4.0
			d["p"] = Vector2(d["p"]) + Vector2(drift, float(Vector2(d["v"]).y)) * dt
		"moth":
			d["ang"] = float(d["ang"]) + float(d["w"]) * dt
		"debris":
			d["p"] = Vector2(d["p"]) + Vector2(d["v"]) * dt
			if fmod(float(d["age"]), 0.5) < dt:
				_follow_river(d)
		_:
			d["p"] = Vector2(d["p"]) + Vector2(d["v"]) * dt


## Debris takes the flow of the nearest river point and ends when it leaves the water.
func _follow_river(d: Dictionary) -> void:
	var p: Vector2 = d["p"]
	var idx: PackedInt32Array = points_in("river", Rect2(p - Vector2(6, 6), Vector2(12, 12)))
	if idx.is_empty():
		d["life"] = 0.0
		return
	var data: PackedInt32Array = sources["river"]["data"]
	var best: int = idx[0]
	for i: int in idx:
		if p.distance_squared_to(Vector2(data[i], data[i + 1])) < p.distance_squared_to(Vector2(data[best], data[best + 1])):
			best = i
	var ang: float = data[best + 2] / 255.0 * TAU
	d["v"] = Vector2(cos(ang), sin(ang)) * Vector2(d["v"]).length()


func _draw() -> void:
	for d: Dictionary in parts:
		var p: Vector2 = Vector2(d["p"]).round()
		var age: float = d["age"]
		var life: float = d["life"]
		var c: Color = d["c"]
		match str(d["kind"]):
			"mist":
				# Bayer-faded: fewer of its frames drawn as it rises.
				if Fx.bayer(int(p.x), int(p.y)) < 1.0 - age / life:
					draw_rect(Rect2(p, Vector2.ONE), SPRAY)
			"bubble", "ripple":
				var rad: int = 0 if age < life * 0.35 else (1 if age < life * 0.7 else 2)
				if d["kind"] == "ripple":
					rad = 1 + int(age / life * float(d.get("grow", 3)))
				_ring(p, rad, c)
			"firefly":
				var cyc: float = 0.3 + float(d["off"])
				if fmod(age, cyc) < 0.3:
					draw_rect(Rect2(p, Vector2.ONE), c)
			"moth":
				var a: float = d["ang"]
				var mp: Vector2 = (lights[int(d["light"])] + Vector2(cos(a), sin(a) * 0.5) * float(d["rad"])).round()
				draw_rect(Rect2(mp, Vector2.ONE), c)
			"leaf":
				var zig: float = 1.0 if fmod(age * 3.0 + float(d["zig"]), 2.0) < 1.0 else 0.0
				draw_rect(Rect2(p + Vector2(zig, 0), Vector2.ONE), c)
			"debris":
				draw_rect(Rect2(p, Vector2(int(d.get("size", 1)), 1)), c)
			"hand":
				# A pale 3-pixel hand: rises 2 px, holds, sinks.
				var k: float = age / life
				var lift: int = int(roundf(2.0 * sin(PI * k)))
				for o: Vector2i in [Vector2i(0, 0), Vector2i(0, -1), Vector2i(1, -2)]:
					if -o.y < lift + 1:
						draw_rect(Rect2(p + Vector2(o.x, o.y - lift + 1), Vector2.ONE), HAND)
			_:
				draw_rect(Rect2(p, Vector2.ONE), c)


## A whole-pixel ring (0 = one dot), dithered to half where it is wide.
func _ring(p: Vector2, rad: int, c: Color) -> void:
	if rad <= 0:
		draw_rect(Rect2(p, Vector2.ONE), c)
		return
	var pts: Dictionary = {}
	for i: int in 24:
		var a: float = TAU * i / 24.0
		pts[Vector2i(roundi(cos(a) * rad), roundi(sin(a) * rad * 0.5))] = true
	for o: Vector2i in pts:
		if Fx.bayer(int(p.x) + o.x, int(p.y) + o.y) < 0.5:
			draw_rect(Rect2(p + Vector2(o), Vector2.ONE), c)
