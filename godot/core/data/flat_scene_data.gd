class_name FlatSceneData
extends RefCounted
## Validates a flat scene.json (640×360 screen-space scene).


static func validate(d: Dictionary, c: DataCheck) -> void:
	var path: String = str(d.get("_path", ""))
	c.str_of(d, "name", "")
	var layers: Dictionary = c.dict(d.get("layers"), "layers")
	for k: String in ["background", "walkMask", "lightMap"]:
		c.res_file(JsonIO.sibling(path, c.str_of(layers, k, "layers")), "layers." + k)
	if layers.has("foreground"):
		c.res_file(JsonIO.sibling(path, str(layers["foreground"])), "layers.foreground")
	var props: Array = c.arr(d.get("props", []), "props")
	for i: int in props.size():
		var f: String = "props[%d]" % i
		var p: Dictionary = c.dict(props[i], f)
		c.res_file(JsonIO.sibling(path, c.str_of(p, "sprite", f)), f + ".sprite")
		c.num(p, "x", f)
		c.num(p, "y", f)
		c.num(p, "baseY", f)
	if d.has("player"):
		var pl: Dictionary = c.dict(d["player"], "player")
		var st: Dictionary = c.dict(pl.get("start"), "player.start")
		c.num(st, "x", "player.start")
		c.num(st, "y", "player.start")
	var hs: Array = c.arr(d.get("hotspots", []), "hotspots")
	for i: int in hs.size():
		var f: String = "hotspots[%d]" % i
		var h: Dictionary = c.dict(hs[i], f)
		c.str_of(h, "id", f)
		_polygon(h.get("polygon"), c, f + ".polygon")
		c.vec(h.get("interactPoint"), 2, f + ".interactPoint")
		c.str_of(h, "examine", f)
	var ex: Array = c.arr(d.get("exits", []), "exits")
	for i: int in ex.size():
		var f: String = "exits[%d]" % i
		var e: Dictionary = c.dict(ex[i], f)
		c.str_of(e, "id", f)
		c.str_of(e, "to", f)
		_polygon(e.get("polygon"), c, f + ".polygon")
		c.vec(e.get("spawnPoint"), 2, f + ".spawnPoint")
		if e.get("to") == "world":
			PlaceTargets.check_world_spawn(c, e, f)
		if e.has("locked") and e["locked"] != null and not (e["locked"] is String):
			c.fail(f + ".locked", "expected text or null")


static func _polygon(v: Variant, c: DataCheck, field: String) -> void:
	var a: Array = c.arr(v, field)
	if a.size() < 3:
		c.fail(field, "a polygon needs at least 3 points")
	for i: int in a.size():
		c.vec(a[i], 2, "%s[%d]" % [field, i])
