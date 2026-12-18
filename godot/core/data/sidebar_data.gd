class_name SidebarData
extends RefCounted
## data/design/sidebar.json: hero sheets, local maps, settings defaults and the menu keys.

const PANELS: PackedStringArray = ["profile", "map", "settings"]
const SIDES: PackedStringArray = ["left", "right", "top", "bottom"]
const WINDOW_MODES: PackedStringArray = ["fullscreen", "windowed", "borderless"]
const MOTION: PackedStringArray = ["full", "reduced", "off"]
const TEXT_SPEEDS: PackedStringArray = ["slow", "normal", "fast"]
const BATTLE_ANIMS: PackedStringArray = ["full", "fast"]


static func doc() -> Dictionary:
	return Data.doc("sidebar")


static func hero(id: String) -> Dictionary:
	return doc().get("heroes", {}).get(id, {})


## The local map shown for a place: its own entry, the parent's for an interior, or "".
static func local_map_id(scene_id: String) -> String:
	var maps: Dictionary = doc().get("localMaps", {})
	if maps.has(scene_id):
		return scene_id
	var parent: String = str(doc().get("interiorsUseParentMap", {}).get(scene_id, ""))
	return parent if maps.has(parent) else ""


static func local_map(map_id: String) -> Dictionary:
	return doc().get("localMaps", {}).get(map_id, {})


static func validate_doc(data: Node) -> PackedStringArray:
	return validate(data.doc("sidebar"), data.path_of("sidebar"), data.hero_ids(), data.scene_ids())


static func validate(d: Dictionary, path: String, hero_ids: PackedStringArray,
		scene_ids: PackedStringArray) -> PackedStringArray:
	var c := DataCheck.new(path)
	if d.is_empty():
		c.fail("", "empty or missing")
		return c.errors
	var heroes: Dictionary = c.dict(d.get("heroes"), "heroes")
	for id: String in hero_ids:
		if not heroes.has(id):
			c.fail("heroes." + id, "missing (every hero needs a sheet)")
	for id: String in heroes:
		var f: String = "heroes." + id
		var h: Dictionary = c.dict(heroes[id], f)
		for k: String in ["title", "role", "tagline", "faithAnchor", "weakPoint", "badge"]:
			c.str_of(h, k, f)
		var ps: Array = c.arr(h.get("passives"), f + ".passives")
		for i: int in ps.size():
			var p: Dictionary = c.dict(ps[i], "%s.passives[%d]" % [f, i])
			for k: String in ["name", "tag", "text"]:
				c.str_of(p, k, "%s.passives[%d]" % [f, i])
	var maps: Dictionary = c.dict(d.get("localMaps"), "localMaps")
	for id: String in maps:
		_local_map(c, maps[id], "localMaps." + id, scene_ids)
	var parents: Dictionary = c.dict(d.get("interiorsUseParentMap"), "interiorsUseParentMap")
	for k: String in parents:
		if not scene_ids.has(k):
			c.fail("interiorsUseParentMap." + k, "unknown scene")
		if not maps.has(str(parents[k])):
			c.fail("interiorsUseParentMap." + k, "no local map '%s'" % str(parents[k]))
	_defaults(c, c.dict(d.get("settingsDefaults"), "settingsDefaults"))
	return c.errors


static func _local_map(c: DataCheck, v: Variant, f: String, scene_ids: PackedStringArray) -> void:
	var m: Dictionary = c.dict(v, f)
	var scene: String = c.str_of(m, "scene", f)
	if not scene.is_empty() and not scene_ids.has(scene):
		c.fail(f + ".scene", "unknown scene '%s'" % scene)
	c.str_of(m, "title", f)
	c.str_of(m, "subtitle", f)
	c.res_file(c.str_of(m, "image", f), f + ".image")
	c.vec(m.get("imageSize"), 2, f + ".imageSize")
	c.vec(m.get("sourceSize"), 2, f + ".sourceSize")
	if c.num(m, "scale", f) <= 0.0:
		c.fail(f + ".scale", "must be positive")
	var places: Array = c.arr(m.get("places"), f + ".places")
	for i: int in places.size():
		var pf: String = "%s.places[%d]" % [f, i]
		var p: Dictionary = c.dict(places[i], pf)
		c.num(p, "n", pf)
		c.str_of(p, "name", pf)
		c.vec(p.get("px"), 2, pf + ".px")
		c.str_of(p, "door", pf, true)
	var exit_ids: Dictionary[String, bool] = {}
	var exits: Array = c.arr(m.get("exits"), f + ".exits")
	for i: int in exits.size():
		var ef: String = "%s.exits[%d]" % [f, i]
		var e: Dictionary = c.dict(exits[i], ef)
		exit_ids[c.str_of(e, "id", ef)] = true
		c.str_of(e, "label", ef)
		c.vec(e.get("px"), 2, ef + ".px")
		if not SIDES.has(c.str_of(e, "side", ef)):
			c.fail(ef + ".side", "expected one of " + ", ".join(SIDES))
		c.str_of(e, "worldSpawn", ef)
	var qe: Dictionary = c.dict(m.get("questExits", {}), f + ".questExits")
	for k: String in qe:
		if not exit_ids.has(str(qe[k])):
			c.fail(f + ".questExits." + k, "unknown exit '%s'" % str(qe[k]))
	c.dict(m.get("subLocations", {}), f + ".subLocations")


static func _defaults(c: DataCheck, d: Dictionary) -> void:
	var a: Dictionary = c.dict(d.get("audio"), "settingsDefaults.audio")
	for k: String in ["master", "music", "sfx", "ambience"]:
		var v: float = c.num(a, k, "settingsDefaults.audio")
		if v < 0.0 or v > 100.0:
			c.fail("settingsDefaults.audio." + k, "must be 0–100")
	var disp: Dictionary = c.dict(d.get("display"), "settingsDefaults.display")
	_enum(c, disp, "windowMode", WINDOW_MODES, "settingsDefaults.display")
	_enum(c, disp, "ambientMotion", MOTION, "settingsDefaults.display")
	var ps: String = c.str_of(disp, "pixelScale", "settingsDefaults.display")
	if ps != "auto" and not ps.is_valid_int():
		c.fail("settingsDefaults.display.pixelScale", "expected \"auto\" or a whole number")
	c.boolean(disp, "screenShake", "settingsDefaults.display", false)
	c.num(disp, "brightness", "settingsDefaults.display")
	var g: Dictionary = c.dict(d.get("gameplay"), "settingsDefaults.gameplay")
	_enum(c, g, "textSpeed", TEXT_SPEEDS, "settingsDefaults.gameplay")
	_enum(c, g, "battleAnimations", BATTLE_ANIMS, "settingsDefaults.gameplay")
	c.boolean(g, "dangerWarnings", "settingsDefaults.gameplay", false)
	c.str_of(g, "language", "settingsDefaults.gameplay")


static func _enum(c: DataCheck, d: Dictionary, key: String, allowed: PackedStringArray, f: String) -> void:
	var v: String = c.str_of(d, key, f)
	if not v.is_empty() and not allowed.has(v):
		c.fail(f + "." + key, "expected one of " + ", ".join(allowed))
