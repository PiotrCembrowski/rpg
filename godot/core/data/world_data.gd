class_name WorldData
extends RefCounted
## Validation of battle/encounters.json (named encounters for battle targets). The old
## point-to-point world map (world.json) is no longer loaded; the explorable map is
## validated by World2Data.


static func validate_doc(data: Node) -> PackedStringArray:
	return validate_encounters(data.doc("encounters"), data.path_of("encounters"), data.doc("enemies"),
		data.doc("formation"))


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
