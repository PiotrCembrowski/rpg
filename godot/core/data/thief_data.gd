class_name ThiefData
extends RefCounted
## Validation of the Thief's data (thief prompt §1, §3, §4): town_thief.json, the enemy fields
## that only the Thief uses so far (steal, fallback, cooldownTurns, flee, mercy), the general
## key-item list in items.json and the side quests' startWhen and reward.

## Statuses and skill flags that can break the Thief's Smoke-and-Run wind-up.
const BREAK_WITH: Array[String] = ["interruptsChannel", "stunned", "dominated"]
const CONDITIONS: Array[String] = ["visited", "item", "flag"]


static func validate_doc(data: Node) -> PackedStringArray:
	var out := PackedStringArray()
	out.append_array(validate_town(data.doc("town_thief"), data.path_of("town_thief"),
		data.doc("items"), data.doc("enemies")))
	out.append_array(validate_enemy_extras(data.doc("enemies"), data.path_of("enemies"), data.doc("items")))
	out.append_array(validate_key_items(data.doc("items"), data.path_of("items")))
	out.append_array(validate_quest_extras(data.doc("quests"), data.path_of("quests"), data.doc("items")))
	return out


static func validate_town(d: Dictionary, path: String, items: Dictionary, enemies: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	if d.is_empty():
		c.fail("", "empty or missing")
		return c.errors
	var scene_id: String = c.str_of(d, "scene", "")
	var scene: Dictionary = Data.scene_json(scene_id) if not scene_id.is_empty() else {}
	if scene.is_empty():
		c.fail("scene", "unknown scene '%s'" % scene_id)
	var spawns: Dictionary = scene.get("spawn", {})
	var exits: Dictionary = {}
	for e: Dictionary in scene.get("exits", []):
		exits[str(e.get("id", ""))] = e
	var ap: Dictionary = c.dict(d.get("appears"), "appears")
	for t: Variant in c.arr(ap.get("timeOfDay"), "appears.timeOfDay"):
		if not TimeOfDay.ORDER.has(str(t)):
			c.fail("appears.timeOfDay", "unknown time of day '%s'" % str(t))
	var after: String = c.str_of(ap, "afterFlag", "appears")
	if after.begins_with("<"):
		c.fail("appears.afterFlag", "still the handoff placeholder")
	c.str_of(ap, "notWhileFlag", "appears")
	var sprites: Dictionary = c.dict(d.get("sprites"), "sprites")
	for k: String in ["sneak", "spotted"]:
		c.res_file(c.str_of(sprites, k, "sprites"), "sprites." + k)
	var route: Array = c.arr(d.get("route"), "route")
	if route.size() < 2:
		c.fail("route", "needs two points or more")
	for p: Variant in route:
		if not spawns.has(str(p)):
			c.fail("route", "no spawn '%s' in %s" % [str(p), scene_id])
	var wait: PackedFloat64Array = c.vec(d.get("waitAtPointSec"), 2, "waitAtPointSec")
	if wait.size() == 2 and (wait[0] < 0.0 or wait[1] < wait[0]):
		c.fail("waitAtPointSec", "expected [min, max] with 0 ≤ min ≤ max")
	var sm: Dictionary = c.dict(d.get("speedMult"), "speedMult")
	var flee: float = c.num(sm, "flee", "speedMult")
	c.num(sm, "patrol", "speedMult")
	if flee >= BakedRules.RUN_FACTOR:
		c.fail("speedMult.flee", "must stay below Aldric's run (%.2f × his walk) so a chase can be won" % BakedRules.RUN_FACTOR)
	var vis: Dictionary = c.dict(d.get("vision"), "vision")
	c.num(vis, "rangeUnits", "vision")
	var cone: float = c.num(vis, "coneDeg", "vision")
	if cone <= 0.0 or cone > 360.0:
		c.fail("vision.coneDeg", "must be 0..360")
	c.num(d, "catchRadiusUnits", "")
	for g: Variant in c.arr(d.get("escapeGates"), "escapeGates"):
		if not spawns.has(str(g)):
			c.fail("escapeGates", "no spawn '%s' in %s" % [str(g), scene_id])
		if str(exits.get(str(g), {}).get("to", "")) != "world":
			c.fail("escapeGates", "'%s' is not a gate out of %s" % [str(g), scene_id])
	var groups: Dictionary = c.dict(d.get("groupByNight"), "groupByNight")
	if groups.is_empty():
		c.fail("groupByNight", "no nights")
	for k: String in groups:
		var r: PackedFloat64Array = c.vec(groups[k], 2, "groupByNight." + k)
		if not k.is_valid_int() or int(k) < 1:
			c.fail("groupByNight." + k, "night keys are 1, 2, 3 …")
		if r.size() == 2 and (r[0] < 1 or r[1] < r[0] or r[1] > 3):
			c.fail("groupByNight." + k, "expected [min, max] in 1..3 (three enemy slots)")
	var ar: Dictionary = c.dict(d.get("arena"), "arena")
	c.str_of(ar, "id", "arena")
	if not BattleData.ARENAS.has(c.str_of(ar, "fallback", "arena")):
		c.fail("arena.fallback", "unknown arena")
	var key: Dictionary = c.dict(c.dict(d.get("loot"), "loot").get("keyItem"), "loot.keyItem")
	var kid: String = c.str_of(key, "id", "loot.keyItem")
	if not key_item_ids(items).has(kid):
		c.fail("loot.keyItem.id", "'%s' is not in items.json keyItems" % kid)
	var altar: Dictionary = c.dict(d.get("altar"), "altar")
	if Data.scene_json(c.str_of(altar, "scene", "altar")).is_empty():
		c.fail("altar.scene", "unknown scene")
	c.vec(altar.get("point"), 3, "altar.point")
	c.num(altar, "radiusUnits", "altar")
	for k: String in ["prompt", "linePriest", "lineSacristy", "lineReturnedByThief", "lineReturnedByThiefSacristy"]:
		c.str_of(altar, k, "altar")
	var gl: Dictionary = c.dict(d.get("glow"), "glow")
	for k: String in ["radiusPx", "spottedRadiusPx"]:
		c.num(gl, k, "glow")
	for k: String in ["alpha", "spottedAlpha"]:
		var a: float = c.num(gl, k, "glow")
		if a < 0.0 or a > 0.35:
			c.fail("glow." + k, "at most 0.35")
	if not enemies.has("thief"):
		c.fail("", "enemies.json has no thief")
	return c.errors


## Fields of enemies.json actions and enemies that the Thief introduced.
static func validate_enemy_extras(d: Dictionary, path: String, items: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	for id: String in d:
		if not (d[id] is Dictionary):
			continue
		var e: Dictionary = d[id]
		var ids: Dictionary = {}
		for a: Variant in e.get("actions", []):
			if a is Dictionary:
				ids[str(a.get("id", ""))] = true
		for i: int in e.get("actions", []).size():
			var a: Variant = e["actions"][i]
			if not (a is Dictionary):
				continue
			var af: String = "%s.actions[%d]" % [id, i]
			if a.has("steal"):
				if str(a["steal"]) != "consumable":
					c.fail(af + ".steal", "only 'consumable' is implemented")
				if c.num(a, "maxCarried", af) < 1:
					c.fail(af + ".maxCarried", "at least 1")
				if not ids.has(str(a.get("fallback", ""))):
					c.fail(af + ".fallback", "no action '%s' on %s" % [str(a.get("fallback", "")), id])
			if a.has("cooldownTurns") and c.num(a, "cooldownTurns", af) < 0:
				c.fail(af + ".cooldownTurns", "≥ 0")
			if bool(a.get("prefersFrontRow", false)) and bool(a.get("prefersBackRow", false)):
				c.fail(af, "prefersFrontRow and prefersBackRow both set")
		if e.has("tags"):
			for t: Variant in c.arr(e["tags"], id + ".tags"):
				if not (t is String):
					c.fail(id + ".tags", "expected strings")
			if e["tags"].has("human") and bool(e.get("unholy", false)):
				c.fail(id + ".unholy", "a human is not unholy")
		if e.has("flee"):
			var f: Dictionary = c.dict(e["flee"], id + ".flee")
			_pct(c, f, "belowHpPct", id + ".flee")
			if c.num(f, "windupTurns", id + ".flee") != 1.0:
				c.fail(id + ".flee.windupTurns", "only a one-turn wind-up is implemented")
			c.str_of(f, "tell", id + ".flee")
			for b: Variant in c.arr(f.get("breakWith"), id + ".flee.breakWith"):
				if not BREAK_WITH.has(str(b)):
					c.fail(id + ".flee.breakWith", "unknown '%s' (expected one of %s)" % [str(b), ", ".join(BREAK_WITH)])
		if e.has("mercy"):
			var m: Dictionary = c.dict(e["mercy"], id + ".mercy")
			_pct(c, m, "belowHpPct", id + ".mercy")
			c.str_of(m, "line", id + ".mercy")
	return c.errors


static func validate_key_items(items: Dictionary, path: String) -> PackedStringArray:
	var c := DataCheck.new(path)
	var seen: Dictionary = {}
	var consumables: Dictionary = {}
	for it: Variant in items.get("consumables", []):
		if it is Dictionary:
			consumables[str(it.get("id", ""))] = true
	var list: Array = c.arr(items.get("keyItems"), "keyItems")
	for i: int in list.size():
		var f: String = "keyItems[%d]" % i
		var k: Dictionary = c.dict(list[i], f)
		var kid: String = c.str_of(k, "id", f)
		c.str_of(k, "name", f)
		c.str_of(k, "desc", f)
		if seen.has(kid) or consumables.has(kid):
			c.fail(f + ".id", "duplicate id " + kid)
		seen[kid] = true
	return c.errors


## Side quests that start by themselves (startWhen) and give a reward.
static func validate_quest_extras(d: Dictionary, path: String, items: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	var consumables: Dictionary = {}
	for it: Variant in items.get("consumables", []):
		if it is Dictionary:
			consumables[str(it.get("id", ""))] = true
	var list: Array = d.get("quests", [])
	for i: int in list.size():
		if not (list[i] is Dictionary):
			continue
		var q: Dictionary = list[i]
		var f: String = "quests[%d]" % i
		if q.has("startWhen"):
			var parts: PackedStringArray = str(q["startWhen"]).split(":", true, 1)
			if parts.size() != 2 or not CONDITIONS.has(parts[0]):
				c.fail(f + ".startWhen", "expected visited:<id>, item:<id> or flag:<id>")
			if str(q.get("kind", "")) == "main":
				c.fail(f + ".startWhen", "only side quests start by themselves")
		if q.has("reward"):
			var r: Dictionary = c.dict(q["reward"], f + ".reward")
			var its: Dictionary = c.dict(r.get("items", {}), f + ".reward.items")
			for k: String in its:
				if not consumables.has(k):
					c.fail(f + ".reward.items." + k, "not an items.json consumable")
				if int(its[k]) < 1:
					c.fail(f + ".reward.items." + k, "at least 1")
			c.str_of(r, "line", f + ".reward")
	return c.errors


static func key_item_ids(items: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var list: Variant = items.get("keyItems", [])
	if list is Array:
		for k: Variant in list:
			if k is Dictionary:
				out.append(str(k.get("id", "")))
	return out


static func _pct(c: DataCheck, d: Dictionary, k: String, f: String) -> void:
	var v: float = c.num(d, k, f)
	if v <= 0.0 or v >= 1.0:
		c.fail(f + "." + k, "must be between 0 and 1")
