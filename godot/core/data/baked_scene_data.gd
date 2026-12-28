class_name BakedSceneData
extends RefCounted
## Validates a baked scene.json (section 10): projection, depth, walk and floor grids,
## background (chunks or one image), lights, NPCs, spawn points and exits.


static func validate(d: Dictionary, c: DataCheck) -> void:
	var path: String = str(d.get("_path", ""))
	c.str_of(d, "id", "")
	c.str_of(d, "title", "")
	if c.num(d, "walkSpeed", "", true, BakedRules.WALK_SPEED) <= 0.0:
		c.fail("walkSpeed", "must be positive")
	var size: PackedFloat64Array = c.vec(d.get("size"), 2, "size")
	var proj: Dictionary = c.dict(d.get("projection"), "projection")
	c.num(proj, "ox", "projection")
	c.num(proj, "oy", "projection")
	c.num(d, "groundZ", "")
	var depth: Dictionary = c.dict(d.get("depth"), "depth")
	var bin: String = JsonIO.sibling(path, c.str_of(depth, "bin", "depth"))
	if not FileAccess.file_exists(bin):
		c.fail("depth.bin", "missing file %s" % bin)
	elif size.size() == 2:
		var want: int = int(size[0]) * int(size[1]) * 2
		if int(c.num(depth, "width", "depth")) != int(size[0]) or int(c.num(depth, "height", "depth")) != int(size[1]):
			c.fail("depth", "width/height differ from size")
		var f := FileAccess.open(bin, FileAccess.READ)
		if f != null and f.get_length() != want:
			c.fail("depth.bin", "%d bytes, expected %d (width × height × 2)" % [f.get_length(), want])
	var walk: Dictionary = c.dict(d.get("walk"), "walk")
	c.res_file(JsonIO.sibling(path, c.str_of(walk, "image", "walk")), "walk.image")
	c.num(walk, "cell", "walk")
	c.res_file(JsonIO.sibling(path, c.str_of(c.dict(d.get("floor"), "floor"), "image", "floor")), "floor.image")
	if d.get("chunks") is Dictionary:
		var ch: Dictionary = d["chunks"]
		for k: String in ["size", "cols", "rows"]:
			c.num(ch, k, "chunks")
		var first: String = JsonIO.sibling(path, str(ch.get("dir", "")) + "/" + str(ch.get("pattern", "")).replace("{row}", "0").replace("{col}", "0"))
		c.res_file(first, "chunks.pattern")
	else:
		c.res_file(JsonIO.sibling(path, c.str_of(d, "image", "")), "image")
	c.vec(d.get("ambient"), 3, "ambient")
	var lights: Array = c.arr(d.get("lights"), "lights")
	for i: int in lights.size():
		var l: Dictionary = c.dict(lights[i], "lights[%d]" % i)
		for k: String in ["x", "y", "z", "radius"]:
			c.num(l, k, "lights[%d]" % i)
		c.vec(l.get("color"), 3, "lights[%d].color" % i)
	var spawn: Dictionary = c.dict(d.get("spawn"), "spawn")
	for k: String in spawn:
		c.vec(spawn[k], 3, "spawn." + k)
	var npcs: Array = c.arr(d.get("npcs"), "npcs")
	for i: int in npcs.size():
		var n: Dictionary = c.dict(npcs[i], "npcs[%d]" % i)
		c.res_file(c.str_of(n, "sprite", "npcs[%d]" % i), "npcs[%d].sprite" % i)
		c.str_of(n, "preset", "npcs[%d]" % i)
		for k: String in ["x", "y", "z"]:
			c.num(n, k, "npcs[%d]" % i)
	var exits: Array = c.arr(d.get("exits"), "exits")
	for i: int in exits.size():
		var f: String = "exits[%d]" % i
		var e: Dictionary = c.dict(exits[i], f)
		c.str_of(e, "id", f)
		c.vec(e.get("rect"), 4, f + ".rect")
		var to: String = c.str_of(e, "to", f)
		if to == "world":
			PlaceTargets.check_world_spawn(c, e, f)
		elif e.get("spawn") != null and not (e["spawn"] is String):
			c.fail(f + ".spawn", "expected a spawn name")
		if not e.get("edge", false):
			c.str_of(e, "prompt", f)


## npc_lines.json: a {name, text} per preset, and one for every preset a baked scene uses.
static func validate_lines(data: Node) -> PackedStringArray:
	var path: String = data.path_of("npc_lines")
	var c := DataCheck.new(path)
	var lines: Dictionary = c.dict(data.doc("npc_lines").get("lines"), "lines")
	for k: String in lines:
		var l: Dictionary = c.dict(lines[k], "lines." + k)
		c.str_of(l, "name", "lines." + k)
		c.str_of(l, "text", "lines." + k)
	for id: String in data.scene_ids("baked"):
		var sc: Variant = JsonIO.read(str(data.scene_entry(id).get("json", "")))
		if not (sc is Dictionary):
			continue
		for n: Variant in sc.get("npcs", []):
			if n is Dictionary and not lines.has(str(n.get("preset", ""))):
				c.fail("lines", "no line for preset '%s' (used in %s)" % [n.get("preset", ""), id])
	return c.errors
