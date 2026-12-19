class_name BattleData
extends RefCounted
## Validation of the battle data: enemies.json, skills.json, formation.json, sprites.json
## and the formula keys of balance.json and faith.json. (encounters.json: WorldData.)

const DAMAGE_TYPES: Array[String] = ["slash", "pierce", "blunt", "holy", "magic"]
const TARGETS: Array[String] = ["self", "enemy", "all_enemies", "all_unholy", "ally", "all_allies", "fallen_ally"]
## Targets of enemy actions (none = one hero chosen by the AI).
const ENEMY_TARGETS: Array[String] = ["", "front_row", "row", "all_heroes"]
## The arenas that exist (only the graveyard so far).
const ARENAS: Dictionary[String, String] = {
	"graveyard": "res://assets/battle/arena/graveyard_bg.png",
}


static func validate_docs(data: Node) -> PackedStringArray:
	var out := PackedStringArray()
	out.append_array(validate_enemies(data.doc("enemies"), data.path_of("enemies")))
	out.append_array(validate_skills(data.doc("skills"), data.path_of("skills"), data.hero_ids()))
	out.append_array(validate_formation(data.doc("formation"), data.path_of("formation"), data.doc("enemies"), data.hero_ids()))
	out.append_array(validate_sprites(data.doc("battle_sprites"), data.path_of("battle_sprites")))
	out.append_array(validate_formulas(data.doc("balance"), data.path_of("balance"), data.doc("faith"), data.path_of("faith"), data.hero_ids()))
	# A status from a physical action (no "magic") needs its chance and delay in balance.json.
	var ec := DataCheck.new(data.path_of("enemies"))
	var sts: Dictionary = data.doc("balance").get("statuses", {})
	for eid: String in data.doc("enemies"):
		if not (data.doc("enemies")[eid] is Dictionary):
			continue
		for a: Variant in data.doc("enemies")[eid].get("actions", []):
			if a is Dictionary and a.has("status") and not bool(a.get("magic", false)) \
					and str(sts.get(str(a["status"]), {}).get("kind", "")) != "physical":
				ec.fail("%s.%s.status" % [eid, a.get("id", "")], "no physical status '%s' in balance.json statuses" % a["status"])
	out.append_array(ec.errors)
	var c := DataCheck.new(data.path_of("encounters"))
	var encs: Dictionary = data.doc("encounters").get("encounters", {})
	for id: String in encs:
		if encs[id] is Dictionary and not ARENAS.has(str(encs[id].get("arena", ""))):
			c.fail("encounters.%s.arena" % id, "unknown arena " + str(encs[id].get("arena", "")))
	out.append_array(c.errors)
	return out


static func validate_enemies(d: Dictionary, path: String) -> PackedStringArray:
	var c := DataCheck.new(path)
	for id: String in d:
		if id == "note":
			continue
		var f: String = id
		var e: Dictionary = c.dict(d[id], f)
		if e.has("ai"):
			c.dict(e["ai"], f + ".ai")
		c.str_of(e, "name", f)
		for k: String in ["hp", "attack", "defense", "speed", "xp"]:
			c.num(e, k, f)
		for k: String in ["weak", "resist"]:
			for t: Variant in c.arr(e.get(k, []), "%s.%s" % [f, k]):
				if not DAMAGE_TYPES.has(str(t)):
					c.fail("%s.%s" % [f, k], "unknown damage type " + str(t))
		var acts: Array = c.arr(e.get("actions"), f + ".actions")
		if acts.is_empty():
			c.fail(f + ".actions", "no actions")
		for i: int in acts.size():
			var af: String = "%s.actions[%d]" % [f, i]
			var a: Dictionary = c.dict(acts[i], af)
			c.str_of(a, "id", af)
			c.num(a, "weight", af, true, 1.0)
			if not ENEMY_TARGETS.has(str(a.get("target", ""))):
				c.fail(af + ".target", "unknown enemy target " + str(a.get("target", "")))
			if bool(a.get("magic", false)):
				# A spell deals damage (base), or lands a status or Corruption against Faith.
				if not (a.has("status") or a.has("corruption")):
					c.num(a, "base", af)
				c.num(a, "potency", af)
			elif not a.has("status") and not a.has("healPctMaxHp") and not bool(a.get("auto", false)):
				# A blow needs its power; a drink (Another Round) or an auto action (Reload) does not.
				c.num(a, "power", af)
				if not DAMAGE_TYPES.has(str(a.get("type", ""))):
					c.fail(af + ".type", "unknown damage type " + str(a.get("type", "")))
	return c.errors


static func validate_skills(d: Dictionary, path: String, heroes: PackedStringArray) -> PackedStringArray:
	var c := DataCheck.new(path)
	for h: String in heroes:
		var list: Array = c.arr(d.get(h), h)
		var ids: Dictionary = {}
		for i: int in list.size():
			var f: String = "%s[%d]" % [h, i]
			var s: Dictionary = c.dict(list[i], f)
			var id: String = c.str_of(s, "id", f)
			ids[id] = true
			c.str_of(s, "name", f)
			if not TARGETS.has(str(s.get("target", ""))):
				c.fail(f + ".target", "unknown target " + str(s.get("target", "")))
			if s.has("power") and not DAMAGE_TYPES.has(str(s.get("type", ""))):
				c.fail(f + ".type", "unknown damage type " + str(s.get("type", "")))
			for k: String in s.get("cost", {}):
				if k not in ["resolve", "focus", "devotion", "devotionPerTurn", "guard"]:
					c.fail(f + ".cost." + k, "unknown resource")
		for need: String in ["attack"]:
			if not list.is_empty() and not ids.has(need):
				c.fail(h, "no '%s' skill" % need)
	return c.errors


static func validate_formation(d: Dictionary, path: String, enemies: Dictionary, heroes: PackedStringArray) -> PackedStringArray:
	var c := DataCheck.new(path)
	var slots: Dictionary = {}
	for side: String in ["enemies", "heroes"]:
		var list: Array = c.arr(d.get(side), side)
		for i: int in list.size():
			var f: String = "%s[%d]" % [side, i]
			var s: Dictionary = c.dict(list[i], f)
			slots[c.str_of(s, "slot", f)] = true
			c.num(s, "x", f)
			c.num(s, "y", f)
			if side == "heroes" and not heroes.has(str(s.get("default", ""))):
				c.fail(f + ".default", "unknown hero " + str(s.get("default", "")))
	var demo: Dictionary = c.dict(d.get("demo_encounter"), "demo_encounter")
	for s: String in demo:
		if not slots.has(s):
			c.fail("demo_encounter." + s, "not a slot")
		if not enemies.has(str(demo[s])):
			c.fail("demo_encounter." + s, "unknown enemy " + str(demo[s]))
	var o: Dictionary = c.dict(d.get("oath_strike_demo"), "oath_strike_demo")
	c.vec(o.get("strike_at"), 2, "oath_strike_demo.strike_at")
	c.vec(o.get("target_nudge"), 2, "oath_strike_demo.target_nudge")
	for a: Variant in c.arr(o.get("afterimages"), "oath_strike_demo.afterimages"):
		c.vec(a, 3, "oath_strike_demo.afterimages[]")
	var arc: Dictionary = c.dict(o.get("slash_arc"), "oath_strike_demo.slash_arc")
	c.num(arc, "cx", "oath_strike_demo.slash_arc")
	c.num(arc, "cy", "oath_strike_demo.slash_arc")
	c.vec(arc.get("radii"), 3, "oath_strike_demo.slash_arc.radii")
	c.vec(arc.get("deg"), 2, "oath_strike_demo.slash_arc.deg")
	return c.errors


static func validate_sprites(d: Dictionary, path: String) -> PackedStringArray:
	var c := DataCheck.new(path)
	var anchor: PackedFloat64Array = c.vec(d.get("anchor", [64, 124]), 2, "anchor")
	var all: Dictionary = c.dict(d.get("sprites"), "sprites")
	for id: String in all:
		var f: String = "sprites." + id
		var s: Dictionary = c.dict(all[id], f)
		c.res_file(c.str_of(s, "file", f), f + ".file")
		var faces: String = c.str_of(s, "faces", f)
		if faces not in ["left", "right"]:
			c.fail(f + ".faces", "expected left or right")
		c.vec(s.get("bounds"), 4, f + ".bounds")
		c.vec(s.get("targetBox"), 4, f + ".targetBox")
		c.num(s, "shadowWidth", f)
		for i: int in c.arr(s.get("lights", []), f + ".lights").size():
			var lf: String = "%s.lights[%d]" % [f, i]
			var l: Dictionary = c.dict(s["lights"][i], lf)
			for k: String in ["x", "y", "r", "k"]:
				c.num(l, k, lf)
			c.str_of(l, "color", lf)
		if s.has("groundLight"):
			var g: Dictionary = c.dict(s["groundLight"], f + ".groundLight")
			for k: String in ["dx", "dy", "w", "k"]:
				c.num(g, k, f + ".groundLight")
		if s.has("portrait"):
			var p: Dictionary = c.dict(s["portrait"], f + ".portrait")
			c.res_file(c.str_of(p, "file", f + ".portrait"), f + ".portrait.file")
	if anchor.size() == 2 and (anchor[0] != 64.0 or anchor[1] != 124.0):
		c.fail("anchor", "the battle stage assumes [64,124]")
	return c.errors


static func validate_formulas(balance: Dictionary, bpath: String, faith: Dictionary, fpath: String,
		heroes: PackedStringArray) -> PackedStringArray:
	var b := DataCheck.new(bpath)
	b.vec(balance.get("variance"), 2, "variance")
	b.num(b.dict(balance.get("crit"), "crit"), "chance", "crit")
	b.num(b.dict(balance.get("crit"), "crit"), "mult", "crit")
	var w: Dictionary = b.dict(balance.get("weakness"), "weakness")
	for k: String in ["weak", "resist"]:
		b.num(w, k, "weakness")
	b.num(b.dict(balance.get("guard"), "guard"), "damageMult", "guard")
	var res: Dictionary = b.dict(balance.get("resources"), "resources")
	for h: String in heroes:
		var r: Dictionary = b.dict(res.get(h), "resources." + h)
		b.str_of(r, "id", "resources." + h)
		b.num(r, "max", "resources." + h)
		b.num(r, "start", "resources." + h)
	var sts: Dictionary = b.dict(balance.get("statuses", {}), "statuses")
	for sid: String in sts:
		if sid == "note":
			continue
		var sd: Dictionary = b.dict(sts[sid], "statuses." + sid)
		if str(sd.get("kind", "")) == "physical":
			var ch: float = b.num(sd, "chance", "statuses." + sid)
			if ch < 0.0 or ch > 1.0:
				b.fail("statuses.%s.chance" % sid, "must be 0..1")
			# A hold delays the next turn (delayPct); a wound bleeds instead (dotPctMaxHp, turns).
			if sd.has("dotPctMaxHp"):
				b.num(sd, "turns", "statuses." + sid)
			else:
				b.num(sd, "delayPct", "statuses." + sid)
		elif str(sd.get("kind", "")) != "magic":
			b.fail("statuses.%s.kind" % sid, "physical or magic")
	if sts.has("ensnared"):
		for h: Variant in sts["ensnared"].get("cutFree", {}).get("freeFor", []):
			if not heroes.has(str(h)):
				b.fail("statuses.ensnared.cutFree.freeFor", "unknown hero " + str(h))
	var f := DataCheck.new(fpath)
	f.num(faith, "FAITH_K", "")
	if faith.has("RESIST_CAP"):
		f.fail("RESIST_CAP", "removed: magic resistance is clamped to 0..1 (Holy Water can reach 100%)")
	var st: Dictionary = f.dict(faith.get("status"), "status")
	for k: String in ["base", "step", "min", "max"]:
		f.num(st, k, "status")
	for i: int in f.arr(faith.get("corruption", {}).get("bands"), "corruption.bands").size():
		var band: Dictionary = f.dict(faith["corruption"]["bands"][i], "corruption.bands[%d]" % i)
		f.num(band, "from", "corruption.bands[%d]" % i)
		f.num(band, "to", "corruption.bands[%d]" % i)
	var out := PackedStringArray()
	out.append_array(b.errors)
	out.append_array(f.errors)
	return out
