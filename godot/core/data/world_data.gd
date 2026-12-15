class_name WorldData
extends RefCounted
## Validation of world.json (section 11) and battle/encounters.json.

const KINDS: Array[String] = ["town", "location", "dungeon", "road", "landmark", "quest", "junction"]
const ICONS: Array[String] = ["main_quest", "side_quest", "location", "dungeon", "shop", "rest"]


static func validate_doc(data: Node) -> PackedStringArray:
	var out := validate(data.doc("world"), data.path_of("world"), data.scene_ids(), data.manor())
	out.append_array(validate_encounters(data.doc("encounters"), data.path_of("encounters"), data.doc("enemies"),
		data.doc("formation")))
	return out


static func validate(d: Dictionary, path: String, scene_ids: PackedStringArray, manor: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	c.res_file(c.str_of(d, "image", ""), "image")
	c.res_file(c.str_of(d, "waterMask", ""), "waterMask")
	c.vec(d.get("size"), 2, "size")
	c.num(c.dict(d.get("travel"), "travel"), "pxPerSecond", "travel")
	var manor_ids: Dictionary[String, bool] = {}
	for m: Variant in manor.get("nodes", []):
		if m is Dictionary:
			manor_ids[str(m.get("id", ""))] = true
	var ids: Dictionary[String, Dictionary] = {}
	var nodes: Array = c.arr(d.get("nodes"), "nodes")
	for i: int in nodes.size():
		var f: String = "nodes[%d]" % i
		var n: Dictionary = c.dict(nodes[i], f)
		var id: String = c.str_of(n, "id", f)
		if ids.has(id):
			c.fail(f + ".id", "duplicate id " + id)
		ids[id] = n
		var kind: String = c.str_of(n, "kind", f)
		if kind not in KINDS:
			c.fail(f + ".kind", "unknown kind " + kind)
		if n.get("at") != null:
			c.vec(n["at"], 2, f + ".at")
		elif kind != "landmark":
			c.fail(f + ".at", "only a landmark label may have no point")
		if kind != "junction":
			c.str_of(n, "name", f)
		if n.get("banner") != null:
			c.vec(n["banner"], 2, f + ".banner")
		if n.get("label") != null:
			c.vec(n["label"], 2, f + ".label")
		if n.get("icon") != null and str(n["icon"]) not in ICONS:
			c.fail(f + ".icon", "unknown icon " + str(n["icon"]))
		var enter: Variant = n.get("enter")
		if enter is Dictionary:
			if enter.has("scene") and not scene_ids.has(str(enter["scene"])):
				c.fail(f + ".enter.scene", "unknown scene " + str(enter["scene"]))
			if enter.has("manorNode") and not manor_ids.has(str(enter["manorNode"])):
				c.fail(f + ".enter.manorNode", "unknown manor node " + str(enter["manorNode"]))
	var roads: Dictionary[String, String] = {}
	var edges: Array = c.arr(d.get("edges"), "edges")
	for i: int in edges.size():
		var f: String = "edges[%d]" % i
		var e: Dictionary = c.dict(edges[i], f)
		var a: String = c.str_of(e, "a", f)
		var b: String = c.str_of(e, "b", f)
		for end: String in [a, b]:
			if not ids.has(end):
				c.fail(f, "unknown node " + end)
		c.num(e, "hours", f)
		var danger: float = c.num(e, "danger", f)
		if danger < 0 or danger > 3 or danger != floorf(danger):
			c.fail(f + ".danger", "must be 0, 1, 2 or 3")
		c.boolean(e, "painted", f, false)
		var length: float = c.num(e, "length", f)
		var pts: Array = c.arr(e.get("points"), f + ".points")
		if pts.size() < 2:
			c.fail(f + ".points", "needs at least two points")
			continue
		var poly := PackedVector2Array()
		for p: Variant in pts:
			var v: PackedFloat64Array = c.vec(p, 2, f + ".points")
			if v.size() == 2:
				poly.append(Vector2(v[0], v[1]))
		if absf(WorldGraph.polyline_length(poly) - length) > maxf(2.0, length * 0.02):
			c.fail(f + ".length", "%.1f but the polyline is %.1f" % [length, WorldGraph.polyline_length(poly)])
		for pair: Array in [[a, 0], [b, poly.size() - 1]]:
			var n: Dictionary = ids.get(pair[0], {})
			if n.get("at") is Array and poly.size() == pts.size():
				var at := Vector2(float(n["at"][0]), float(n["at"][1]))
				if at.distance_to(poly[pair[1]]) > 16.0:  # the church road leaves Ashford 12 px from its point
					c.fail(f + ".points", "does not start/end at %s" % pair[0])
		if e.get("road") != null:
			roads[str(e["road"])] = a if a == "ashford" else b
	for id: String in ids:
		var enter: Variant = ids[id].get("enter")
		if enter is Dictionary and enter.get("spawnByRoad") is Dictionary:
			for road: String in enter["spawnByRoad"]:
				if not roads.has(road):
					c.fail("nodes.%s.enter.spawnByRoad.%s" % [id, road], "no edge has this road")
	if not ids.has(str(d.get("playerStart", ""))):
		c.fail("playerStart", "unknown node " + str(d.get("playerStart", "")))
	var amb: Dictionary = c.dict(d.get("ambient"), "ambient")
	for i: int in c.arr(amb.get("lights"), "ambient.lights").size():
		var l: Dictionary = c.dict(amb["lights"][i], "ambient.lights[%d]" % i)
		c.vec(l.get("at"), 2, "ambient.lights[%d].at" % i)
		c.num(l, "radius", "ambient.lights[%d]" % i)
		if str(l.get("kind", "")) not in ["warm", "red", "cold"]:
			c.fail("ambient.lights[%d].kind" % i, "warm, red or cold")
	var bats: Dictionary = c.dict(amb.get("bats"), "ambient.bats")
	c.vec(bats.get("center"), 2, "ambient.bats.center")
	c.vec(bats.get("radius"), 2, "ambient.bats.radius")
	c.num(bats, "count", "ambient.bats")
	var ui: Dictionary = c.dict(d.get("ui"), "ui")
	for k: String in ["legend", "controls", "flavour", "title"]:
		c.arr(ui.get(k), "ui." + k)
	return c.errors


static func validate_encounters(d: Dictionary, path: String, enemies: Dictionary, formation: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	c.num(d, "rollPerDanger", "")
	var slots: Dictionary[String, bool] = {}
	for s: Variant in formation.get("enemies", []):
		slots[str(s.get("slot", ""))] = true
	var encs: Dictionary = c.dict(d.get("encounters"), "encounters")
	for id: String in encs:
		var e: Dictionary = c.dict(encs[id], "encounters." + id)
		c.str_of(e, "arena", "encounters." + id)
		var sl: Dictionary = c.dict(e.get("slots"), "encounters.%s.slots" % id)
		if sl.is_empty():
			c.fail("encounters.%s.slots" % id, "no enemies")
		for s: String in sl:
			if not slots.has(s):
				c.fail("encounters.%s.slots.%s" % [id, s], "not a formation.json enemy slot")
			if not enemies.has(str(sl[s])):
				c.fail("encounters.%s.slots.%s" % [id, s], "unknown enemy " + str(sl[s]))
	var pools: Dictionary = c.dict(d.get("pools"), "pools")
	for lvl: String in ["1", "2", "3"]:
		for id: Variant in c.arr(pools.get(lvl), "pools." + lvl):
			if not encs.has(str(id)):
				c.fail("pools." + lvl, "unknown encounter " + str(id))
	return c.errors
