class_name ManorData
extends RefCounted
## Validates data/manor.json: node ids, floors and kinds, map rectangles, edges and links
## between known nodes, lock texts known to locks.json, scene paths, rest points.

const FLOORS: Array[String] = ["estate", "ground", "upper", "basement"]
const KINDS: Array[String] = ["room", "corridor", "outdoor"]


static func validate_doc(data: Node) -> PackedStringArray:
	return validate(data.doc("manor"), data.path_of("manor"), data.doc("locks").get("locks", {}))


static func validate(d: Dictionary, path: String, locks: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	var ids: Dictionary[String, bool] = {}
	var list: Array = c.arr(d.get("nodes"), "nodes")
	for i: int in list.size():
		var f: String = "nodes[%d]" % i
		var n: Dictionary = c.dict(list[i], f)
		var id: String = c.str_of(n, "id", f)
		if ids.has(id):
			c.fail(f + ".id", "duplicate id '%s'" % id)
		ids[id] = true
		c.str_of(n, "name", f)
		if not FLOORS.has(str(n.get("floor", ""))):
			c.fail(f + ".floor", "must be one of %s" % ", ".join(FLOORS))
		var kind: String = str(n.get("kind", ""))
		if not KINDS.has(kind):
			c.fail(f + ".kind", "must be one of %s" % ", ".join(KINDS))
		if kind != "corridor":
			c.str_of(n, "description", f)
			c.vec(n.get("mapRect"), 4, f + ".mapRect")
			c.vec(n.get("mapCenter"), 2, f + ".mapCenter")
		if n.has("scene"):
			c.res_file(str(n["scene"]), f + ".scene")
	var edges: Array = c.arr(d.get("edges"), "edges")
	for i: int in edges.size():
		_connection(c, c.dict(edges[i], "edges[%d]" % i), "edges[%d]" % i, ids, locks)
	var links: Array = c.arr(d.get("links"), "links")
	for i: int in links.size():
		var f: String = "links[%d]" % i
		var l: Dictionary = c.dict(links[i], f)
		c.str_of(l, "id", f)
		_connection(c, l, f, ids, locks)
		if l.has("lockedFrom") and not ["a", "b", "both"].has(str(l["lockedFrom"])):
			c.fail(f + ".lockedFrom", "must be a, b or both")
	for i: int in d.get("restPoints", []).size():
		var r: Dictionary = c.dict(d["restPoints"][i], "restPoints[%d]" % i)
		if not ids.has(str(r.get("node", ""))):
			c.fail("restPoints[%d].node" % i, "unknown node '%s'" % str(r.get("node", "")))
	for i: int in d.get("keyItems", []).size():
		var k: Dictionary = c.dict(d["keyItems"][i], "keyItems[%d]" % i)
		for room: String in str(k.get("foundIn", "")).replace(" ", "").split(",", false):
			if not ids.has(room):
				c.fail("keyItems[%d].foundIn" % i, "unknown node '%s'" % room)
	return c.errors


static func _connection(c: DataCheck, e: Dictionary, f: String, ids: Dictionary[String, bool], locks: Dictionary) -> void:
	for end: String in ["a", "b"]:
		var id: String = c.str_of(e, end, f)
		if not ids.has(id) and not id.begins_with(LocationGraph.WORLD_PREFIX):
			c.fail(f + "." + end, "unknown node '%s'" % id)
	var lock: Variant = e.get("locked")
	if lock != null and not locks.has(str(lock)):
		c.fail(f + ".locked", "no condition in locks.json for '%s'" % str(lock))
