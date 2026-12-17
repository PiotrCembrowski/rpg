extends GutTest
## Levelling: EXP curve and awards, class growth, milestones, saves v1 → v2, the Faith
## status-resist direction, and the Party screen / level-up panel.

const LV1: Dictionary = {
	"aldric": [180, 42, 34], "elira": [96, 34, 13], "malachai": [110, 14, 16], "garron": [152, 38, 25],
}
const GROWTH: Dictionary = {
	"aldric": [12, 2, 1], "elira": [7, 2, 0], "malachai": [9, 1, 1], "garron": [10, 2, 1],
}

var p: Progression


func before_each() -> void:
	GameState.reset()
	p = Progression.from_data()


func after_each() -> void:
	GameState.reset()


func _entry(level: int = 1, xp: int = 0) -> Dictionary:
	return {"level": level, "xp": xp, "milestones_granted": [], "hp": -1}


func _hero(id: String, entry: Dictionary = {}) -> Combatant:
	var party: Dictionary = GameState.party.duplicate(true)
	party[id].merge(entry, true)
	return PartyModel.preview_state(party).get_c(id)


# --- EXP -------------------------------------------------------------------------------

func test_enemy_xp_values() -> void:
	assert_eq(int(Data.enemies()["skeleton"]["xp"]), 12)
	assert_eq(int(Data.enemies()["ghoul"]["xp"]), 16)
	assert_eq(int(Data.enemies()["wraith"]["xp"]), 22)


func test_thresholds_45_to_240_and_1995_in_all() -> void:
	var expect: Array[int] = []
	for l: int in range(1, 15):
		expect.append(45 + 15 * (l - 1))
	var got: Array[int] = []
	for l: int in range(1, 15):
		got.append(p.xp_to_next(l))
	assert_eq(got, expect)
	assert_eq(p.xp_to_next(1), 45)
	assert_eq(p.xp_to_next(14), 240)
	assert_eq(p.xp_to_next(15), 0, "nothing past the cap")
	assert_eq(p.total_xp_to(15), 1995)


func test_victory_gives_full_xp_to_every_hero_even_the_fallen() -> void:
	var s := BattleState.from_game({"E_front_1": "skeleton", "E_front_2": "ghoul", "E_back_1": "wraith"}, 3)
	s.fixed_variance = 1.0
	s.crits = false
	s.get_c("E_front_2").hp = 0
	s.get_c("E_back_1").hp = 0
	s.get_c("E_front_1").hp = 1
	s.get_c("elira").hp = 0  # knocked out
	s.perform(s.get_c("aldric"), "attack", ["E_front_1"])
	assert_eq(s.outcome, "win")
	assert_eq(s.xp_total, 12 + 16 + 22)
	var res: Array[Dictionary] = s.finish_victory(GameState.party, GameState.inventory)
	assert_eq(res.size(), 4)
	for r: Dictionary in res:
		assert_eq(int(r["xp"]), 50, "%s gets the full 50" % r["hero"])
		assert_eq(int(r["to"]), 2)
		assert_eq(int(GameState.party[r["hero"]]["xp"]), 5, "overflow 50 − 45 carries")
	assert_eq(int(GameState.party["elira"]["hp"]), 1, "knocked out: gets up with 1 HP, no level-up HP")


func test_defeat_and_flight_give_nothing() -> void:
	var s := BattleState.from_game({"E_front_1": "skeleton"}, 3)
	s.fixed_roll = 0.0
	s.perform(s.get_c("elira"), "flee")
	assert_eq(s.outcome, "fled")
	s.write_back(GameState.party, GameState.inventory)
	for id: String in GameState.party:
		assert_eq(int(GameState.party[id]["xp"]), 0)
		assert_eq(int(GameState.party[id]["level"]), 1)


func test_overflow_and_several_levels_from_one_battle() -> void:
	var e: Dictionary = _entry()
	var r: Dictionary = p.add_xp("aldric", e, 200)  # 45 + 60 + 75 = 180 → level 4, 20 over
	assert_eq(int(e["level"]), 4)
	assert_eq(int(e["xp"]), 20)
	assert_eq(int(r["from"]), 1)
	assert_eq(int(r["to"]), 4)
	assert_eq(r["gains"], {"hp": 36, "attack": 6, "defense": 3})
	assert_eq(r["milestones"], [3] as Array[int])


func test_level_15_stops_progression() -> void:
	var e: Dictionary = _entry(14, 230)
	var r: Dictionary = p.add_xp("garron", e, 100)
	assert_eq(int(e["level"]), 15)
	assert_eq(int(e["xp"]), 0, "the bar reads MAX")
	r = p.add_xp("garron", e, 500)
	assert_eq(int(e["level"]), 15)
	assert_eq(int(e["xp"]), 0)
	assert_eq(int(r["xp"]), 0, "no EXP is added at the cap")
	var big: Dictionary = _entry()
	p.add_xp("garron", big, 1995)
	assert_eq(int(big["level"]), 15, "1995 EXP in all reaches 15")
	var short: Dictionary = _entry()
	p.add_xp("garron", short, 1994)
	assert_eq(int(short["level"]), 14)


func test_level_up_adds_the_max_hp_gain_to_current_hp() -> void:
	var e: Dictionary = _entry()
	e["hp"] = 100
	p.add_xp("aldric", e, 45)
	assert_eq(int(e["hp"]), 112, "+12, not a full heal")
	var full: Dictionary = _entry()
	p.add_xp("aldric", full, 45)
	assert_eq(int(full["hp"]), -1, "full stays full")
	var down: Dictionary = _entry()
	down["hp"] = 1
	p.add_xp("aldric", down, 45, true)
	assert_eq(int(down["hp"]), 1, "a knocked-out hero gets nothing")


# --- stats -----------------------------------------------------------------------------

func test_level_1_equals_the_original_values() -> void:
	for id: String in LV1:
		var c: Combatant = _hero(id)
		assert_eq([c.max_hp, c.attack, c.defense], LV1[id], id)
		assert_eq(c.speed, float(Data.hero(id)["stats"]["speed"]))
		assert_eq(c.faith_base, int(Data.hero(id)["stats"]["faith"]))


func test_growth_per_class_at_2_10_15() -> void:
	for id: String in LV1:
		for level: int in [2, 10, 15]:
			var n: int = level - 1
			var c: Combatant = _hero(id, {"level": level})
			var want: Array = []
			for i: int in 3:
				want.append(int(LV1[id][i]) + n * int(GROWTH[id][i]))
			assert_eq([c.max_hp, c.attack, c.defense], want, "%s at %d" % [id, level])
			assert_eq(c.speed, float(Data.hero(id)["stats"]["speed"]), "Speed never grows")
			assert_eq(c.faith_base, int(Data.hero(id)["stats"]["faith"]), "Faith never grows")
	var a: Combatant = _hero("aldric", {"level": 10})
	assert_eq([a.max_hp, a.attack, a.defense], [288, 60, 43])


func test_equipment_applies_once_and_ratings_never_change() -> void:
	var before: Dictionary = Data.hero("aldric")["stats"].duplicate()
	var entry: Dictionary = {"level": 10, "equipment": ["witchbone_blade", "blessed_iron_medallion"]}
	var c: Combatant = _hero("aldric", entry)
	assert_eq(c.attack, 60 + 16, "+4 Strength = +16 Attack, once")
	assert_eq(c.defense, 43 + 1)
	var again: Combatant = _hero("aldric", entry)
	assert_eq([again.attack, again.defense], [c.attack, c.defense], "deriving twice changes nothing")
	assert_eq(Data.hero("aldric")["stats"], before, "ratings untouched")
	assert_false(GameState.party["aldric"].has("attack"), "no derived stat is stored")


func test_save_and_load_keep_the_same_values() -> void:
	p.add_xp("garron", GameState.party["garron"], 400)
	GameState.party["garron"]["equipment"] = ["rosary_of_the_martyrs"]
	var m1: Dictionary = PartyModel.hero("garron")
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	assert_true(GameState.from_dict(d))
	var m2: Dictionary = PartyModel.hero("garron")
	for k: String in ["level", "xp", "max_hp", "attack", "defense", "speed", "faith"]:
		assert_eq(m2[k], m1[k], k)
	assert_eq(GameState.party["garron"]["milestones_granted"], [3, 6], "400 EXP: level 6")
	assert_eq(float(p.skills_for("garron", GameState.party["garron"]["milestones_granted"])[2]["power"]), 1.5, "Reach Thrust once upgraded")


func test_v1_save_migrates() -> void:
	var d: Dictionary = GameState.to_dict()
	d["version"] = 1
	for id: String in d["party"]:
		for k: String in ["level", "milestones_granted"]:
			d["party"][id].erase(k)
		d["party"][id]["xp"] = 0
	d["party"]["aldric"]["xp"] = 200  # v1 kept every win's EXP summed
	d["party"]["aldric"]["hp"] = 150
	d["party"]["malachai"]["hp"] = 999  # above the max: clamped
	d = JSON.parse_string(JSON.stringify(d))
	assert_true(GameState.from_dict(d))
	var a: Dictionary = GameState.party["aldric"]
	assert_eq(int(a["level"]), 4)
	assert_eq(int(a["xp"]), 20)
	assert_eq(a["milestones_granted"], [3], "granted once, recorded")
	assert_eq(int(a["hp"]), 150, "current HP kept (below the new max)")
	assert_eq(int(GameState.party["malachai"]["hp"]), -1, "clamped to max (full)")
	assert_eq(int(GameState.party["elira"]["level"]), 1)
	assert_eq(GameState.party["elira"]["milestones_granted"], [])
	assert_eq(GameState.to_dict()["version"], 2)
	# Loading the migrated game again grants nothing more.
	var d2: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	assert_true(GameState.from_dict(d2))
	assert_eq(GameState.party["aldric"]["milestones_granted"], [3])
	assert_eq(int(GameState.party["aldric"]["level"]), 4)


# --- Faith -----------------------------------------------------------------------------

func test_higher_faith_resists_more() -> void:
	var r: BattleRules = BattleRules.from_data()
	var witch: float = float(Data.faith()["potency"]["witch"])
	var last: float = -1.0
	for f: int in range(0, 15):
		var res: float = r.status_resist(f, witch)
		assert_true(res >= last, "resist does not fall as Faith rises (%d)" % f)
		assert_almost_eq(r.status_land_chance(f, witch), 1.0 - res, 0.0001)
		last = res
	assert_almost_eq(r.status_resist(3, witch), 0.22, 0.0001, "the faith_system.md example")


func test_malachai_lands_fewer_curses_than_elira() -> void:
	var s := BattleState.from_game({"E_back_1": "wraith"}, 3)
	var witch: Combatant = s.get_c("E_back_1")
	var act: Dictionary = {"status": "burning", "potency": Data.faith()["potency"]["witch"], "turns": 2}
	# Elira: Faith 3 + Kinship 1 = 4 → resists 29%, lands 71%. Malachai: 10 → resists 71%, lands 29%.
	s.fixed_roll = 0.5
	var ev: Array[Dictionary] = []
	s._try_status(witch, s.get_c("elira"), act, ev)
	s._try_status(witch, s.get_c("malachai"), act, ev)
	assert_true(s.get_c("elira").has_status("burning"), "lands on Elira")
	assert_false(s.get_c("malachai").has_status("burning"), "Malachai resists")
	var land_e: float = s.rules.status_land_chance(s.current_faith(s.get_c("elira")), 7)
	var land_m: float = s.rules.status_land_chance(s.current_faith(s.get_c("malachai")), 7)
	assert_true(land_m < land_e)


func test_faith_modifier_order_and_floor() -> void:
	var s := BattleState.from_game({"E_front_1": "skeleton"}, 3)
	var a: Combatant = s.get_c("aldric")
	a.relic_faith = 2
	a.corruption = 50  # Marked: −2
	a.hp = int(a.max_hp * 0.2)  # Oathbound
	a.statuses["divine_protection"] = {"amount": 4, "turns": 3}
	var sources: Array[String] = []
	for part: Dictionary in s.faith_parts(a):
		sources.append(str(part["source"]))
	assert_eq(sources, ["base", "relics", "oathbound", "divine_protection", "corruption"] as Array[String])
	assert_eq(s.current_faith(a), 7 + 2 + 3 + 4 - 2)
	var e: Combatant = s.get_c("elira")
	e.relic_faith = -2  # Eye of the Drowned Seer
	e.corruption = 80  # Hollowing: −3
	assert_eq(s.current_faith(e), 0, "3 − 2 + 1 (Kinship) − 3 floors at 0")


func test_corruption_band_penalties() -> void:
	var r: BattleRules = BattleRules.from_data()
	assert_eq([r.corruption_faith_penalty(0), r.corruption_faith_penalty(25), r.corruption_faith_penalty(50), r.corruption_faith_penalty(75)], [0, 1, 2, 3])
	GameState.party["aldric"]["corruption"] = 60
	p.add_xp("aldric", GameState.party["aldric"], 500)
	assert_eq(int(GameState.party["aldric"]["corruption"]), 60, "levelling never lowers Corruption")
	assert_eq(_hero("aldric", GameState.party["aldric"]).faith_base, 7, "nor raises Faith")


func test_passives_and_immunities_unchanged() -> void:
	var s := BattleState.from_game({"E_front_1": "skeleton"}, 3)
	var a: Combatant = s.get_c("aldric")
	assert_false(s.immune_to(a, "domination"))
	a.hp = int(a.max_hp * 0.29)
	assert_true(s.immune_to(a, "domination"), "Oathbound")
	assert_eq(s.current_faith(a), 10)
	assert_true(s.immune_to(s.get_c("elira"), "nightmare"), "Clear Eyes")
	assert_eq(s.current_faith(s.get_c("elira")), 3 + 1, "Kinship at its starting cap")
	assert_true(s.rules.passive("garron", "unwavering").get("faithCannotBeLowered", false), "Unwavering data")
	assert_eq(int(s.rules.passive("malachai", "doubt").get("noDevotionBelowFaith", 0)), 5, "Doubt data")
	var r: BattleRules = BattleRules.from_data()
	assert_eq(r.magic_damage(100, 3), 80, "magic damage examples still hold")


# --- milestones ------------------------------------------------------------------------

func test_level_3_is_granted_once() -> void:
	var e: Dictionary = _entry()
	p.add_xp("aldric", e, 105)  # exactly level 3
	assert_eq(e["milestones_granted"], [3])
	var r: Dictionary = p.add_xp("aldric", e, 30)
	assert_eq(e["milestones_granted"], [3])
	assert_eq(r["milestones"], [] as Array[int])
	assert_almost_eq(float(Progression._find(p.skills_for("aldric", e["milestones_granted"]), "oath_strike")["power"]), 1.8, 0.0001)


func test_a_big_jump_grants_every_milestone_in_order() -> void:
	var e: Dictionary = _entry()
	var r: Dictionary = p.add_xp("malachai", e, p.total_xp_to(10))
	assert_eq(int(e["level"]), 10)
	assert_eq(r["milestones"], [3, 6, 9] as Array[int])
	assert_eq(e["milestones_granted"], [3, 6, 9])


func test_level_3_rewards_modify_skills_without_touching_skills_json() -> void:
	var want: Dictionary = {
		"aldric": ["oath_strike", "power", 1.6, 1.8],
		"garron": ["reach_thrust", "power", 1.3, 1.5],
		"elira": ["pinning_shot", "focus", 2, 1],
		"malachai": ["sanctuary", "devotion", 3, 2],
	}
	for id: String in want:
		var w: Array = want[id]
		var before: Dictionary = Progression._find(p.skills_for(id, []), w[0])
		var after: Dictionary = Progression._find(p.skills_for(id, [3]), w[0])
		if w[1] == "power":
			assert_almost_eq(float(before["power"]), float(w[2]), 0.0001, id)
			assert_almost_eq(float(after["power"]), float(w[3]), 0.0001, id)
		else:
			assert_eq(int(before["cost"][w[1]]), w[2], id)
			assert_eq(int(after["cost"][w[1]]), w[3], id)
		assert_eq(Progression._find(Data.skills()[id], w[0]), before, "skills.json unchanged for " + id)
	for id: String in want:
		for lvl: int in [6, 9, 12, 15]:
			assert_true(p.is_todo(id, lvl), "%s %d is a design TODO" % [id, lvl])
			assert_eq(p.rewards(id, lvl), [])


func test_battle_uses_the_upgraded_skills() -> void:
	GameState.party["elira"].merge({"level": 3, "milestones_granted": [3]}, true)
	var s := BattleState.from_game({"E_front_1": "skeleton"}, 3)
	var e: Combatant = s.get_c("elira")
	e.res = 1
	assert_true(s.can_use(e, s.hero_skill(e, "pinning_shot"))["ok"], "1 Focus is enough now")


# --- configuration ---------------------------------------------------------------------

func test_levelling_config_validates() -> void:
	assert_eq(Progression.validate_doc(Data), PackedStringArray())


func test_bad_levelling_config_is_reported_with_field() -> void:
	var bal: Dictionary = Data.balance().duplicate(true)
	bal["classGrowth"].erase("archer")
	bal["classGrowth"]["warrior"]["hp"] = -1
	bal["leveling"]["maxLevel"] = 0
	bal["milestoneRewards"]["aldric"]["3"] = [{"type": "skill_power", "skill": "no_such_skill", "value": 0.2}]
	var errs: String = "\n".join(Progression.validate(bal, Data.doc("heroes"), Data.skills(), Data.faith(), "balance.json"))
	assert_string_contains(errs, "balance.json: classGrowth.archer")
	assert_string_contains(errs, "classGrowth.warrior.hp")
	assert_string_contains(errs, "leveling.maxLevel")
	assert_string_contains(errs, "no_such_skill")


# --- UI --------------------------------------------------------------------------------

func test_party_opens_and_closes_from_the_pause_menu() -> void:
	var pm := PauseMenu.new(false, false)
	add_child_autofree(pm)
	assert_eq(pm.rows[1], "party", "Party comes right after Resume")
	pm._on_chosen(pm.rows.find("party"))
	assert_true(pm._sub is PartyScreen)
	var ps: PartyScreen = pm._sub
	ps.close()
	assert_null(pm._sub, "back on the pause menu")


func test_party_shows_all_four_heroes() -> void:
	var ps := PartyScreen.new()
	add_child_autofree(ps)
	assert_eq(ps.hero_ids, PackedStringArray(["aldric", "elira", "malachai", "garron"]))
	for i: int in 4:
		ps.select(i)
		assert_eq(ps.model["id"], ps.hero_ids[i])
		assert_eq(ps.model["rows"].size(), 5)
		assert_eq(ps.model["rows"][1]["attr"], "strength")
		assert_string_starts_with(str(ps.model["rows"][1]["value"]), "Attack ", "the rating is Strength, the value Attack")
	ps.select(4)
	assert_eq(ps.current(), "aldric", "wraps")
	ps.click(ps.tab_rect(2).get_center())
	assert_eq(ps.current(), "malachai", "a click on a tab")


func test_party_values_refresh_after_victory_and_equipment() -> void:
	var ps := PartyScreen.new("aldric")
	add_child_autofree(ps)
	assert_eq(int(ps.model["xp"]), 0)
	var s := BattleState.from_game({"E_front_1": "skeleton"}, 3)
	s.get_c("E_front_1").hp = 1
	s.fixed_variance = 1.0
	s.crits = false
	s.perform(s.get_c("aldric"), "attack", ["E_front_1"])
	s.finish_victory(GameState.party, GameState.inventory)
	GameState.changed.emit()
	assert_eq(int(ps.model["xp"]), 12, "the EXP bar moved")
	assert_almost_eq(float(ps.model["xp_fraction"]), 12.0 / 45.0, 0.0001)
	var atk: int = int(ps.model["attack"])
	GameState.party["aldric"]["equipment"] = ["witchbone_blade"]
	GameState.changed.emit()
	assert_eq(int(ps.model["attack"]), atk + 16)
	assert_eq(ps.model["equipment"]["changes"][0], "Attack %d → %d" % [atk, atk + 16])


func test_max_level_bar() -> void:
	GameState.party["garron"].merge({"level": 15, "xp": 0}, true)
	var m: Dictionary = PartyModel.hero("garron")
	assert_true(m["at_max"])
	assert_eq(float(m["xp_fraction"]), 1.0)


func test_level_up_panel_only_when_someone_levelled() -> void:
	var small: Array[Dictionary] = p.award_victory(GameState.party, 12)
	assert_false(Progression.anyone_levelled(small))
	var big: Array[Dictionary] = p.award_victory(GameState.party, 120)
	assert_true(Progression.anyone_levelled(big))
	var panel := LevelUpPanel.new(big, p)
	add_child_autofree(panel)
	assert_eq(panel.cards.size(), 4)
	assert_eq(int(panel.cards[0]["from"]), 1)
	assert_eq(int(panel.cards[0]["to"]), 3, "12 + 120 = 132 → level 3")
	assert_eq(panel.cards[0]["rewards"], ["Oath Strike power 1.6 → 1.8"] as Array[String])
	var mixed: Array[Dictionary] = [
		{"hero": "aldric", "xp": 30, "from": 1, "to": 2, "gains": {"hp": 12, "attack": 2, "defense": 1}, "milestones": [] as Array[int], "into": 0, "next": 60},
		{"hero": "elira", "xp": 30, "from": 1, "to": 1, "gains": {"hp": 0, "attack": 0, "defense": 0}, "milestones": [] as Array[int], "into": 30, "next": 45},
	]
	var lp := LevelUpPanel.new(mixed, p)
	add_child_autofree(lp)
	assert_eq(lp.cards.size(), 1)
	assert_eq(lp.others, [{"name": "Elira", "xp": 30}] as Array[Dictionary])


func test_new_ui_strings_have_glyphs() -> void:
	var reg: Font = Palette.regular()
	for s: String in ["✓ Lv 3", "▸ x", "Oath Strike power 1.6 → 1.8", "Kinship — +1", "+5 Corruption per battle"]:
		assert_true(SymbolFont.covers(reg, s), s)
