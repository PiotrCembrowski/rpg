class_name Progression
extends RefCounted
## Levelling (balance.json → leveling, classGrowth, milestones, milestoneRewards).
## Pure: no nodes. A party entry stores only `level`, `xp` (EXP into the current level)
## and `milestones_granted`; every stat is derived from ratings + level each time, so
## loading a save can never apply growth twice.

const STATS: Array[String] = ["hp", "attack", "defense"]
const REWARD_TYPES: Array[String] = ["skill_power", "skill_cost", "unlock_skill", "passive_cap"]

var balance: Dictionary
var heroes_doc: Dictionary
var skills_doc: Dictionary
var faith_doc: Dictionary
var rules: BattleRules


func _init(balance_doc: Dictionary = {}, heroes: Dictionary = {}, skills: Dictionary = {}, faith: Dictionary = {}) -> void:
	balance = balance_doc
	heroes_doc = heroes
	skills_doc = skills
	faith_doc = faith
	rules = BattleRules.new(balance_doc, faith)


static func from_data() -> Progression:
	return Progression.new(Data.balance(), Data.doc("heroes"), Data.skills(), Data.faith())


# --- the curve ---------------------------------------------------------------------

func cfg() -> Dictionary:
	return balance.get("leveling", {})


func start_level() -> int:
	return int(cfg().get("startingLevel", 1))


func max_level() -> int:
	return int(cfg().get("maxLevel", 1))


## EXP needed to go from `level` to level + 1: base + increment·(level − 1); 0 at the cap.
func xp_to_next(level: int) -> int:
	if level >= max_level():
		return 0
	var x: Dictionary = cfg().get("xpPerLevel", {})
	return int(x.get("base", 0)) + int(x.get("increment", 0)) * (level - 1)


## Total EXP from level 1 to `level` (an arithmetic series): 0, 45, 105, … 1995 at 15.
func total_xp_to(level: int) -> int:
	var n: int = 0
	for l: int in range(start_level(), mini(level, max_level())):
		n += xp_to_next(l)
	return n


# --- classes and growth -------------------------------------------------------------

func hero_entry(hero_id: String) -> Dictionary:
	for h: Dictionary in heroes_doc.get("heroes", []):
		if str(h.get("id", "")) == hero_id:
			return h
	return {}


## The growth key of a hero: heroes.json "class", lower-cased ("Warrior" → "warrior").
func class_of(hero_id: String) -> String:
	return str(hero_entry(hero_id).get("class", "")).to_lower()


func growth(hero_id: String) -> Dictionary:
	return balance.get("classGrowth", {}).get(class_of(hero_id), {})


func ratings(hero_id: String) -> Dictionary:
	return hero_entry(hero_id).get("stats", {})


## Battle values before equipment: heroScaling at level 1, plus N·growth with N = level − 1.
## Speed and Faith are the ratings at every level.
func base_stats(hero_id: String, level: int, hero_ratings: Dictionary = {}) -> Dictionary:
	var st: Dictionary = rules.hero_stats(hero_ratings if not hero_ratings.is_empty() else ratings(hero_id))
	var n: int = clampi(level, start_level(), max_level()) - start_level()
	var g: Dictionary = growth(hero_id)
	for k: String in STATS:
		st[k] = int(st[k]) + n * int(g.get(k, 0))
	return st


func max_hp(hero_id: String, level: int) -> int:
	return int(base_stats(hero_id, level)["hp"])


# --- EXP ---------------------------------------------------------------------------

## Adds EXP to a party entry ({level, xp, milestones_granted, hp}) and levels it up,
## carrying the overflow (one battle can give several levels). At the cap EXP stops.
## Full HP uses the party sentinel after all levels and milestones. `down` (knocked
## out in the battle) keeps HP where it is. Returns what happened, for the level-up panel:
## {hero, xp, from, to, gains {hp, attack, defense}, milestones [levels], next, into}.
func add_xp(hero_id: String, entry: Dictionary, amount: int, down: bool = false) -> Dictionary:
	var from: int = int(entry.get("level", start_level()))
	var level: int = from
	var xp: int = int(entry.get("xp", 0))
	var gained: int = 0
	if level < max_level() and amount > 0:
		gained = amount
		xp += amount
		while level < max_level() and xp >= xp_to_next(level):
			xp -= xp_to_next(level)
			level += 1
		if level >= max_level():
			xp = 0  # the bar reads MAX; overflow past the cap is dropped
	var before: Dictionary = base_stats(hero_id, from)
	var after: Dictionary = base_stats(hero_id, level)
	var gains: Dictionary = {}
	for k: String in STATS:
		gains[k] = int(after[k]) - int(before[k])
	var granted: Array = entry.get("milestones_granted", []).duplicate()
	var new_ms: Array[int] = []
	for m: int in milestone_levels():
		if m > from and m <= level and not granted.has(m):
			granted.append(m)
			new_ms.append(m)
	entry["level"] = level
	entry["xp"] = xp
	entry["milestones_granted"] = granted
	var hp: int = int(entry.get("hp", -1))
	var restored := level > from and not down and hp != 0
	if restored:
		entry.hp = -1
		entry.erase("walk_distance")
	return {"restored": restored, "hero": hero_id, "xp": gained, "from": from, "to": level, "gains": gains,
		"milestones": new_ms, "into": xp, "next": xp_to_next(level)}


## After a victory: the full battle EXP to every hero in the party, knocked-out ones too
## (balance.json leveling.includeKnockedOutHeroes). `down` lists the heroes at 0 HP.
func award_victory(party: Dictionary, battle_xp: int, down: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not bool(cfg().get("enabled", true)):
		return out
	for id: String in party:
		if down.has(id) and not bool(cfg().get("includeKnockedOutHeroes", true)):
			continue
		out.append(add_xp(id, party[id], battle_xp, down.has(id)))
	return out


static func anyone_levelled(results: Array) -> bool:
	for r: Dictionary in results:
		if int(r["to"]) > int(r["from"]):
			return true
	return false


# --- milestones ----------------------------------------------------------------------

func milestone_levels() -> Array[int]:
	var out: Array[int] = []
	for k: String in balance.get("milestones", {}):
		out.append(int(k))
	out.sort()
	return out


func milestone_kind(level: int) -> String:
	return str(balance.get("milestones", {}).get(str(level), ""))


## The reward list for a hero at a milestone; [] for a level still marked todo.
func rewards(hero_id: String, level: int) -> Array:
	var r: Variant = balance.get("milestoneRewards", {}).get(hero_id, {}).get(str(level), [])
	return r if r is Array else []


func is_todo(hero_id: String, level: int) -> bool:
	var r: Variant = balance.get("milestoneRewards", {}).get(hero_id, {}).get(str(level), {})
	return r is Dictionary and str(r.get("todo", "")) != ""


func todo_note(hero_id: String, level: int) -> String:
	var r: Variant = balance.get("milestoneRewards", {}).get(hero_id, {}).get(str(level), {})
	return str(r.get("note", "")) if r is Dictionary else ""


## The hero's skills with every granted milestone applied: deep copies of skills.json.
func skills_for(hero_id: String, granted: Array) -> Array:
	var out: Array = []
	for s: Dictionary in skills_doc.get(hero_id, []):
		out.append(s.duplicate(true))
	for m: Variant in granted:
		for r: Dictionary in rewards(hero_id, int(m)):
			var sk: Dictionary = _find(out, str(r.get("skill", "")))
			match str(r.get("type", "")):
				"skill_power":
					if sk.has("power"):
						sk["power"] = snappedf(float(sk["power"]) + float(r["value"]), 0.001)
				"skill_cost":
					var cost: Dictionary = sk.get("cost", {})
					for k: String in cost:
						cost[k] = maxi(0, int(cost[k]) + int(r["value"]))
				"unlock_skill":
					sk.erase("lockedUntil")
	return out


## The sum of passive_cap rewards granted for a passive (Kinship's cap).
func passive_cap_bonus(hero_id: String, passive_id: String, granted: Array) -> int:
	var n: int = 0
	for m: Variant in granted:
		for r: Dictionary in rewards(hero_id, int(m)):
			if str(r.get("type", "")) == "passive_cap" and str(r.get("passive", "")) == passive_id:
				n += int(r.get("value", 0))
	return n


static func _find(list: Array, id: String) -> Dictionary:
	for s: Dictionary in list:
		if str(s.get("id", "")) == id:
			return s
	return {}


## A reward as {skill or passive name, before, after} for the screens.
func describe(hero_id: String, r: Dictionary) -> Dictionary:
	var base: Dictionary = _find(skills_doc.get(hero_id, []), str(r.get("skill", "")))
	var name: String = str(base.get("name", r.get("skill", r.get("passive", ""))))
	match str(r.get("type", "")):
		"skill_power":
			var p: float = float(base.get("power", 0.0))
			return {"type": "skill_power", "name": name, "before": p, "after": p + float(r["value"])}
		"skill_cost":
			var cost: Dictionary = base.get("cost", {})
			for k: String in cost:
				return {"type": "skill_cost", "name": name, "resource": k, "before": int(cost[k]),
					"after": maxi(0, int(cost[k]) + int(r["value"]))}
		"passive_cap":
			return {"type": "passive_cap", "name": str(r.get("passive", "")).capitalize(), "value": int(r.get("value", 0))}
	return {"type": str(r.get("type", "")), "name": name}


# --- validation ----------------------------------------------------------------------

## DataValidators hook: the levelling blocks of balance.json.
static func validate_doc(data: Node) -> PackedStringArray:
	return validate(data.doc("balance"), data.doc("heroes"), data.doc("skills"), data.doc("faith"), data.path_of("balance"))


## Checks the levelling blocks of balance.json against heroes, skills and faith; errors name
## the file and field.
static func validate(bal: Dictionary, heroes: Dictionary, skills: Dictionary, faith: Dictionary, path: String) -> PackedStringArray:
	var c := DataCheck.new(path)
	var lv: Dictionary = c.dict(bal.get("leveling"), "leveling")
	for k: String in ["startingLevel", "maxLevel", "startingXp"]:
		if c.num(lv, k, "leveling") < 0:
			c.fail("leveling." + k, "must not be negative")
	if int(lv.get("maxLevel", 0)) < int(lv.get("startingLevel", 1)) or int(lv.get("startingLevel", 0)) < 1:
		c.fail("leveling.maxLevel", "needs 1 ≤ startingLevel ≤ maxLevel")
	var xp: Dictionary = c.dict(lv.get("xpPerLevel"), "leveling.xpPerLevel")
	for k: String in ["base", "increment"]:
		if c.num(xp, k, "leveling.xpPerLevel") < 0:
			c.fail("leveling.xpPerLevel." + k, "must not be negative")
	if int(xp.get("base", 0)) <= 0:
		c.fail("leveling.xpPerLevel.base", "must be above 0")
	var growth_doc: Dictionary = c.dict(bal.get("classGrowth"), "classGrowth")
	for h: Dictionary in heroes.get("heroes", []):
		var id: String = str(h.get("id", ""))
		var cls: String = str(h.get("class", "")).to_lower()
		if cls.is_empty():
			c.fail("classGrowth", "hero %s has no class in heroes.json" % id)
		elif not growth_doc.has(cls):
			c.fail("classGrowth." + cls, "no growth for class of hero " + id)
	for cls: String in growth_doc:
		if cls == "note":
			continue
		var g: Dictionary = c.dict(growth_doc[cls], "classGrowth." + cls)
		for k: String in STATS:
			if c.num(g, k, "classGrowth." + cls) < 0:
				c.fail("classGrowth.%s.%s" % [cls, k], "must not be negative")
	var ms: Dictionary = c.dict(bal.get("milestones"), "milestones")
	for k: String in ms:
		if not k.is_valid_int() or int(k) < 1 or int(k) > int(lv.get("maxLevel", 0)):
			c.fail("milestones." + k, "not a level between 1 and maxLevel")
	var mr: Dictionary = c.dict(bal.get("milestoneRewards"), "milestoneRewards")
	for hero_id: String in mr:
		if hero_id == "note":
			continue
		if not skills.has(hero_id):
			c.fail("milestoneRewards." + hero_id, "unknown hero")
			continue
		for lvl: String in mr[hero_id]:
			var f: String = "milestoneRewards.%s.%s" % [hero_id, lvl]
			if not ms.has(lvl):
				c.fail(f, "not a milestone level")
			var v: Variant = mr[hero_id][lvl]
			if v is Dictionary:
				if str(v.get("todo", "")).is_empty():
					c.fail(f, "expected a reward list or {todo, note}")
				continue
			for i: int in c.arr(v, f).size():
				var r: Dictionary = c.dict(v[i], "%s[%d]" % [f, i])
				var t: String = str(r.get("type", ""))
				if not REWARD_TYPES.has(t):
					c.fail("%s[%d].type" % [f, i], "unknown reward type " + t)
				elif t == "passive_cap":
					var ps: Array = faith.get("anchors", {}).get(hero_id, {}).get("passives", [])
					var ok: bool = false
					for p: Dictionary in ps:
						ok = ok or str(p.get("id", "")) == str(r.get("passive", ""))
					if not ok:
						c.fail("%s[%d].passive" % [f, i], "unknown passive %s for %s" % [r.get("passive", ""), hero_id])
					c.num(r, "value", "%s[%d]" % [f, i])
				else:
					var sk: Dictionary = _find(skills.get(hero_id, []), str(r.get("skill", "")))
					if sk.is_empty():
						c.fail("%s[%d].skill" % [f, i], "skill %s is not in skills.json for %s" % [r.get("skill", ""), hero_id])
					elif t == "skill_power" and not sk.has("power"):
						c.fail("%s[%d].skill" % [f, i], "%s has no power" % r["skill"])
					elif t == "skill_cost" and sk.get("cost", {}).is_empty():
						c.fail("%s[%d].skill" % [f, i], "%s has no cost" % r["skill"])
					if t != "unlock_skill":
						c.num(r, "value", "%s[%d]" % [f, i])
	return c.errors
