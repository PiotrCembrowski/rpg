class_name DataValidators
extends RefCounted
## Validation of the top-level data files. Each returns "file: field: problem" lines.


static func validate_all(data: Node) -> PackedStringArray:
	var out := PackedStringArray()
	out.append_array(heroes(data.doc("heroes"), data.path_of("heroes")))
	out.append_array(scenes(data.doc("scenes"), data.path_of("scenes")))
	out.append_array(text(data.doc("text"), data.path_of("text")))
	for extra: Callable in _extra:
		out.append_array(extra.call(data))
	return out


## Domains register extra validators here (manor, world, battle, design files).
static var _extra: Array[Callable] = [
	ManorData.validate_doc,
	WorldData.validate_doc,
	World2Data.validate_doc,
	BattleData.validate_docs,
	QuestData.validate_doc,
	BakedSceneData.validate_lines,
	Progression.validate_doc,
	ItemBook.validate_doc,
	SidebarData.validate_doc,
	ThiefData.validate_doc,
	HumanData.validate_doc,
]


static func heroes(d: Dictionary, path: String) -> PackedStringArray:
	var c := DataCheck.new(path)
	var list: Array = c.arr(d.get("heroes"), "heroes")
	var ids: Dictionary[String, bool] = {}
	for i: int in list.size():
		var f: String = "heroes[%d]" % i
		var h: Dictionary = c.dict(list[i], f)
		var id: String = c.str_of(h, "id", f)
		ids[id] = true
		c.str_of(h, "name", f)
		c.str_of(h, "class", f)
		c.res_file(c.str_of(h, "file", f), f + ".file")
		var st: Dictionary = c.dict(h.get("stats"), f + ".stats")
		for k: String in ["hp", "strength", "defense", "speed", "faith"]:
			c.num(st, k, f + ".stats")
		if st.has("magic"):
			c.fail(f + ".stats.magic", "heroes have no Magic attribute")
		var ts: Dictionary = c.dict(h.get("titleScreen"), f + ".titleScreen")
		c.num(ts, "x", f + ".titleScreen")
		c.num(ts, "y", f + ".titleScreen")
		c.arr(h.get("passives"), f + ".passives")
		if h.has("animations"):
			_hero_animations(c, c.dict(h["animations"], f + ".animations"), f + ".animations")
	var title: Dictionary = c.dict(d.get("titleScreen"), "titleScreen")
	for id: Variant in c.arr(title.get("drawOrder"), "titleScreen.drawOrder"):
		if not ids.has(str(id)):
			c.fail("titleScreen.drawOrder", "unknown hero " + str(id))
	c.num(d, "feetRow", "")
	return c.errors


## idle/walk: {direction: [frame paths]}, every frame the same size; alias: {direction: direction}.
static func _hero_animations(c: DataCheck, a: Dictionary, f: String) -> void:
	c.num(a, "fps", f)
	var size := Vector2i(-1, -1)
	for state: String in ["idle", "walk"]:
		var by_dir: Dictionary = c.dict(a.get(state), f + "." + state)
		for dir: String in by_dir:
			if not AnimationSet.DIRECTIONS.has(dir):
				c.fail(f + "." + state, "unknown direction " + dir)
			var list: Array = c.arr(by_dir[dir], f + "." + state + "." + dir)
			if list.is_empty():
				c.fail(f + "." + state + "." + dir, "no frames")
			for p: Variant in list:
				var where: String = f + "." + state + "." + dir
				c.res_file(str(p), where)
				if not ResourceLoader.exists(str(p)):
					continue
				var tex := load(str(p)) as Texture2D
				if tex == null:
					c.fail(where, "not a texture: " + str(p))
				elif size.x < 0:
					size = Vector2i(tex.get_size())
				elif Vector2i(tex.get_size()) != size:
					c.fail(where, "%s is %s, the other frames are %s" % [p, Vector2i(tex.get_size()), size])
	var alias: Dictionary = c.dict(a.get("alias", {}), f + ".alias")
	for dir: String in alias:
		if not AnimationSet.DIRECTIONS.has(dir) or not AnimationSet.DIRECTIONS.has(str(alias[dir])):
			c.fail(f + ".alias", "bad direction %s -> %s" % [dir, alias[dir]])


static func scenes(d: Dictionary, path: String) -> PackedStringArray:
	var c := DataCheck.new(path)
	var all: Dictionary = c.dict(d.get("scenes"), "scenes")
	for id: String in all:
		var f: String = "scenes." + id
		var e: Dictionary = c.dict(all[id], f)
		var kind: String = c.str_of(e, "kind", f)
		if kind not in ["flat", "baked", "world", "world_explore", "battle"]:
			c.fail(f + ".kind", "unknown kind " + kind)
		if kind in ["flat", "baked", "world", "world_explore"]:
			c.res_file(c.str_of(e, "json", f), f + ".json")
	return c.errors


static func text(d: Dictionary, path: String) -> PackedStringArray:
	var c := DataCheck.new(path)
	if d.is_empty():
		c.fail("", "empty or missing")
	return c.errors
