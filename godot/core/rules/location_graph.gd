class_name LocationGraph
extends RefCounted
## Morlaine House as a graph (data/manor.json): nodes, edges (two-way doors and paths) and
## links (stairs, secrets, side doors, a one-way drop, the road back to the world map).
## Pure logic: neighbours, shortest paths, lock state through LockRules, rest points.
##
## A connection is {to, kind, locked, via, label}: `via` is the link id ("" for edges);
## `to` may be "world:<node>" for the road out of the estate.
## Lock direction: a link with `lockedFrom: "a"` is locked only when going a → b (and "b"
## the other way); a `one-way` link exists only a → b and is never locked that way.

const WORLD_PREFIX := "world:"

static var _shared: LocationGraph = null

var nodes: Dictionary[String, Dictionary] = {}
var order: Array[String] = []
var conns: Dictionary[String, Array] = {}
var rest_points: Array[Dictionary] = []


## The graph of Data.manor(), built once.
static func shared() -> LocationGraph:
	if _shared == null:
		_shared = from_dict(Data.manor())
	return _shared


static func from_dict(d: Dictionary) -> LocationGraph:
	var g := LocationGraph.new()
	for n: Dictionary in d.get("nodes", []):
		var id: String = str(n["id"])
		g.nodes[id] = n
		g.order.append(id)
		g.conns[id] = []
	for e: Dictionary in d.get("edges", []):
		var lock: Variant = e.get("locked")
		g._add(str(e["a"]), {"to": str(e["b"]), "kind": str(e.get("kind", "door")), "locked": lock, "via": "", "label": ""})
		g._add(str(e["b"]), {"to": str(e["a"]), "kind": str(e.get("kind", "door")), "locked": lock, "via": "", "label": ""})
	for l: Dictionary in d.get("links", []):
		var a: String = str(l["a"])
		var b: String = str(l["b"])
		var kind: String = str(l.get("kind", "door"))
		var lock: Variant = l.get("locked")
		var side: String = str(l.get("lockedFrom", "both"))
		var label: String = str(l.get("label", ""))
		if kind == "one-way":
			g._add(a, {"to": b, "kind": kind, "locked": null, "via": str(l["id"]), "label": label})
			continue
		g._add(a, {"to": b, "kind": kind, "locked": lock if side != "b" else null, "via": str(l["id"]), "label": label})
		g._add(b, {"to": a, "kind": kind, "locked": lock if side != "a" else null, "via": str(l["id"]), "label": label})
	for r: Dictionary in d.get("restPoints", []):
		g.rest_points.append(r)
	return g


func _add(from: String, c: Dictionary) -> void:
	if not conns.has(from):
		conns[from] = []
	conns[from].append(c)


func has_node(id: String) -> bool:
	return nodes.has(id)


func node(id: String) -> Dictionary:
	return nodes.get(id, {})


## A node's display name; "world:<id>" names the world map node.
func name_of(id: String) -> String:
	if id.begins_with(WORLD_PREFIX):
		var wid: String = id.substr(WORLD_PREFIX.length())
		for n: Dictionary in Data.world().get("nodes", []):
			if str(n.get("id", "")) == wid:
				return str(n.get("name", wid))
		return wid
	return str(node(id).get("name", id))


func connections(id: String) -> Array:
	return conns.get(id, [])


func neighbours(id: String) -> Array[String]:
	var out: Array[String] = []
	for c: Dictionary in connections(id):
		if not out.has(c["to"]):
			out.append(str(c["to"]))
	return out


## The connection from `a` to `b` (the first, if several), or {}.
func connection(a: String, b: String) -> Dictionary:
	for c: Dictionary in connections(a):
		if c["to"] == b:
			return c
	return {}


func is_open(c: Dictionary, gs: Node) -> bool:
	return LockRules.is_open(gs, c.get("locked"))


## Shortest path by number of steps (BFS), start and goal included; [] when unreachable.
## With `gs`, locked connections are not used.
func path(from: String, to: String, gs: Node = null) -> Array[String]:
	if from == to:
		return [from]
	var prev: Dictionary[String, String] = {from: ""}
	var queue: Array[String] = [from]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for c: Dictionary in connections(cur):
			var nxt: String = str(c["to"])
			if prev.has(nxt) or (gs != null and not is_open(c, gs)):
				continue
			prev[nxt] = cur
			if nxt == to:
				var out: Array[String] = [to]
				var p: String = cur
				while not p.is_empty():
					out.push_front(p)
					p = prev[p]
				return out
			queue.append(nxt)
	return []


## Every node reachable from `start` (house nodes only), ignoring locks unless `gs` is given.
func reachable(start: String, gs: Node = null) -> Array[String]:
	var seen: Dictionary[String, bool] = {start: true}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for c: Dictionary in connections(cur):
			var nxt: String = str(c["to"])
			if seen.has(nxt) or nxt.begins_with(WORLD_PREFIX) or (gs != null and not is_open(c, gs)):
				continue
			seen[nxt] = true
			queue.append(nxt)
	var out: Array[String] = []
	out.assign(seen.keys())
	return out


## The finished flat scene for a node (scenes.json manorNode), or "" for a placeholder.
static func scene_for(node_id: String) -> String:
	for id: String in Data.scene_ids("flat"):
		if str(Data.scene_entry(id).get("manorNode", "")) == node_id:
			return id
	return ""


## manor.json restPoints: [{node, when?}] where `when` is a LockRules condition.
## TODO(design): the Rest action itself arrives with the pause menu (M8). The hedge maze's
## midnight shift (rules[1]) has no behaviour until E6 gets a scene.
func is_rest_point(id: String, gs: Node) -> bool:
	for r: Dictionary in rest_points:
		if str(r.get("node", "")) == id:
			return not r.has("when") or LockRules.evaluate(gs, str(r["when"]))
	return false


## TODO(design): key items open nothing yet (manor.json edges carry no item locks); they are
## only picked up. Key items lying in a node: [{item (display name), id (inventory id)}]; "E8, U4, B9"
## style lists give one of the item in each room.
func key_items_in(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Dictionary = Data.locks().get("keyItems", {})
	for k: Dictionary in Data.manor().get("keyItems", []):
		var rooms: PackedStringArray = str(k.get("foundIn", "")).replace(" ", "").split(",", false)
		if rooms.has(id):
			out.append({"item": str(k["item"]).replace(" ×3", ""), "id": str(ids.get(str(k["item"]), ""))})
	return out
