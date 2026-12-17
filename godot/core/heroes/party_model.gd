class_name PartyModel
extends RefCounted
## What the Party screen and the level-up panel show, as plain data. Every number comes
## from the battle's own derivation: a BattleState built from the party (add_hero:
## Progression stats by level, equipment once, milestone skills; current_faith and
## faith_parts), so the screen can never disagree with a fight.

const ATTRS: Array[String] = ["hp", "strength", "defense", "speed", "faith"]


## A battle with no enemies holding the whole party as it stands now (current HP,
## equipment, Corruption, milestones); outside a fight every ally counts as standing.
static func preview_state(party: Dictionary) -> BattleState:
	var s := BattleState.new(BattleRules.from_data(), Data.skills(), Data.enemies(), Data.items())
	for id: String in party:
		s.add_hero(id, "", Data.hero(id).get("stats", {}), party[id])
	return s


static func hero(hero_id: String, party: Dictionary = GameState.party) -> Dictionary:
	var s: BattleState = preview_state(party)
	var c: Combatant = s.get_c(hero_id)
	var prog: Progression = s.progression
	var e: Dictionary = party[hero_id]
	var def: Dictionary = Data.hero(hero_id)
	var r: Dictionary = def.get("stats", {})
	var level: int = c.level
	var f_eff: int = s.current_faith(c)
	var m: Dictionary = {
		"id": hero_id,
		"name": str(def.get("name", hero_id)),
		"class": str(def.get("class", "")),
		"level": level,
		"at_max": level >= prog.max_level(),
		"xp": int(e.get("xp", 0)),
		"next": prog.xp_to_next(level),
		"hp": c.hp,
		"max_hp": c.max_hp,
		"attack": c.attack,
		"defense": c.defense,
		"speed": int(c.speed),
		"faith": f_eff,
		"ratings": r.duplicate(),
	}
	m["xp_fraction"] = 1.0 if m["at_max"] else float(m["xp"]) / float(maxi(1, int(m["next"])))
	m["rows"] = [
		{"attr": "hp", "rating": int(r.get("hp", 0)), "value": Data.text("party.val.hp") % [c.hp, c.max_hp]},
		{"attr": "strength", "rating": int(r.get("strength", 0)), "value": Data.text("party.val.attack") % c.attack},
		{"attr": "defense", "rating": int(r.get("defense", 0)), "value": Data.text("party.val.defense") % c.defense},
		{"attr": "speed", "rating": int(r.get("speed", 0)), "value": Data.text("party.val.speed") % int(c.speed)},
		{"attr": "faith", "rating": int(r.get("faith", 0)), "value": Data.text("party.val.faith") % f_eff},
	]
	m["faith_block"] = _faith(s, c, f_eff, e.get("equipment", []))
	m["passives"] = _passives(def)
	m["skills"] = _skills(s, c)
	m["milestones"] = _milestones(prog, hero_id, e.get("milestones_granted", []))
	m["equipment"] = _equipment(s, c, prog, e)
	return m


# --- Faith ---------------------------------------------------------------------------

static func _faith(s: BattleState, c: Combatant, f_eff: int, eq: Array) -> Dictionary:
	var rules: BattleRules = s.rules
	var parts: Array[Dictionary] = []
	var relic_names: Array[String] = []
	for it: Dictionary in _equipped(eq):
		if int(it.get("faith", 0)) != 0 or int(it.get("faithWhileWorn", 0)) != 0:
			relic_names.append(str(it.get("name", it.get("id", ""))))
	for p: Dictionary in s.faith_parts(c):
		var src: String = str(p["source"])
		var label: String = Data.text("party.faith.part." + src)
		if src == "relics" and not relic_names.is_empty():
			label += " (%s)" % ", ".join(relic_names)
		if src == "corruption":
			label += " (%s)" % str(rules.corruption_band(c.corruption).get("name", ""))
		parts.append({"source": src, "label": label, "amount": int(p["amount"])})
	var band: Dictionary = rules.corruption_band(c.corruption)
	var resist: float = rules.magic_resist(f_eff)
	return {
		"base": c.faith_base,
		"effective": f_eff,
		"tier": tier_name(f_eff),
		"magic_resist": resist,
		"parts": parts,
		"corruption": c.corruption,
		"band": str(band.get("name", "")),
		"band_penalty": -rules.corruption_faith_penalty(c.corruption),
	}


static func tier_name(f: int) -> String:
	for t: Array in Data.faith().get("tiers", []):
		if f >= int(t[0]) and f <= int(t[1]):
			return str(t[2])
	return ""


# --- abilities -----------------------------------------------------------------------

static func _passives(def: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Variant in def.get("passives", []):
		var text: String = str(p)
		var cut: int = text.find(":")
		out.append({"name": text.substr(0, cut).capitalize() if cut > 0 else "", "text": text.substr(cut + 1).strip_edges() if cut > 0 else text})
	return out


static func _skills(s: BattleState, c: Combatant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sk: Dictionary in c.skills:
		var id: String = str(sk.get("id", ""))
		if id == "attack" or id == "guard":
			continue
		var cost: String = ""
		for k: String in sk.get("cost", {}):
			var res: String = "devotion" if k == "devotionPerTurn" else k
			cost = "%d %s" % [int(sk["cost"][k]), Data.text("battle.res." + res)] + (" / turn" if k == "devotionPerTurn" else "")
		var locked: String = str(sk.get("lockedUntil", ""))
		out.append({"id": id, "name": str(sk.get("name", id)), "cost": cost,
			"power": float(sk.get("power", 0.0)), "locked": not locked.is_empty() and not s.unlocked.has(locked)})
	return out


## Every milestone level with its kind, whether this hero has it, and its rewards as text.
static func _milestones(prog: Progression, hero_id: String, granted: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lvl: int in prog.milestone_levels():
		var lines: Array[String] = []
		for r: Dictionary in prog.rewards(hero_id, lvl):
			lines.append(reward_text(prog.describe(hero_id, r)))
		var todo: bool = prog.is_todo(hero_id, lvl)
		out.append({"level": lvl, "kind": Data.text("party.ms.kind." + prog.milestone_kind(lvl)),
			"granted": granted.has(lvl), "lines": lines, "todo": todo, "note": prog.todo_note(hero_id, lvl)})
	return out


static func reward_text(d: Dictionary) -> String:
	match str(d.get("type", "")):
		"skill_power":
			return Data.text("party.reward.skill_power") % [d["name"], _num(d["before"]), _num(d["after"])]
		"skill_cost":
			return Data.text("party.reward.skill_cost") % [d["name"], d["before"], d["after"], Data.text("battle.res." + str(d["resource"]))]
		"unlock_skill":
			return Data.text("party.reward.unlock_skill") % d["name"]
		"passive_cap":
			return Data.text("party.reward.passive_cap") % [d["name"], d["value"]]
	return str(d.get("name", ""))


static func _num(v: Variant) -> String:
	return String.num(snappedf(float(v), 0.01))


# --- equipment -----------------------------------------------------------------------

static func _equipped(eq: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for group: String in ["relics", "forbidden"]:
		for it: Dictionary in Data.items().get(group, []):
			if eq.has(it.get("id", "")):
				var copy: Dictionary = it.duplicate()
				copy["group"] = group
				out.append(copy)
	return out


## The relics and forbidden items worn (items.json has no weapon or armour slots), each
## with its bonuses, and what they change: battle values without them → with them.
static func _equipment(s: BattleState, c: Combatant, prog: Progression, e: Dictionary) -> Dictionary:
	var items: Array[Dictionary] = []
	for it: Dictionary in _equipped(e.get("equipment", [])):
		var bits: Array[String] = []
		if int(it.get("faith", 0)) != 0:
			bits.append(Data.text("party.eq.faith") % int(it["faith"]))
		if int(it.get("faithWhileWorn", 0)) != 0:
			bits.append(Data.text("party.eq.faith") % int(it["faithWhileWorn"]))
		if int(it.get("defense", 0)) != 0:
			bits.append(Data.text("party.eq.defense") % int(it["defense"]))
		if int(it.get("strength", 0)) != 0:
			bits.append(Data.text("party.eq.strength") % [int(it["strength"]), 4 * int(it["strength"])])
		for im: Variant in it.get("immune", []):
			bits.append(Data.text("party.eq.immune") % str(im).replace("_", " ").capitalize())
		if int(it.get("startDevotion", 0)) != 0:
			bits.append(Data.text("party.eq.startDevotion") % int(it["startDevotion"]))
		for k: String in ["corruptionPerBattle", "corruptionPerUse"]:
			if int(it.get(k, 0)) != 0:
				bits.append(Data.text("party.eq.corruption") % [int(it[k]), "per battle" if k == "corruptionPerBattle" else "per use"])
		items.append({"name": str(it.get("name", it.get("id", ""))), "group": Data.text("party.eq." + str(it["group"])), "bonuses": bits})
	# Without equipment: the same derivation with an empty equipment list.
	var bare: Dictionary = e.duplicate(true)
	bare["equipment"] = []
	var b: Combatant = BattleState.new(s.rules, s.skills_doc, s.enemies_doc, s.items_doc).add_hero(c.id, "", Data.hero(c.id).get("stats", {}), bare)
	var changes: Array[String] = []
	if b.attack != c.attack:
		changes.append("Attack %d → %d" % [b.attack, c.attack])
	if b.defense != c.defense:
		changes.append("Defense %d → %d" % [b.defense, c.defense])
	if c.relic_faith != 0:
		changes.append("Faith %+d" % c.relic_faith)
	return {"items": items, "changes": changes}


# --- level-up panel ----------------------------------------------------------------------

## One card per hero who levelled: {name, from, to, gains, rewards [text], xp, next};
## the others as {name, xp}.
static func level_up_cards(results: Array, prog: Progression) -> Dictionary:
	var cards: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	for res: Dictionary in results:
		var id: String = str(res["hero"])
		var name: String = str(Data.hero(id).get("name", id))
		if int(res["to"]) <= int(res["from"]):
			others.append({"name": name, "xp": int(res["xp"])})
			continue
		var lines: Array[String] = []
		for lvl: int in res["milestones"]:
			for r: Dictionary in prog.rewards(id, lvl):
				lines.append(reward_text(prog.describe(id, r)))
		cards.append({"id": id, "name": name, "from": int(res["from"]), "to": int(res["to"]), "gains": res["gains"],
			"rewards": lines, "xp": int(res["into"]), "next": int(res["next"]), "at_max": int(res["next"]) == 0})
	return {"cards": cards, "others": others}
