class_name World2Data
extends RefCounted
## Validation of world2.json, the explorable world map (it replaces section 11's world.json).

const LOCATION_KINDS: Array[String] = ["town", "location", "dungeon", "landmark", "quest", "ancient"]
const ICONS: Array[String] = ["main_quest", "side_quest", "location", "dungeon", "shop", "rest", "ancient"]
const SPAWNS: Array[String] = ["ashford_gate_church", "ashford_gate_east", "ashford_gate_south",
	"undercroft_stairs", "morlaine_gate", "new_game_after_prologue"]


## fx: the fx chunk set (one per bg chunk), the particle points, stepped time, moon strip,
## wind and particle settings.
static func _check_fx(c: DataCheck, d: Dictionary) -> void:
	var fx: Dictionary = c.dict(d.get("fx"), "fx")
	var ch: Dictionary = c.dict(fx.get("chunks"), "fx.chunks")
	var bg: Dictionary = d.get("chunks", {})
	var dir: String = c.str_of(ch, "dir", "fx.chunks")
	var pattern: String = c.str_of(ch, "pattern", "fx.chunks")
	if not dir.is_empty() and not pattern.is_empty() and bg.has("rows"):
		for r: int in int(bg["rows"]):
			for col: int in int(bg["cols"]):
				var f: String = dir + "/" + pattern.replace("{row}", str(r)).replace("{col}", str(col))
				if not ResourceLoader.exists(f):
					c.fail("fx.chunks", "missing %s (one fx chunk per bg chunk)" % f)
	var pts: String = c.str_of(fx, "points", "fx")
	if not pts.is_empty() and not FileAccess.file_exists(pts):
		c.fail("fx.points", "missing " + pts)
	if c.num(fx, "stepsPerSecond", "fx") <= 0:
		c.fail("fx.stepsPerSecond", "expected > 0")
	c.vec(fx.get("moonPath"), 2, "fx.moonPath")
	var w: Dictionary = c.dict(fx.get("wind"), "fx.wind")
	c.num(w, "driftDeg", "fx.wind")
	c.num(w, "driftPeriodS", "fx.wind")
	for k: String in ["strength", "gustEveryS", "gustLengthS"]:
		var v: PackedFloat64Array = c.vec(w.get(k), 2, "fx.wind." + k)
		if v.size() == 2 and float(v[0]) > float(v[1]):
			c.fail("fx.wind." + k, "expected [min, max]")
	var p: Dictionary = c.dict(fx.get("particles"), "fx.particles")
	if c.num(p, "cap", "fx.particles") < 1:
		c.fail("fx.particles.cap", "expected ≥ 1")
	c.num(p, "margin", "fx.particles")
	var rates: Dictionary = c.dict(p.get("rates"), "fx.particles.rates")
	for k: String in ["spray", "mist", "bubbles", "debrisEveryS", "debrisSpeed", "leafEveryS", "fireflies", "firefliesMax", "mothsPerLight"]:
		c.num(rates, k, "fx.particles.rates")


static func validate_doc(data: Node) -> PackedStringArray:
	return validate(data.doc("world2"), data.path_of("world2"), data.scene_ids(), data.manor(), data.doc("enemies"),
		data.quests())


static func validate(d: Dictionary, path: String, scene_ids: PackedStringArray, manor: Dictionary,
		enemies: Dictionary, quests: Array) -> PackedStringArray:
	var c := DataCheck.new(path)
	if d.is_empty():
		c.fail("", "empty or missing")
		return c.errors
	c.vec(d.get("size"), 2, "size")
	var ch: Dictionary = c.dict(d.get("chunks"), "chunks")
	for k: String in ["size", "cols", "rows"]:
		c.num(ch, k, "chunks")
	if ch.has("dir") and ch.has("pattern"):
		for row: int in int(ch.get("rows", 0)):
			for col: int in int(ch.get("cols", 0)):
				c.res_file(str(ch["dir"]) + "/" + str(ch["pattern"]).replace("{row}", str(row)).replace("{col}", str(col)), "chunks")
	var dp: Dictionary = c.dict(d.get("depth"), "depth")
	var bin: String = c.str_of(dp, "bin", "depth")
	c.res_file(bin, "depth.bin")
	if FileAccess.file_exists(bin):
		var f := FileAccess.open(bin, FileAccess.READ)
		if f != null and f.get_length() != int(dp.get("width", 0)) * int(dp.get("height", 0)) * 2:
			c.fail("depth.bin", "%d bytes, expected width × height × 2" % f.get_length())
	var w: Dictionary = c.dict(d.get("walk"), "walk")
	for k: String in ["image", "terrain", "floor"]:
		c.res_file(c.str_of(w, k, "walk"), "walk." + k)
	for k: String in ["cell", "stepUp", "stepUpPaved"]:
		c.num(w, k, "walk")
	c.vec(w.get("grid"), 2, "walk.grid")
	var codes: Dictionary = c.dict(w.get("terrainCodes"), "walk.terrainCodes")
	for i: int in World2Rules.TERRAIN_CODES.size():
		if str(codes.get(str(i), "")) != World2Rules.TERRAIN_CODES[i]:
			c.fail("walk.terrainCodes." + str(i), "expected " + World2Rules.TERRAIN_CODES[i])
	var terr: Dictionary = c.dict(d.get("terrain"), "terrain")
	for n: String in World2Rules.TERRAIN_CODES.slice(1):
		var t: Dictionary = c.dict(terr.get(n), "terrain." + n)
		c.num(t, "speed", "terrain." + n)
		c.num(t, "encounter", "terrain." + n)
		if float(t.get("speed", 0)) <= 0.0:
			c.fail("terrain." + n + ".speed", "must be > 0")
	var pl: Dictionary = c.dict(d.get("player"), "player")
	c.res_file(c.str_of(pl, "sheet", "player"), "player.sheet")
	c.vec(pl.get("frame"), 2, "player.frame")
	c.vec(pl.get("shadow"), 2, "player.shadow")
	for k: String in ["feetRow", "walkSpeed", "runMult", "radius", "fps"]:
		c.num(pl, k, "player")
	if pl.get("rows") != World2Rules.ROWS:
		c.fail("player.rows", "expected %s" % [World2Rules.ROWS])
	if c.arr(pl.get("cols"), "player.cols").size() < 2:
		c.fail("player.cols", "needs idle and walk frames")
	c.vec(c.dict(d.get("stage"), "stage").get("size"), 2, "stage.size")
	var cam: Dictionary = c.dict(d.get("camera"), "camera")
	c.num(cam, "follow", "camera")
	c.vec(cam.get("deadzone"), 2, "camera.deadzone")
	var amb: Dictionary = c.dict(d.get("ambient"), "ambient")
	c.vec(amb.get("color"), 3, "ambient.color")
	var ls: Array = c.arr(amb.get("lights"), "ambient.lights")
	for i: int in ls.size():
		var l: Dictionary = c.dict(ls[i], "ambient.lights[%d]" % i)
		c.vec(l.get("pos"), 3, "ambient.lights[%d].pos" % i)
		c.vec(l.get("color"), 3, "ambient.lights[%d].color" % i)
		c.num(l, "radius", "ambient.lights[%d]" % i)
	c.res_file(c.str_of(amb, "waterMask", "ambient"), "ambient.waterMask")
	var bats: Dictionary = c.dict(amb.get("bats"), "ambient.bats")
	c.vec(bats.get("center"), 2, "ambient.bats.center")
	c.vec(bats.get("radius"), 2, "ambient.bats.radius")
	_check_fx(c, d)
	var spawns: Dictionary = c.dict(d.get("spawns"), "spawns")
	for id: String in SPAWNS:
		if not spawns.has(id):
			c.fail("spawns." + id, "missing")
	for id: String in spawns:
		c.vec(spawns[id], 3, "spawns." + id)
	var manor_ids: Dictionary[String, bool] = {}
	for m: Variant in manor.get("nodes", []):
		if m is Dictionary:
			manor_ids[str(m.get("id", ""))] = true
	var loc_ids: Dictionary[String, bool] = {}
	var locs: Array = c.arr(d.get("locations"), "locations")
	for i: int in locs.size():
		var f: String = "locations[%d]" % i
		var l: Dictionary = c.dict(locs[i], f)
		var id: String = c.str_of(l, "id", f)
		if loc_ids.has(id):
			c.fail(f + ".id", "duplicate id " + id)
		loc_ids[id] = true
		c.str_of(l, "name", f)
		if str(l.get("kind", "")) not in LOCATION_KINDS:
			c.fail(f + ".kind", "unknown kind %s" % l.get("kind"))
		if l.has("icon") and str(l["icon"]) not in ICONS:
			c.fail(f + ".icon", "unknown icon %s" % l["icon"])
		var tr: Dictionary = c.dict(l.get("trigger"), f + ".trigger")
		c.vec(tr.get("center"), 3, f + ".trigger.center")
		if float(tr.get("radius", 0)) <= 0.0:
			c.fail(f + ".trigger.radius", "must be > 0")
		c.vec(l.get("labelScreen"), 2, f + ".labelScreen")
		var e: Variant = l.get("enter")
		if e is Dictionary:
			if e.has("scene") and not scene_ids.has(str(e["scene"])):
				c.fail(f + ".enter.scene", "unknown scene %s" % e["scene"])
			if e.has("manorNode") and not manor_ids.has(str(e["manorNode"])):
				c.fail(f + ".enter.manorNode", "unknown manor node %s" % e["manorNode"])
		elif not l.get("panel", false) and str(l.get("kind", "")) != "landmark":
			c.fail(f, "needs enter or panel")
		if l.has("returnSpawn") and not spawns.has(str(l["returnSpawn"])):
			c.fail(f + ".returnSpawn", "unknown spawn %s" % l["returnSpawn"])
	var regs: Array = c.arr(d.get("regions"), "regions")
	for i: int in regs.size():
		var f: String = "regions[%d]" % i
		var r: Dictionary = c.dict(regs[i], f)
		c.str_of(r, "name", f)
		var dg: int = int(r.get("danger", -1))
		if dg < 0 or dg > 3:
			c.fail(f + ".danger", "must be 0..3")
		if i < regs.size() - 1 and c.arr(r.get("poly"), f + ".poly").size() < 3:
			c.fail(f + ".poly", "needs 3 points or more")
	var enc: Dictionary = c.dict(d.get("encounters"), "encounters")
	for k: String in ["rollEveryUnits", "base", "graceSeconds"]:
		c.num(enc, k, "encounters")
	var pools: Dictionary = c.dict(enc.get("pools"), "encounters.pools")
	for dg: String in ["1", "2", "3"]:
		var forms: Array = c.arr(pools.get(dg), "encounters.pools." + dg)
		if forms.is_empty():
			c.fail("encounters.pools." + dg, "empty")
		for form: Variant in forms:
			if not (form is Array) or (form as Array).is_empty() or (form as Array).size() > 4:
				c.fail("encounters.pools." + dg, "a formation is a list of 1–4 enemy ids")
				continue
			for en: Variant in form:
				if not enemies.get("enemies", enemies).has(str(en)):
					c.fail("encounters.pools." + dg, "unknown enemy %s" % en)
	_check_water(c, c.dict(enc.get("water"), "encounters.water"), enemies.get("enemies", enemies))
	var time_d: Dictionary = c.dict(d.get("time"), "time")
	c.num(time_d, "hoursPerUnit", "time")
	var nh: Array = c.arr(time_d.get("nightHours"), "time.nightHours")
	if nh.size() != 2 or nh.any(func(h: Variant) -> bool: return not (h is float or h is int) or float(h) < 0.0 or float(h) >= 24.0):
		c.fail("time.nightHours", "expected [start, end] hours in 0..24")
	var ov: Dictionary = c.dict(d.get("overview"), "overview")
	c.res_file(c.str_of(ov, "image", "overview"), "overview.image")
	var obj: Dictionary = c.dict(d.get("objective"), "objective")
	var quest_ids: Dictionary[String, Dictionary] = {}
	for q: Variant in quests:
		if q is Dictionary:
			quest_ids[str(q.get("id", ""))] = q
	for q: String in obj:
		if not quest_ids.has(q):
			c.fail("objective." + q, "unknown quest")
		for step: String in obj[q]:
			if not loc_ids.has(str(obj[q][step])):
				c.fail("objective.%s.%s" % [q, step], "unknown location %s" % obj[q][step])
	return c.errors


## encounters.water (drowned prompt §3): the zone maps, multipliers, shares, pools, the bridge
## ambush, the beat, the lurk signs and the battle arena variant.
static func _check_water(c: DataCheck, w: Dictionary, enemies: Dictionary) -> void:
	var f: String = "encounters.water"
	c.res_file(c.str_of(w, "nearWater", f), f + ".nearWater")
	c.res_file(c.str_of(w, "nearWaterKind", f), f + ".nearWaterKind")
	var kinds: Array = c.arr(w.get("kinds"), f + ".kinds")
	if kinds.size() != 4 or str(kinds[1]) != "lake" or str(kinds[2]) != "river" or str(kinds[3]) != "marsh":
		c.fail(f + ".kinds", "expected [\"\", \"lake\", \"river\", \"marsh\"] (near_water_kind.png values 0..3)")
	for k: String in ["nearWaterCells", "chanceMult", "nightMult", "minDangerNearWaterAtNight"]:
		if c.num(w, k, f) < 0.0:
			c.fail(f + "." + k, "must not be negative")
	var share: Dictionary = c.dict(w.get("drownedShare"), f + ".drownedShare")
	for k: String in ["lake", "river", "marsh"]:
		var v: float = c.num(share, k, f + ".drownedShare")
		if v < 0.0 or v > 1.0:
			c.fail(f + ".drownedShare." + k, "must be 0..1")
	var per: Dictionary = c.dict(c.dict(w.get("bridgeAmbush"), f + ".bridgeAmbush").get("perCrossing"), f + ".bridgeAmbush.perCrossing")
	for k: String in ["day", "night"]:
		var v2: float = c.num(per, k, f + ".bridgeAmbush.perCrossing")
		if v2 < 0.0 or v2 > 1.0:
			c.fail(f + ".bridgeAmbush.perCrossing." + k, "must be 0..1")
	var pools: Dictionary = c.dict(w.get("pools"), f + ".pools")
	for dg: String in ["1", "2", "3"]:
		var forms: Array = c.arr(pools.get(dg), f + ".pools." + dg)
		if forms.is_empty():
			c.fail(f + ".pools." + dg, "empty")
		for form: Variant in forms:
			if not (form is Array) or (form as Array).is_empty() or (form as Array).size() > 4:
				c.fail(f + ".pools." + dg, "a formation is a list of 1–4 enemy ids")
				continue
			for en: Variant in form:
				if not enemies.has(str(en)):
					c.fail(f + ".pools." + dg, "unknown enemy %s" % en)
	if c.arr(c.dict(w.get("intro"), f + ".intro").get("lines"), f + ".intro.lines").is_empty():
		c.fail(f + ".intro.lines", "empty")
	var lurk: Dictionary = c.dict(w.get("lurk"), f + ".lurk")
	c.vec(lurk.get("rippleEverySeconds"), 2, f + ".lurk.rippleEverySeconds")
	c.num(lurk, "radius", f + ".lurk")
	c.num(lurk, "rippleLifeS", f + ".lurk")
	c.num(lurk, "handLifeS", f + ".lurk")
	var hand: float = c.num(lurk, "handChance", f + ".lurk")
	if hand < 0.0 or hand > 1.0:
		c.fail(f + ".lurk.handChance", "a chance, 0..1")
	var beat: Dictionary = c.dict(w.get("beat"), f + ".beat")
	c.num(beat, "seconds", f + ".beat")
	c.num(beat, "searchCells", f + ".beat")
	c.vec(beat.get("hands"), 2, f + ".beat.hands")
	c.vec(beat.get("splash"), 2, f + ".beat.splash")
	var arena: Dictionary = c.dict(w.get("arena"), f + ".arena")
	if not BattleData.ARENAS.has(str(arena.get("use", ""))):
		c.fail(f + ".arena.use", "unknown arena " + str(arena.get("use", "")))
	c.str_of(arena, "variant", f + ".arena")
	if not Color.html_is_valid(str(arena.get("fogColor", ""))):
		c.fail(f + ".arena.fogColor", "not a colour")
