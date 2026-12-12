class_name WorldGraph
extends RefCounted
## The world map's travel graph (section 11.2): nodes at screen points, edges with a
## polyline, hours, danger and length. Shortest paths by length (Dijkstra), the polyline
## of a route, travel time, selection by direction, encounter rolls and road starts.

var nodes: Dictionary[String, Dictionary] = {}
var order: Array[String] = []
var edges: Array[Dictionary] = []
## node id -> indices into edges
var adj: Dictionary[String, Array] = {}

static var _shared: WorldGraph = null


static func shared() -> WorldGraph:
	if _shared == null:
		_shared = from_dict(Data.world())
	return _shared


static func from_dict(d: Dictionary) -> WorldGraph:
	var g := WorldGraph.new()
	for n: Dictionary in d.get("nodes", []):
		g.nodes[str(n["id"])] = n
		g.order.append(str(n["id"]))
		g.adj[str(n["id"])] = []
	for e: Dictionary in d.get("edges", []):
		var i: int = g.edges.size()
		g.edges.append(e)
		g.adj[str(e["a"])].append(i)
		g.adj[str(e["b"])].append(i)
	return g


func node(id: String) -> Dictionary:
	return nodes.get(id, {})


func at(id: String) -> Vector2:
	var a: Variant = node(id).get("at")
	return Vector2(float(a[0]), float(a[1])) if a is Array else Vector2.INF


## Junctions and label-only nodes (no `at`) can't be selected or travelled to.
func selectable(id: String) -> bool:
	var n: Dictionary = node(id)
	return not n.is_empty() and n.get("kind", "") != "junction" and n.get("at") is Array


func selectable_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in order:
		if selectable(id):
			out.append(id)
	return out


func other_end(e: Dictionary, id: String) -> String:
	return str(e["b"]) if str(e["a"]) == id else str(e["a"])


## The edge's polyline oriented to start at `from`.
func edge_points(e: Dictionary, from: String) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p: Array in e["points"]:
		pts.append(Vector2(float(p[0]), float(p[1])))
	var a: Vector2 = at(str(e["a"]))
	var b: Vector2 = at(str(e["b"]))
	if a != Vector2.INF and pts[0].distance_to(a) > 0.5:
		pts.insert(0, a)  # the road leaves a little way from the node's point
	if b != Vector2.INF and pts[pts.size() - 1].distance_to(b) > 0.5:
		pts.append(b)
	if str(e["a"]) != from:
		pts.reverse()
	return pts


## Dijkstra by length from `from`: {dist: {id: float}, prev: {id: edge index}}.
func dijkstra(from: String) -> Dictionary:
	var dist: Dictionary[String, float] = {from: 0.0}
	var prev: Dictionary[String, int] = {}
	var done: Dictionary[String, bool] = {}
	while true:
		var best: String = ""
		var best_d: float = INF
		for id: String in dist:
			if not done.has(id) and dist[id] < best_d:
				best_d = dist[id]
				best = id
		if best.is_empty():
			break
		done[best] = true
		for i: int in adj.get(best, []):
			var e: Dictionary = edges[i]
			var o: String = other_end(e, best)
			var nd: float = best_d + float(e["length"])
			if nd < dist.get(o, INF):
				dist[o] = nd
				prev[o] = i
	return {"dist": dist, "prev": prev}


## The edges of the shortest route: [{edge, from, to}], empty when unreachable or the same.
func route(from: String, to: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if from == to:
		return out
	var r: Dictionary = dijkstra(from)
	if not r["dist"].has(to):
		return out
	var cur: String = to
	while cur != from:
		var e: Dictionary = edges[r["prev"][cur]]
		var o: String = other_end(e, cur)
		out.push_front({"edge": e, "from": o, "to": cur})
		cur = o
	return out


func route_length(from: String, to: String) -> float:
	var r: Dictionary = dijkstra(from)
	return float(r["dist"].get(to, INF))


func route_hours(from: String, to: String) -> float:
	var h: float = 0.0
	for leg: Dictionary in route(from, to):
		h += float(leg["edge"]["hours"])
	return h


## The whole route as one polyline (screen points), duplicates at the joins dropped.
func route_points(from: String, to: String) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for leg: Dictionary in route(from, to):
		var p: PackedVector2Array = edge_points(leg["edge"], leg["from"])
		for i: int in p.size():
			if pts.is_empty() or pts[pts.size() - 1].distance_to(p[i]) > 0.01:
				pts.append(p[i])
	return pts


## "2 h 15 min", "45 min", "1 h".
static func hours_text(h: float) -> String:
	var mins: int = roundi(h * 60.0)
	var hh: int = mins / 60
	var mm: int = mins % 60
	if hh == 0:
		return "%d min" % mm
	if mm == 0:
		return "%d h" % hh
	return "%d h %d min" % [hh, mm]


func reachable(from: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in dijkstra(from)["dist"]:
		out.append(id)
	return out


## The selectable nodes one step away, looking through junctions.
func neighbours(id: String) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary[String, bool] = {id: true}
	var queue: Array[String] = [id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for i: int in adj.get(cur, []):
			var o: String = other_end(edges[i], cur)
			if seen.has(o):
				continue
			seen[o] = true
			if selectable(o):
				out.append(o)
			elif node(o).get("kind", "") == "junction":
				queue.append(o)
	return out


## The neighbour whose direction best matches `dir` (screen space), or "" if none lies
## within 90°.
func neighbour_toward(id: String, dir: Vector2) -> String:
	var best: String = ""
	var best_c: float = 0.0
	if dir.length() < 1e-6:
		return best
	for o: String in neighbours(id):
		var d: Vector2 = at(o) - at(id)
		if d.length() < 1e-6:
			continue
		var c: float = d.normalized().dot(dir.normalized())
		if c > best_c:
			best_c = c
			best = o
	return best


## The danger roll when passing an edge's middle: 0.08 × danger (encounters.json).
static func encounter_chance(danger: int, per_danger: float) -> float:
	return clampf(per_danger * danger, 0.0, 1.0)


static func roll_encounter(danger: int, per_danger: float, rng: RandomNumberGenerator) -> bool:
	return danger > 0 and rng.randf() < encounter_chance(danger, per_danger)


## The encounters available at a danger: the pools of every level up to it.
static func encounter_pool(enc: Dictionary, danger: int) -> Array[String]:
	var out: Array[String] = []
	for lvl: int in range(1, danger + 1):
		for id: Variant in enc.get("pools", {}).get(str(lvl), []):
			out.append(str(id))
	return out


## The edge leaving `id` by the road `road` (exit data's `road`), or {}.
func road_edge(id: String, road: String) -> Dictionary:
	for i: int in adj.get(id, []):
		if str(edges[i].get("road", "")) == road:
			return edges[i]
	return {}


## Where the token sits after leaving a scene by a road: the end of that road's first
## segment, so the player sees which way they came out. Else the node itself.
func arrival_point(id: String, road: String) -> Vector2:
	var e: Dictionary = road_edge(id, road)
	if e.is_empty():
		return at(id)
	var p: PackedVector2Array = edge_points(e, id)
	return p[1] if p.size() > 1 else at(id)


## The point at distance s along a polyline, and the index of its segment.
static func point_along(pts: PackedVector2Array, s: float) -> Vector2:
	var left: float = s
	for i: int in range(1, pts.size()):
		var l: float = pts[i - 1].distance_to(pts[i])
		if left <= l:
			return pts[i - 1].lerp(pts[i], left / l if l > 0.0 else 0.0)
		left -= l
	return pts[pts.size() - 1] if not pts.is_empty() else Vector2.ZERO


static func polyline_length(pts: PackedVector2Array) -> float:
	var l: float = 0.0
	for i: int in range(1, pts.size()):
		l += pts[i - 1].distance_to(pts[i])
	return l
