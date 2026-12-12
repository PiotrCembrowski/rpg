class_name BakedRules
extends RefCounted
## Pure rules of baked scenes (section 10, tools/preview_baked_scene.py): projection, the
## walk grid and circle collision, input → world directions, sprite placement, the depth
## test and the light tint.

const BODY_RADIUS: float = 6.0
const WALK_SPEED: float = 48.0
const RUN_FACTOR: float = 1.8
const TALK_RANGE: float = 28.0
const DEPTH_TOLERANCE: float = 2.0
const LIGHT_SAMPLE_HEIGHT: float = 40.0
const TINT_MIN: float = 0.25
const TINT_MAX: float = 1.35
const FLICKER: float = 0.04
const CAMERA_LERP: float = 0.15
const Z_EASE_S: float = 0.08


## World → background pixel: sx = x − y + ox, sy = (x + y) / 2 − z + oy.
static func project(proj: Dictionary, p: Vector3) -> Vector2:
	return Vector2(p.x - p.y + float(proj["ox"]), (p.x + p.y) / 2.0 - p.z + float(proj["oy"]))


## Background pixel → world point on the plane at height z.
static func unproject(proj: Dictionary, s: Vector2, z: float) -> Vector3:
	var a: float = s.x - float(proj["ox"])
	var b: float = 2.0 * (s.y - float(proj["oy"]) + z)
	return Vector3((a + b) / 2.0, (b - a) / 2.0, z)


## Held input (screen directions, y down) → world direction of length ≤ 1.
## up = (−1,−1)/√2, right = (+1,−1)/√2, down = (+1,+1)/√2, left = (−1,+1)/√2.
static func screen_to_world_dir(v: Vector2) -> Vector2:
	var w := Vector2((v.x + v.y) / sqrt(2.0), (v.y - v.x) / sqrt(2.0))
	if w.length() < 1e-6:
		return Vector2.ZERO
	return w.normalized() if w.length() > 1.0 else w


## Python's round(): halves go to the even neighbour (matches the reference renders).
static func round_half_even(v: float) -> int:
	var f: float = floorf(v)
	var d: float = v - f
	if d < 0.5:
		return int(f)
	if d > 0.5:
		return int(f) + 1
	return int(f) if int(f) % 2 == 0 else int(f) + 1


## Where a w×h sprite is drawn for feet at screen (fsx, fsy): centred, feet 4 px above its bottom.
static func sprite_top_left(feet: Vector2, size: Vector2i) -> Vector2i:
	return Vector2i(round_half_even(feet.x - size.x / 2.0), round_half_even(feet.y - (size.y - 4)))


## A sprite pixel on screen row `row` (inside the sprite) is visible when the scene is not in front.
static func pixel_visible(scene_depth: float, feet_depth: float, feet_row: float, row: float) -> bool:
	return scene_depth <= feet_depth + (feet_row - row) + DEPTH_TOLERANCE


## RGB light on a character with feet at p: ambient·1.2 + Σ colour·f·√f/(1+q²)·0.9, ×1.8, clamped.
## `lights` are scene.json lights; `near` limits which are visited; `gain` scales one (flicker).
static func tint(ambient: Array, lights: Array, p: Vector3, near: PackedInt32Array = PackedInt32Array(),
		gain: Callable = Callable()) -> Color:
	var c := Vector3(float(ambient[0]), float(ambient[1]), float(ambient[2])) * 1.2
	var s := Vector3(p.x, p.y, p.z + LIGHT_SAMPLE_HEIGHT)
	var ids: PackedInt32Array = near
	if ids.is_empty() and not lights.is_empty():
		ids = PackedInt32Array(range(lights.size()))
	for i: int in ids:
		var l: Dictionary = lights[i]
		var d: float = s.distance_to(Vector3(float(l["x"]), float(l["y"]), float(l["z"])))
		var r: float = float(l["radius"])
		if d >= r:
			continue
		var f: float = 1.0 - d / r
		var q: float = d / (0.5 * r)
		var k: float = f * sqrt(f) / (1.0 + q * q) * 0.9
		if gain.is_valid():
			k *= float(gain.call(i))
		c += Vector3(float(l["color"][0]), float(l["color"][1]), float(l["color"][2])) * k
	return Color(clampf(c.x * 1.8, TINT_MIN, TINT_MAX), clampf(c.y * 1.8, TINT_MIN, TINT_MAX), clampf(c.z * 1.8, TINT_MIN, TINT_MAX))


## A warm light (r > g > b) flickers; cold moonlight and blue lamps do not.
static func is_warm(l: Dictionary) -> bool:
	var c: Array = l["color"]
	return float(c[0]) > float(c[1]) and float(c[1]) > float(c[2])


## Slow noise in −1..1 for light i at time t (two detuned sines).
static func flicker_noise(i: int, t: float) -> float:
	var a: float = i * 2.399963
	return 0.6 * sin(t * 1.9 + a) + 0.4 * sin(t * 3.17 + a * 1.7)


## Is a world point inside an exit rect [x0, y0, x1, y1] (inclusive)?
static func in_rect(rect: Array, p: Vector3) -> bool:
	return p.x >= float(rect[0]) and p.x <= float(rect[2]) and p.y >= float(rect[1]) and p.y <= float(rect[3])


## Lights bucketed by coarse ground cell, so a lookup visits only lights that can reach.
class LightIndex:
	var bucket: float = 256.0
	var buckets: Dictionary[Vector2i, PackedInt32Array] = {}

	func _init(lights: Array, size: float = 256.0) -> void:
		bucket = size
		for i: int in lights.size():
			var l: Dictionary = lights[i]
			var r: float = float(l["radius"])
			for by: int in range(floori((float(l["y"]) - r) / bucket), floori((float(l["y"]) + r) / bucket) + 1):
				for bx: int in range(floori((float(l["x"]) - r) / bucket), floori((float(l["x"]) + r) / bucket) + 1):
					var k := Vector2i(bx, by)
					if not buckets.has(k):
						buckets[k] = PackedInt32Array()
					buckets[k].append(i)

	func near(x: float, y: float) -> PackedInt32Array:
		return buckets.get(Vector2i(floori(x / bucket), floori(y / bucket)), PackedInt32Array())


## The top-down walk grid: cell (col, row) covers x ∈ [col·cell, …), y ∈ [row·cell, …).
## Outside the grid is blocked. floor holds the floor height per cell.
class WalkGrid:
	var cols: int
	var rows: int
	var cell: float
	var walk: PackedByteArray  # 1 = walkable
	var floor_z: PackedByteArray

	static func from_images(walk_img: Image, floor_img: Image, cell_size: float) -> WalkGrid:
		var g := WalkGrid.new()
		g.cols = walk_img.get_width()
		g.rows = walk_img.get_height()
		g.cell = cell_size
		var w: Image = walk_img.duplicate()
		if w.is_compressed():
			w.decompress()
		w.convert(Image.FORMAT_L8)
		var f: Image = floor_img.duplicate()
		if f.is_compressed():
			f.decompress()
		f.convert(Image.FORMAT_L8)
		var raw: PackedByteArray = w.get_data()
		g.walk.resize(raw.size())
		for i: int in raw.size():
			g.walk[i] = 1 if raw[i] >= 128 else 0
		g.floor_z = f.get_data()
		return g

	static func from_rows(lines: Array[String], cell_size: float) -> WalkGrid:
		var g := WalkGrid.new()
		g.rows = lines.size()
		g.cols = lines[0].length()
		g.cell = cell_size
		g.walk.resize(g.cols * g.rows)
		g.floor_z.resize(g.cols * g.rows)
		for r: int in g.rows:
			for c: int in g.cols:
				g.walk[r * g.cols + c] = 1 if lines[r][c] == "." else 0
		return g

	func walkable_cell(col: int, row: int) -> bool:
		return col >= 0 and row >= 0 and col < cols and row < rows and walk[row * cols + col] == 1

	func walkable_at(x: float, y: float) -> bool:
		return walkable_cell(floori(x / cell), floori(y / cell))

	func floor_at(x: float, y: float) -> float:
		var col: int = clampi(floori(x / cell), 0, cols - 1)
		var row: int = clampi(floori(y / cell), 0, rows - 1)
		return float(floor_z[row * cols + col])

	## No blocked cell reaches inside the circle (touching is allowed).
	func circle_free(x: float, y: float, r: float) -> bool:
		for row: int in range(floori((y - r) / cell), floori((y + r) / cell) + 1):
			for col: int in range(floori((x - r) / cell), floori((x + r) / cell) + 1):
				if walkable_cell(col, row):
					continue
				var dx: float = maxf(maxf(col * cell - x, 0.0), x - (col + 1) * cell)
				var dy: float = maxf(maxf(row * cell - y, 0.0), y - (row + 1) * cell)
				if dx * dx + dy * dy < r * r:
					return false
		return true

	## Moves a circle by d, x then y separately (each the longest of 1, ½, ¼ that fits), so it
	## slides along walls. Blockers (NPCs, same radius) only stop moves that get closer.
	func move_circle(p: Vector2, d: Vector2, r: float, blockers: Array[Vector2] = []) -> Vector2:
		var out: Vector2 = p
		for f: float in [1.0, 0.5, 0.25]:
			if d.x != 0.0 and _free(out, Vector2(out.x + d.x * f, out.y), r, blockers):
				out.x += d.x * f
				break
		for f: float in [1.0, 0.5, 0.25]:
			if d.y != 0.0 and _free(out, Vector2(out.x, out.y + d.y * f), r, blockers):
				out.y += d.y * f
				break
		return out

	func _free(from: Vector2, to: Vector2, r: float, blockers: Array[Vector2]) -> bool:
		if not circle_free(to.x, to.y, r):
			return false
		for b: Vector2 in blockers:
			var dist: float = to.distance_to(b)
			if dist < 2.0 * r and dist < from.distance_to(b):
				return false
		return true

	## The nearest free spot to p (ring by ring, half-cell steps); p itself when free.
	func nearest_free(p: Vector2, r: float) -> Vector2:
		if circle_free(p.x, p.y, r):
			return p
		var step: float = cell / 2.0
		for ring: int in range(1, 64):
			for i: int in range(-ring, ring + 1):
				for o: Vector2i in [Vector2i(i, -ring), Vector2i(i, ring), Vector2i(-ring, i), Vector2i(ring, i)]:
					var q := Vector2(p.x + o.x * step, p.y + o.y * step)
					if circle_free(q.x, q.y, r):
						return q
		return p

	var _astar: AStarGrid2D = null
	var _astar_r: float = -1.0

	## The A* grid for a body of radius r, built once: a cell is open when the body fits
	## at its centre.
	func nav_grid(r: float) -> AStarGrid2D:
		if _astar != null and _astar_r == r:
			return _astar
		_astar_r = r
		_astar = AStarGrid2D.new()
		_astar.region = Rect2i(0, 0, cols, rows)
		_astar.cell_size = Vector2(cell, cell)
		_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		_astar.update()
		var reach: int = ceili(r / cell)
		for row: int in rows:
			for col: int in cols:
				if walk[row * cols + col] == 0:
					_astar.set_point_solid(Vector2i(col, row))
					continue
				var cx: float = (col + 0.5) * cell
				var cy: float = (row + 0.5) * cell
				var fits: bool = true
				for rr: int in range(row - reach, row + reach + 1):
					for cc: int in range(col - reach, col + reach + 1):
						if walkable_cell(cc, rr):
							continue
						var dx: float = maxf(maxf(cc * cell - cx, 0.0), cx - (cc + 1) * cell)
						var dy: float = maxf(maxf(rr * cell - cy, 0.0), cy - (rr + 1) * cell)
						if dx * dx + dy * dy < r * r:
							fits = false
							break
					if not fits:
						break
				if not fits:
					_astar.set_point_solid(Vector2i(col, row))
		return _astar

	## The open cell nearest to p that a straight, free line from p reaches (p's own when open).
	func _open_cell_near(astar: AStarGrid2D, p: Vector2, r: float) -> Vector2i:
		var c := Vector2i(clampi(floori(p.x / cell), 0, cols - 1), clampi(floori(p.y / cell), 0, rows - 1))
		if not astar.is_point_solid(c):
			return c
		for ring: int in range(1, 6):
			var best := Vector2i(-1, -1)
			var best_d: float = INF
			for dy: int in range(-ring, ring + 1):
				for dx: int in range(-ring, ring + 1):
					if maxi(absi(dx), absi(dy)) != ring:
						continue
					var q := Vector2i(c.x + dx, c.y + dy)
					if not astar.is_in_boundsv(q) or astar.is_point_solid(q):
						continue
					var centre: Vector2 = (Vector2(q) + Vector2(0.5, 0.5)) * cell
					var d: float = centre.distance_to(p)
					if d < best_d and segment_free(p, centre, r):
						best_d = d
						best = q
			if best.x >= 0:
				return best
		return Vector2i(-1, -1)

	## A* over cells the body fits in, smoothed by line-of-sight; world points ending at the goal
	## (or the nearest free spot to it). Empty when there is no way.
	func find_path(from: Vector2, to: Vector2, r: float) -> PackedVector2Array:
		var goal: Vector2 = nearest_free(to, r)
		if segment_free(from, goal, r):
			return PackedVector2Array([goal])
		var astar: AStarGrid2D = nav_grid(r)
		var a: Vector2i = _open_cell_near(astar, from, r)
		var b: Vector2i = _open_cell_near(astar, goal, r)
		if a.x < 0 or b.x < 0:
			return PackedVector2Array()
		var cells: Array[Vector2i] = astar.get_id_path(a, b)
		if cells.is_empty():
			return PackedVector2Array()
		var pts := PackedVector2Array()
		for c: Vector2i in cells:
			pts.append((Vector2(c) + Vector2(0.5, 0.5)) * cell)
		pts.append(goal)
		return smooth(from, pts, r)

	## Drops waypoints that can be reached in a straight line with the body free all the way.
	func smooth(from: Vector2, pts: PackedVector2Array, r: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		var cur: Vector2 = from
		var i: int = 0
		while i < pts.size():
			var j: int = pts.size() - 1
			while j > i and not segment_free(cur, pts[j], r):
				j -= 1
			out.append(pts[j])
			cur = pts[j]
			i = j + 1
		return out

	func segment_free(a: Vector2, b: Vector2, r: float) -> bool:
		var n: int = maxi(1, ceili(a.distance_to(b) / (cell / 2.0)))
		for k: int in n + 1:
			var p: Vector2 = a.lerp(b, float(k) / n)
			if not circle_free(p.x, p.y, r):
				return false
		return true
