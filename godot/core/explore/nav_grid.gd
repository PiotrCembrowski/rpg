class_name NavGrid
extends RefCounted
## Navigation over a walk mask: 4 px cells (a cell is solid unless all its pixels are white),
## AStarGrid2D with diagonals only past no obstacles, line-of-sight smoothing,
## and a nearest-walkable fallback searched outward from the target.

const CELL: int = 4

var mask: WalkMask
var cell: int = CELL
var cols: int
var rows: int
var walkable: PackedByteArray
var astar := AStarGrid2D.new()


static func from_mask(m: WalkMask, cell_size: int = CELL) -> NavGrid:
	var g := NavGrid.new()
	g.mask = m
	g.cell = cell_size
	g.cols = int(ceil(float(m.width) / cell_size))
	g.rows = int(ceil(float(m.height) / cell_size))
	g.walkable.resize(g.cols * g.rows)
	g.astar.region = Rect2i(0, 0, g.cols, g.rows)
	g.astar.cell_size = Vector2(cell_size, cell_size)
	g.astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.astar.update()
	for cy: int in g.rows:
		for cx: int in g.cols:
			var ok: bool = true
			for y: int in range(cy * cell_size, (cy + 1) * cell_size):
				for x: int in range(cx * cell_size, (cx + 1) * cell_size):
					if not m.is_walkable(x, y):
						ok = false
						break
				if not ok:
					break
			g.walkable[cy * g.cols + cx] = 1 if ok else 0
			g.astar.set_point_solid(Vector2i(cx, cy), not ok)
	return g


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows


func is_walkable_cell(c: Vector2i) -> bool:
	return in_bounds(c) and walkable[c.y * cols + c.x] == 1


func cell_at(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / cell)), int(floor(p.y / cell)))


func cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * cell


func is_walkable_point(p: Vector2) -> bool:
	return is_walkable_cell(cell_at(p))


func can_step(c: Vector2i, d: Vector2i) -> bool:
	if not is_walkable_cell(c + d):
		return false
	if d.x != 0 and d.y != 0:
		return is_walkable_cell(c + Vector2i(d.x, 0)) and is_walkable_cell(c + Vector2i(0, d.y))
	return true


## Cells reachable from `start` (8-way, no corner cutting).
func reachable_from(start: Vector2i) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(cols * rows)
	if not is_walkable_cell(start):
		return seen
	var stack: Array[Vector2i] = [start]
	seen[start.y * cols + start.x] = 1
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d: Vector2i in dirs:
			if not can_step(c, d):
				continue
			var n: Vector2i = c + d
			var i: int = n.y * cols + n.x
			if seen[i] == 0:
				seen[i] = 1
				stack.append(n)
	return seen


## The walkable (and, if given, allowed) cell nearest to p, searched outward ring by ring.
func nearest_walkable_cell(p: Vector2, allowed: PackedByteArray = PackedByteArray()) -> Vector2i:
	var origin: Vector2i = cell_at(p)
	var best := Vector2i(-1, -1)
	var best_d: float = INF
	var max_r: int = maxi(cols, rows) + maxi(absi(origin.x), absi(origin.y))
	for r: int in range(0, max_r + 1):
		# a cell in ring r is at least (r - 1) cells away
		if best.x >= 0 and float(maxi(r - 1, 0) * cell) > sqrt(best_d):
			break
		for cy: int in range(origin.y - r, origin.y + r + 1):
			for cx: int in range(origin.x - r, origin.x + r + 1):
				if maxi(absi(cx - origin.x), absi(cy - origin.y)) != r:
					continue
				var c := Vector2i(cx, cy)
				if not is_walkable_cell(c):
					continue
				if not allowed.is_empty() and allowed[cy * cols + cx] == 0:
					continue
				var nx: float = clampf(p.x, cx * cell, (cx + 1) * cell)
				var ny: float = clampf(p.y, cy * cell, (cy + 1) * cell)
				var d: float = (nx - p.x) * (nx - p.x) + (ny - p.y) * (ny - p.y)
				if d < best_d:
					best_d = d
					best = c
	return best


func clamp_to_cell(p: Vector2, c: Vector2i) -> Vector2:
	return Vector2(clampf(p.x, c.x * cell + 0.5, (c.x + 1) * cell - 0.5),
		clampf(p.y, c.y * cell + 0.5, (c.y + 1) * cell - 0.5))


## True when the straight segment a→b crosses only walkable cells (grid DDA).
func segment_clear(a: Vector2, b: Vector2) -> bool:
	var s: float = cell
	var cx: int = int(floor(a.x / s))
	var cy: int = int(floor(a.y / s))
	var ex: int = int(floor(b.x / s))
	var ey: int = int(floor(b.y / s))
	if not is_walkable_cell(Vector2i(cx, cy)):
		return false
	var dx: float = b.x - a.x
	var dy: float = b.y - a.y
	var step_x: int = int(signf(dx))
	var step_y: int = int(signf(dy))
	var t_dx: float = s / absf(dx) if step_x != 0 else INF
	var t_dy: float = s / absf(dy) if step_y != 0 else INF
	var t_mx: float = INF
	if step_x > 0:
		t_mx = ((cx + 1) * s - a.x) / dx
	elif step_x < 0:
		t_mx = (cx * s - a.x) / dx
	var t_my: float = INF
	if step_y > 0:
		t_my = ((cy + 1) * s - a.y) / dy
	elif step_y < 0:
		t_my = (cy * s - a.y) / dy
	var guard: int = cols + rows + 4
	while (cx != ex or cy != ey) and guard > 0:
		guard -= 1
		if absf(t_mx - t_my) < 1e-9:
			if t_mx > 1.0:
				break
			if not is_walkable_cell(Vector2i(cx + step_x, cy)) or not is_walkable_cell(Vector2i(cx, cy + step_y)):
				return false
			cx += step_x
			cy += step_y
			t_mx += t_dx
			t_my += t_dy
		elif t_mx < t_my:
			if t_mx > 1.0:
				break
			cx += step_x
			t_mx += t_dx
		else:
			if t_my > 1.0:
				break
			cy += step_y
			t_my += t_dy
		if not is_walkable_cell(Vector2i(cx, cy)):
			return false
	return true


## String-pulling: keep only the points needed for clear straight segments.
func smooth(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() <= 2:
		return points
	var out := PackedVector2Array([points[0]])
	var anchor: int = 0
	while anchor < points.size() - 1:
		var nxt: int = anchor + 1
		for j: int in range(points.size() - 1, anchor + 1, -1):
			if segment_clear(points[anchor], points[j]):
				nxt = j
				break
		out.append(points[nxt])
		anchor = nxt
	return out


func start_cell_for(p: Vector2) -> Vector2i:
	var c: Vector2i = cell_at(p)
	return c if is_walkable_cell(c) else nearest_walkable_cell(p)


## Where a click at `target` really sends the player: the point itself when reachable,
## else the nearest reachable walkable point. Vector2.INF when nothing is reachable.
func resolve_destination(from: Vector2, target: Vector2) -> Vector2:
	var sc: Vector2i = start_cell_for(from)
	if sc.x < 0:
		return Vector2.INF
	var reach: PackedByteArray = reachable_from(sc)
	var tc: Vector2i = cell_at(target)
	if in_bounds(tc) and reach[tc.y * cols + tc.x] == 1:
		return target
	var c: Vector2i = nearest_walkable_cell(target, reach)
	return Vector2.INF if c.x < 0 else clamp_to_cell(target, c)


## A smoothed path from `from` to `to` (excluding `from` when it is on the grid).
## Empty when there is none.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var sc: Vector2i = start_cell_for(from)
	var gc: Vector2i = cell_at(to)
	if sc.x < 0 or not is_walkable_cell(gc):
		return PackedVector2Array()
	var cells: Array[Vector2i] = astar.get_id_path(sc, gc)
	if cells.is_empty():
		return PackedVector2Array()
	var on_grid: bool = is_walkable_point(from)
	var pts := PackedVector2Array([from if on_grid else cell_center(sc)])
	for i: int in range(1, cells.size() - 1):
		pts.append(cell_center(cells[i]))
	pts.append(to)
	var s: PackedVector2Array = smooth(pts)
	if on_grid:
		s.remove_at(0)
	return s
