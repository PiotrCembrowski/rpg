class_name HumanData
extends RefCounted
## Validation of the bandits' and hooligans' data (humans prompt §1, §3–§5): the enemy fields
## they introduced (passives, wind-ups, Reload, Another Round, statusChance, prefersRow, the
## townsfolk and bandit tags), Lord's Command, the bleeding status, world2.json
## encounters.bandits and town_hooligans.json.

const PASSIVES: Array[String] = ["gang_up", "lose_heart", "stagger"]
const ROWS: Array[String] = ["", "front", "back"]
const HUMAN_TAGS: Array[String] = ["townsfolk", "bandit"]
## Enemy slots in a battle (formation.json): a group can be no bigger.
const MAX_GROUP: int = 4


static func validate_doc(data: Node) -> PackedStringArray:
	var out := PackedStringArray()
	out.append_array(validate_enemies(data.doc("enemies"), data.path_of("enemies")))
	out.append_array(validate_skills(data.doc("skills"), data.path_of("skills"), data.doc("balance")))
	out.append_array(validate_bandits(data.doc("world2"), data.path_of("world2"), data.doc("enemies")))
	out.append_array(validate_town(data.doc("town_hooligans"), data.path_of("town_hooligans"), data.doc("enemies")))
	return out


static func validate_enemies(d: Dictionary, path: String) -> PackedStringArray:
	var c := DataCheck.new(path)
	for id: String in d:
		if not (d[id] is Dictionary):
			continue
		var e: Dictionary = d[id]
		if not ROWS.has(str(e.get("prefersRow", ""))):
			c.fail(id + ".prefersRow", "front or back")
		var tags: Array = e.get("tags", [])
		for t: String in HUMAN_TAGS:
			if tags.has(t) and not tags.has("human"):
				c.fail(id + ".tags", "'%s' is a human tag: add 'human'" % t)
		for i: int in c.arr(e.get("passives", []), id + ".passives").size():
			var pf: String = "%s.passives[%d]" % [id, i]
			var p: Dictionary = c.dict(e["passives"][i], pf)
			var pid: String = c.str_of(p, "id", pf)
			match pid:
				"gang_up":
					if c.num(p, "bonusPct", pf) <= 0.0:
						c.fail(pf + ".bonusPct", "> 0")
				"lose_heart":
					_chance(c, p, "fleeChancePerTurn", pf)
					if not tags.has("townsfolk"):
						c.fail(pf, "Lose Heart counts townsfolk: tag the enemy 'townsfolk'")
				"stagger":
					_chance(c, p, "chance", pf)
				_:
					c.fail(pf + ".id", "unknown passive '%s' (expected one of %s)" % [pid, ", ".join(PASSIVES)])
		var ids: Dictionary = {}
		for a: Variant in e.get("actions", []):
			if a is Dictionary:
				ids[str(a.get("id", ""))] = a
		for i: int in e.get("actions", []).size():
			var a: Variant = e["actions"][i]
			if not (a is Dictionary):
				continue
			var af: String = "%s.actions[%d]" % [id, i]
			if a.has("windup"):
				if c.num(a, "windup", af) != 1.0:
					c.fail(af + ".windup", "only a one-turn wind-up is implemented")
				for b: Variant in c.arr(a.get("breakWith", []), af + ".breakWith"):
					if not ThiefData.BREAK_WITH.has(str(b)):
						c.fail(af + ".breakWith", "unknown '%s'" % str(b))
			elif a.has("breakWith") or a.has("tell") or a.has("lockTargetOnWindup"):
				c.fail(af, "breakWith, tell and lockTargetOnWindup need a windup")
			if bool(a.get("thenReload", false)) and not bool(ids.get("reload", {}).get("auto", false)):
				c.fail(af + ".thenReload", "%s has no auto action 'reload'" % id)
			if a.has("statusChance"):
				_chance(c, a, "statusChance", af)
				if not a.has("status"):
					c.fail(af + ".statusChance", "no status")
			if a.has("healPctMaxHp"):
				_chance(c, a, "healPctMaxHp", af)
				if a.has("nextHitBonusPct") and c.num(a, "nextHitBonusPct", af) <= 0.0:
					c.fail(af + ".nextHitBonusPct", "> 0")
			if a.has("onlyBelowHpPct"):
				_chance(c, a, "onlyBelowHpPct", af)
			if bool(a.get("breaksGuard", false)) and not a.has("power"):
				c.fail(af + ".breaksGuard", "only a blow can break Guard")
	return c.errors


## Lord's Command (and any skill shown by tag) and the bleeding status it lives with.
static func validate_skills(d: Dictionary, path: String, balance: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	for h: String in d:
		if not (d[h] is Array):
			continue
		for i: int in d[h].size():
			var s: Variant = d[h][i]
			if not (s is Dictionary):
				continue
			var f: String = "%s[%d]" % [h, i]
			if s.has("showWhenTagPresent"):
				c.str_of(s, "showWhenTagPresent", f)
			if str(s.get("id", "")) == BattleState.LORDS_COMMAND:
				if h != "aldric":
					c.fail(f, "Lord's Command is Aldric's")
				if str(s.get("target", "")) != "all_enemies":
					c.fail(f + ".target", "all_enemies")
				if c.arr(s.get("onlyTags"), f + ".onlyTags").is_empty():
					c.fail(f + ".onlyTags", "at least one tag")
				_chance(c, s, "sendHomeAtOrBelowHpPct", f)
				c.str_of(s, "line", f)
	var bl: Dictionary = balance.get("statuses", {}).get("bleeding", {})
	var b := DataCheck.new(Data.path_of("balance") if Engine.get_main_loop() != null else "balance.json")
	if not bl.is_empty():
		_chance(b, bl, "dotPctMaxHp", "statuses.bleeding")
		if b.num(bl, "turns", "statuses.bleeding") < 1:
			b.fail("statuses.bleeding.turns", "at least 1")
	var out := c.errors
	out.append_array(b.errors)
	return out


## world2.json encounters.bandits.
static func validate_bandits(w: Dictionary, path: String, enemies: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	var b: Dictionary = w.get("encounters", {}).get("bandits", {})
	if b.is_empty():
		return c.errors
	var f: String = "encounters.bandits"
	for t: Variant in c.arr(b.get("roadTerrains"), f + ".roadTerrains"):
		if World2Rules.code_of(str(t)) < 0:
			c.fail(f + ".roadTerrains", "unknown terrain '%s'" % str(t))
	var sh: Dictionary = c.dict(b.get("share"), f + ".share")
	for k: String in sh:
		if not TimeOfDay.ORDER.has(k):
			c.fail(f + ".share." + k, "unknown time of day")
		_chance(c, sh, k, f + ".share", true)
	for k: String in TimeOfDay.ORDER:
		if not sh.has(k):
			c.fail(f + ".share", "no share for '%s'" % k)
	var regions: Dictionary = {}
	for r: Variant in w.get("regions", []):
		if r is Dictionary:
			regions[str(r.get("id", ""))] = true
	for r: Variant in c.arr(b.get("noRegions"), f + ".noRegions"):
		if not regions.has(str(r)):
			c.fail(f + ".noRegions", "unknown region '%s'" % str(r))
	_pools(c, c.dict(b.get("pools"), f + ".pools"), f + ".pools", enemies)
	var intro: Array = c.arr(b.get("intro"), f + ".intro")
	if intro.is_empty():
		c.fail(f + ".intro", "at least one line")
	var ar: Dictionary = c.dict(b.get("arena"), f + ".arena")
	c.str_of(ar, "id", f + ".arena")
	if not BattleData.ARENAS.has(c.str_of(ar, "fallback", f + ".arena")):
		c.fail(f + ".arena.fallback", "unknown arena")
	return c.errors


## town_hooligans.json.
static func validate_town(d: Dictionary, path: String, enemies: Dictionary) -> PackedStringArray:
	var c := DataCheck.new(path)
	if d.is_empty():
		c.fail("", "empty or missing")
		return c.errors
	var scene_id: String = c.str_of(d, "scene", "")
	var scene: Dictionary = Data.scene_json(scene_id) if not scene_id.is_empty() else {}
	if scene.is_empty():
		c.fail("scene", "unknown scene '%s'" % scene_id)
	if not scene.get("spawn", {}).has(c.str_of(d, "anchor", "")):
		c.fail("anchor", "no spawn '%s' in %s" % [str(d.get("anchor", "")), scene_id])
	var ap: Dictionary = c.dict(d.get("appears"), "appears")
	for t: Variant in c.arr(ap.get("timeOfDay"), "appears.timeOfDay"):
		if not TimeOfDay.ORDER.has(str(t)):
			c.fail("appears.timeOfDay", "unknown time of day '%s'" % str(t))
	if c.num(ap, "fromNight", "appears") < 1:
		c.fail("appears.fromNight", "nights are 1, 2, 3 …")
	if c.str_of(ap, "afterFlag", "appears").begins_with("<"):
		c.fail("appears.afterFlag", "still the handoff placeholder")
	c.str_of(ap, "notWhileFlag", "appears")
	var sprites: Dictionary = c.dict(d.get("sprites"), "sprites")
	for k: String in sprites:
		c.res_file(str(sprites[k]), "sprites." + k)
		if not enemies.has(k):
			c.fail("sprites." + k, "not an enemies.json id")
	var offs: Array = c.arr(d.get("standOffsets"), "standOffsets")
	for i: int in offs.size():
		c.vec(offs[i], 2, "standOffsets[%d]" % i)
	var g: Dictionary = c.dict(d.get("gangByNight"), "gangByNight")
	if g.is_empty():
		c.fail("gangByNight", "no nights")
	for k: String in g:
		var gf: String = "gangByNight." + k
		var lists: Array = []
		if k.ends_with("+") and k.trim_suffix("+").is_valid_int():
			for opt: Variant in c.arr(g[k], gf):
				lists.append(opt)
		elif k.is_valid_int():
			lists.append(g[k])
		else:
			c.fail(gf, "night keys are 2, 3 … or N+")
		for gang: Variant in lists:
			var m: Array = c.arr(gang, gf)
			if m.is_empty() or m.size() > mini(offs.size(), MAX_GROUP):
				c.fail(gf, "a gang of 1..%d (standOffsets and enemy slots)" % mini(offs.size(), MAX_GROUP))
			for id: Variant in m:
				if not enemies.has(str(id)):
					c.fail(gf, "unknown enemy '%s'" % str(id))
				elif not sprites.has(str(id)):
					c.fail(gf, "no town sprite for '%s'" % str(id))
				elif not (enemies[str(id)].get("tags", []) as Array).has("townsfolk"):
					c.fail(gf, "'%s' is not townsfolk" % str(id))
	var r: Dictionary = c.dict(d.get("radii"), "radii")
	var warn: float = c.num(r, "warnUnits", "radii")
	var charge: float = c.num(r, "chargeUnits", "radii")
	c.num(r, "talkUnits", "radii")
	if charge >= warn:
		c.fail("radii.chargeUnits", "must be inside warnUnits")
	c.num(d, "chargeIfRunningWithin", "")
	if c.num(d, "chargeSpeedMult", "") >= BakedRules.RUN_FACTOR:
		c.fail("chargeSpeedMult", "must stay below Aldric's run")
	c.num(d, "barkEverySec", "")
	if c.arr(d.get("barks"), "barks").is_empty():
		c.fail("barks", "at least one")
	var idle: Dictionary = c.dict(d.get("idle"), "idle")
	c.vec(idle.get("bobSecRange"), 2, "idle.bobSecRange")
	c.vec(idle.get("clubRaiseEverySec"), 2, "idle.clubRaiseEverySec")
	c.num(idle, "clubRaiseSec", "idle")
	c.str_of(d, "banner", "")
	var talk: Dictionary = c.dict(d.get("talk"), "talk")
	c.str_of(talk, "recognise", "talk")
	c.str_of(talk, "sentHomeLine", "talk")
	var results: Dictionary = {}
	for i: int in c.arr(talk.get("choices"), "talk.choices").size():
		var ch: Dictionary = c.dict(talk["choices"][i], "talk.choices[%d]" % i)
		c.str_of(ch, "text", "talk.choices[%d]" % i)
		var res: String = c.str_of(ch, "result", "talk.choices[%d]" % i)
		if res not in ["sent_home", "fight"]:
			c.fail("talk.choices[%d].result" % i, "sent_home or fight")
		results[res] = true
		if ch.has("unlessMember"):
			c.str_of(ch, "refuseLine", "talk.choices[%d]" % i)
	if not (results.has("sent_home") and results.has("fight")):
		c.fail("talk.choices", "needs a sent_home and a fight choice")
	var ar: Dictionary = c.dict(d.get("arena"), "arena")
	c.str_of(ar, "id", "arena")
	if not BattleData.ARENAS.has(c.str_of(ar, "fallback", "arena")):
		c.fail("arena.fallback", "unknown arena")
	return c.errors


static func _pools(c: DataCheck, pools: Dictionary, f: String, enemies: Dictionary) -> void:
	for k: String in ["1", "2", "3"]:
		if not pools.has(k):
			c.fail(f, "no pool for danger " + k)
	for k: String in pools:
		for form: Variant in c.arr(pools[k], f + "." + k):
			var m: Array = c.arr(form, f + "." + k)
			if m.is_empty() or m.size() > MAX_GROUP:
				c.fail(f + "." + k, "a group of 1..%d" % MAX_GROUP)
			for id: Variant in m:
				if not enemies.has(str(id)):
					c.fail(f + "." + k, "unknown enemy '%s'" % str(id))


static func _chance(c: DataCheck, d: Dictionary, k: String, f: String, zero_ok: bool = false) -> void:
	var v: float = c.num(d, k, f)
	if v < 0.0 or v > 1.0 or (v == 0.0 and not zero_ok):
		c.fail(f + "." + k, "must be in %s1" % ("0.." if zero_ok else "(0, "))
