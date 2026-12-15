extends GutTest
## M7: battle rules — formulas, CTB order, skills, statuses, resources, outcomes — and
## the battle data checks.

const DEMO: Dictionary = {"E_back_1": "wraith", "E_back_2": "skeleton", "E_front_1": "ghoul", "E_front_2": "skeleton"}

var r: BattleRules


func before_each() -> void:
	GameState.reset()
	r = BattleRules.from_data()


func after_each() -> void:
	GameState.reset()


func _demo(seed_value: int = 7) -> BattleState:
	var s := BattleState.from_game(DEMO, seed_value)
	s.fixed_variance = 1.0
	s.crits = false
	return s


# --- data ----------------------------------------------------------------------------

func test_battle_data_validates() -> void:
	assert_eq(BattleData.validate_docs(Data), PackedStringArray())


func test_bad_battle_data_is_reported_with_field() -> void:
	var enc: Dictionary = Data.doc("encounters").duplicate(true)
	enc["encounters"]["skeleton_pair"]["slots"]["E_front_9"] = "skeleton"
	enc["encounters"]["ghoul_pack"]["slots"]["E_front_1"] = "lich"
	var errs: PackedStringArray = WorldData.validate_encounters(enc, "encounters.json", Data.enemies(), Data.formation())
	assert_eq(errs.size(), 2)
	assert_string_contains(errs[0], "encounters.json")
	assert_string_contains(errs[0], "E_front_9")
	assert_string_contains(errs[1], "lich")
	var en: Dictionary = Data.enemies().duplicate(true)
	en["ghoul"].erase("hp")
	var e2: PackedStringArray = BattleData.validate_enemies(en, "enemies.json")
	assert_eq(e2.size(), 1)
	assert_string_contains(e2[0], "ghoul.hp")


# --- formulas ---------------------------------------------------------------------------

func test_hero_scaling() -> void:
	var a: Dictionary = r.hero_stats(Data.hero("aldric")["stats"])
	assert_eq(a["hp"], 180)
	assert_eq(a["attack"], 42)
	assert_eq(a["defense"], 34)
	var e: Dictionary = r.hero_stats(Data.hero("elira")["stats"])
	assert_eq(e["hp"], 96)
	assert_eq(e["attack"], 34)
	assert_eq(e["speed"], 10.0)


func test_magic_resistance_matches_the_faith_examples() -> void:
	# faith_system.md §4: Faith 3/6/7/10/14 resist 20/33/37/45/54%.
	var want: Dictionary = {3: 20, 6: 33, 7: 37, 10: 45, 14: 54}
	for f: int in want:
		assert_eq(roundi(r.magic_resist(f) * 100.0), want[f], "faith %d" % f)
	assert_almost_eq(r.magic_resist(1000), 0.8, 0.0001, "capped at RESIST_CAP")
	assert_eq(r.magic_damage(100, 0), 100)
	assert_eq(r.magic_damage(100, 10), 54)          # 100 × (1 − 10/22)
	assert_eq(r.magic_damage(100, 10, 0.5), 77)     # boss pierce halves the resistance
	assert_eq(r.magic_damage(1, 50), 1)


func test_status_chance_matches_the_faith_examples() -> void:
	# Elira (Faith 3) against a witch (potency 7): 22%.
	assert_almost_eq(r.status_chance(3, Data.faith()["potency"]["witch"]), 0.22, 0.0001)
	assert_almost_eq(r.status_chance(20, 4), 0.95, 0.0001)
	assert_almost_eq(r.status_chance(0, 14), 0.05, 0.0001)


func test_physical_damage_and_affinities() -> void:
	assert_eq(r.physical_damage(42, 1.0, 18, 1.0), 26)         # 42·30/48 = 26.25
	assert_eq(r.physical_damage(42, 1.0, 18, 1.0, 1.5), 39)
	assert_eq(r.physical_damage(42, 1.0, 18, 1.0, 0.5), 13)
	assert_eq(r.physical_damage(1, 0.1, 500, 0.92), 1)
	assert_eq(BattleRules.affinity("blunt", ["holy", "blunt"], ["pierce"]), "weak")
	assert_eq(BattleRules.affinity("pierce", ["holy", "blunt"], ["pierce"]), "resist")
	assert_eq(BattleRules.affinity("slash", ["holy", "blunt"], ["pierce"]), "normal")


func test_oath_strike_one_shots_a_skeleton_at_minimum_variance() -> void:
	var s := _demo()
	s.fixed_variance = 0.92
	var aldric: Combatant = s.get_c("aldric")
	aldric.res = 2
	var ev: Array[Dictionary] = s.perform(aldric, "oath_strike", ["E_front_2"])
	assert_false(s.get_c("E_front_2").alive())
	assert_eq(aldric.res, 0, "Resolve paid")
	var dmg: Dictionary = _first(ev, "damage")
	assert_true(int(dmg["amount"]) >= 56, "damage %d" % int(dmg["amount"]))
	assert_true(_has(ev, "death"))


func test_corruption_bands_lower_faith() -> void:
	assert_eq(r.corruption_faith_penalty(0), 0)
	assert_eq(r.corruption_faith_penalty(25), 1)
	assert_eq(r.corruption_faith_penalty(60), 2)
	assert_eq(r.corruption_faith_penalty(80), 3)
	GameState.party["malachai"]["corruption"] = 55
	var s := _demo()
	assert_eq(s.current_faith(s.get_c("malachai")), 8)
	GameState.party["malachai"]["corruption"] = 99
	s = _demo()
	assert_eq(s.current_faith(s.get_c("malachai")), 7)


func test_flee_chance() -> void:
	assert_almost_eq(r.flee_chance(5.75, 6.0), 0.3875, 0.0001)
	var s := _demo()
	# heroes 3, 10, 4, 6 → 5.75; enemies 6, 5, 8, 5 → 6.0
	assert_almost_eq(s.flee_chance(), 0.3875, 0.0001)
	s.fixed_roll = 0.1
	var ev: Array[Dictionary] = s.perform(s.get_c("elira"), "flee")
	assert_eq(s.outcome, "fled")
	assert_true(_has(ev, "fled"))
	s = _demo()
	s.no_flee = true
	s.fixed_roll = 0.0
	s.perform(s.get_c("elira"), "flee")
	assert_eq(s.outcome, "")


# --- turn order -----------------------------------------------------------------------------

func test_ctb_order_for_the_demo_party() -> void:
	var s := _demo()
	assert_almost_eq(r.delay(10), 6.25, 0.0001)
	assert_almost_eq(r.delay(3), 100.0 / 7.6, 0.0001)
	var ids: Array[String] = []
	for c: Combatant in s.turn_preview(9):
		ids.append(c.id)
	assert_eq(ids, ["elira", "E_front_1", "garron", "E_back_1", "E_back_2", "E_front_2", "malachai", "elira", "aldric"])
	# The preview is what actually happens when every action has delayMult 1.
	var preview: Array[Combatant] = s.turn_preview(7)
	for i: int in 7:
		var t: Dictionary = s.next_turn()
		assert_eq(t["actor"], preview[i], "turn %d" % i)
		if i == 0:
			var now: Array[Combatant] = s.turn_preview(7)
			assert_eq(now[0], t["actor"], "the actor in turn comes first")
			assert_eq(now.size(), 7)
		s.pass_turn(t["actor"])


func test_guard_halves_damage_and_shortens_the_delay() -> void:
	var s := _demo()
	var aldric: Combatant = s.get_c("aldric")
	var res0: int = aldric.res
	s.perform(aldric, "guard")
	assert_true(aldric.has_status("guard"))
	assert_eq(aldric.res, res0 + 1, "Resolve +1 for Guard")
	assert_almost_eq(aldric.timer, r.delay(3) * 0.8, 0.0001)
	var skel: Combatant = s.get_c("E_front_2")
	var ev: Array[Dictionary] = s.perform(skel, "rusted_cut", ["aldric"])
	# 22 × 30 / 64 = 10.3 → 10, guarded → 5
	assert_eq(int(_first(ev, "damage")["amount"]), 5)
	assert_eq(aldric.res, res0 + 2, "Resolve +1 for the hit taken")
	s.active = aldric
	var ev2: Array[Dictionary] = []
	s._turn_start(aldric, ev2)
	assert_false(aldric.has_status("guard"), "Guard lasts until the next turn")


func test_turn_start_resources() -> void:
	var s := _demo()
	var elira: Combatant = s.get_c("elira")
	assert_eq(elira.res, 1)
	var t: Dictionary = s.next_turn()
	assert_eq(t["actor"], elira)
	assert_eq(elira.res, 2, "Focus +1 at turn start")
	var mal: Combatant = s.get_c("malachai")
	assert_eq(mal.res, 2, "Devotion starts at 2")
	var ev: Array[Dictionary] = []
	s._turn_start(mal, ev)
	assert_eq(mal.res, 2, "Devotion never regenerates")


# --- Devotion -------------------------------------------------------------------------------------

func test_devotion_comes_only_from_deeds() -> void:
	var s := _demo()
	var mal: Combatant = s.get_c("malachai")
	s.perform(mal, "prayer")
	assert_eq(mal.res, 4, "Prayer +2")
	s.perform(mal, "attack", ["E_front_1"])
	assert_eq(mal.res, 4, "attacking earns nothing")
	s.get_c("garron").hp = 50
	s.perform(mal, "sanctuary")
	assert_eq(mal.res, 2, "Sanctuary −3 then +1 for healing")
	assert_eq(s.get_c("garron").hp, 50 + int(s.get_c("garron").max_hp * 0.25))
	# Doubt: below 5 Faith no Devotion.
	mal.drained_by["x"] = 6
	assert_eq(s.current_faith(mal), 4)
	s.perform(mal, "prayer")
	assert_eq(mal.res, 2, "no Devotion below 5 Faith")


func test_holy_water_harms_only_the_unholy() -> void:
	var s := _demo()
	var mal: Combatant = s.get_c("malachai")
	var sk: Dictionary = s.hero_skill(mal, "smite")
	assert_eq(s.valid_targets(mal, sk).size(), 4)
	var ev: Array[Dictionary] = s.perform(mal, "smite", ["E_back_1"])
	assert_eq(int(_first(ev, "damage")["amount"]), 45, "30 holy, weak ×1.5")
	assert_eq(mal.res, 1)


# --- statuses -------------------------------------------------------------------------------------

func test_soul_drain_steals_faith_and_returns_it_when_the_wraith_dies() -> void:
	var s := _demo()
	var wraith: Combatant = s.get_c("E_back_1")
	var mal: Combatant = s.get_c("malachai")
	var f0: int = s.current_faith(mal)
	var ev: Array[Dictionary] = s.perform(wraith, "soul_drain", ["malachai"])
	assert_eq(int(_first(ev, "damage")["amount"]), r.magic_damage(18, f0))
	assert_eq(s.current_faith(mal), f0 - 1)
	assert_true(_has(ev, "faith_lost"))
	s.perform(wraith, "soul_drain", ["malachai"])
	assert_eq(s.current_faith(mal), f0 - 2)
	# Garron is Unwavering.
	var garron: Combatant = s.get_c("garron")
	var g0: int = s.current_faith(garron)
	s.perform(wraith, "soul_drain", ["garron"])
	assert_eq(s.current_faith(garron), g0)
	# Kill the drainer: all the stolen Faith returns.
	wraith.hp = 1
	var ev2: Array[Dictionary] = s.perform(s.get_c("elira"), "attack", ["E_back_1"])
	assert_false(wraith.alive())
	assert_eq(s.current_faith(mal), f0)
	assert_eq(int(_first(ev2, "faith_return")["amount"]), 2)


func test_brace_takes_the_next_blow() -> void:
	var s := _demo()
	var garron: Combatant = s.get_c("garron")
	var elira: Combatant = s.get_c("elira")
	s.perform(garron, "brace", ["elira"])
	assert_true(elira.has_status("braced"))
	var ev: Array[Dictionary] = s.perform(s.get_c("E_front_1"), "rend", ["elira"])
	assert_true(_has(ev, "redirect"))
	assert_eq(str(_first(ev, "damage")["target"]), "garron")
	assert_eq(elira.hp, elira.max_hp)
	assert_false(elira.has_status("braced"), "only the next blow")
	assert_false(garron.has_status("bracing"))


func test_last_sacrament_leaves_one_hp_and_the_priest_takes_a_fifth() -> void:
	var s := _demo()
	var mal: Combatant = s.get_c("malachai")
	mal.res = 4
	s.perform(mal, "last_sacrament", ["elira"])
	assert_eq(mal.res, 0)
	assert_false(s.can_use(mal, s.hero_skill(mal, "last_sacrament"))["ok"], "once per battle")
	var elira: Combatant = s.get_c("elira")
	elira.hp = 5
	var mhp: int = mal.hp
	var ev: Array[Dictionary] = s.perform(s.get_c("E_front_1"), "rend", ["elira"])
	var dmg: int = int(_first(ev, "damage")["amount"])
	assert_eq(elira.hp, 1)
	assert_true(_has(ev, "spared"))
	assert_eq(mal.hp, mhp - int(floor(dmg * 0.2)))
	assert_eq(mal.res, 1, "+1 Devotion for taking a hit for an ally")


func test_burning_ticks_at_turn_start_for_two_turns() -> void:
	var s := _demo()
	var g: Combatant = s.get_c("garron")
	g.statuses["burning"] = {"turns": 2}
	var ev: Array[Dictionary] = []
	s._turn_start(g, ev)
	assert_eq(g.hp, g.max_hp - int(g.max_hp * 0.08))
	s._turn_start(g, ev)
	assert_false(g.has_status("burning"))
	s.perform(s.get_c("malachai"), "prayer")
	g.statuses["burning"] = {"turns": 2}
	s.get_c("malachai").res = 2
	s.perform(s.get_c("malachai"), "absolution", ["garron"])
	assert_false(g.has_status("burning"), "Holy Absolution cleanses Burning")


func test_domination_winds_up_and_can_be_interrupted() -> void:
	var s := _demo()
	var witch: Combatant = s.add_enemy("E_x", "witch", {"name": "Witch", "hp": 40, "speed": 5,
			"actions": [{"id": "domination", "status": "domination", "windup": 1, "potency": 7, "turns": 2}]})
	var elira: Combatant = s.get_c("elira")
	var ev: Array[Dictionary] = s.perform(witch, "domination", ["garron"])
	assert_true(_has(ev, "windup"))
	assert_true(witch.has_status("winding"))
	assert_eq(EnemyAI.choose(s, witch)["skill"], "domination", "the wound-up spell comes next")
	elira.res = 2
	var ev2: Array[Dictionary] = s.perform(elira, "pinning_shot", ["E_x"])
	assert_true(_has(ev2, "interrupted"))
	assert_false(witch.has_status("winding"))
	# Not interrupted: the spell lands (fixed roll), and the hero turns on the party.
	s.perform(witch, "domination", ["garron"])
	s.fixed_roll = 0.0
	var ev3: Array[Dictionary] = s.perform(witch, "domination", ["garron"])
	var garron: Combatant = s.get_c("garron")
	assert_true(garron.has_status("dominated"), str(ev3))
	assert_true(s.is_auto(garron))
	var d: Dictionary = s.decide(garron)
	assert_ne(d["targets"][0], "garron")
	s.perform(garron, d["skill"], d["targets"])
	s.perform(garron, d["skill"], d["targets"])
	assert_false(garron.has_status("dominated"), "two turns")
	# Oathbound Aldric (below 30% HP) is immune.
	var aldric: Combatant = s.get_c("aldric")
	aldric.hp = 20
	s.perform(witch, "domination", ["aldric"])
	var ev4: Array[Dictionary] = s.perform(witch, "domination", ["aldric"])
	assert_false(aldric.has_status("dominated"))
	assert_true(bool(_first(ev4, "miss").get("immune", false)))


func test_oathbound_and_kinship_faith() -> void:
	var s := _demo()
	var aldric: Combatant = s.get_c("aldric")
	assert_eq(s.current_faith(aldric), 7)
	aldric.hp = int(aldric.max_hp * 0.29)
	assert_eq(s.current_faith(aldric), 10)
	var elira: Combatant = s.get_c("elira")
	assert_eq(s.current_faith(elira), 4, "Kinship +1 (cap 1)")
	s.get_c("garron").hp = 0
	s.get_c("malachai").hp = 0
	aldric.hp = 0
	assert_eq(s.current_faith(elira), 3, "no ally standing")
	var s2 := _demo()
	var mal: Combatant = s2.get_c("malachai")
	s2.perform(mal, "divine_protection", ["garron"])
	assert_eq(s2.current_faith(s2.get_c("garron")), 8, "Garron gets only +2")
	s2.perform(mal, "divine_protection", ["elira"])
	assert_eq(s2.current_faith(s2.get_c("elira")), 8)


func test_enemy_ai_targets_and_weights() -> void:
	var s := _demo(3)
	var low: int = 0
	s.get_c("elira").hp = 10
	for i: int in 400:
		var c: Dictionary = EnemyAI.choose(s, s.get_c("E_front_2"))
		assert_eq(c["skill"], "rusted_cut")
		if c["targets"][0] == "elira":
			low += 1
	# 30% always + a quarter of the other 70% ≈ 47.5%
	assert_between(low, 150, 230)
	var frenzy: int = 0
	for i: int in 400:
		if EnemyAI.choose(s, s.get_c("E_front_1"))["skill"] == "frenzy":
			frenzy += 1
	assert_between(frenzy, 70, 130, "weight 1 of 4")


func test_melee_reaches_the_back_row_only_when_the_front_falls() -> void:
	var s := _demo()
	var aldric: Combatant = s.get_c("aldric")
	var ids: Array[String] = []
	for c: Combatant in s.valid_targets(aldric, s.hero_skill(aldric, "attack")):
		ids.append(c.id)
	assert_eq(ids, ["E_front_1", "E_front_2"])
	assert_eq(s.valid_targets(s.get_c("elira"), s.hero_skill(s.get_c("elira"), "attack")).size(), 4)
	s.get_c("E_front_1").hp = 0
	s.get_c("E_front_2").hp = 0
	assert_eq(s.valid_targets(aldric, s.hero_skill(aldric, "attack")).size(), 2)


func test_items() -> void:
	var s := _demo()
	var g: Combatant = s.get_c("garron")
	g.hp = 10
	assert_eq(int(s.inventory.get("healing_draught", 0)), 3)
	s.perform(s.get_c("elira"), "item:healing_draught", ["garron"])
	assert_eq(g.hp, 70)
	assert_eq(int(s.inventory["healing_draught"]), 2)
	g.hp = 0
	s.perform(s.get_c("elira"), "item:smelling_salts", ["garron"])
	assert_eq(g.hp, int(g.max_hp * 0.25))


# --- outcomes -------------------------------------------------------------------------------------

func test_a_full_demo_fight_can_be_won() -> void:
	var s := BattleState.from_game(DEMO, 11)
	var guard: int = 0
	while s.outcome.is_empty() and guard < 400:
		guard += 1
		var t: Dictionary = s.next_turn()
		if t.get("skip", false):
			continue
		var a: Combatant = t["actor"]
		if s.is_auto(a):
			var d: Dictionary = s.decide(a)
			s.perform(a, d["skill"], d["targets"])
		else:
			# Heroes use their strongest usable single-target skill.
			var best: String = "attack"
			for id: String in ["oath_strike", "smite", "reach_thrust", "pinning_shot"]:
				var sk: Dictionary = s.hero_skill(a, id)
				if not sk.is_empty() and s.can_use(a, sk)["ok"]:
					best = id
					break
			var targets: Array[Combatant] = s.valid_targets(a, s.hero_skill(a, best))
			s.perform(a, best, [targets[0].id])
	assert_eq(s.outcome, "win")
	assert_eq(s.xp_total, 12 + 12 + 16 + 22)
	s.write_back(GameState.party, GameState.inventory)
	for id: String in Data.hero_ids():
		assert_true(int(GameState.party[id]["hp"]) == -1 or int(GameState.party[id]["hp"]) >= 1)


func test_a_fight_can_be_lost() -> void:
	var s := _demo()
	for h: Combatant in s.heroes():
		if h.id != "elira":
			h.hp = 0
	s.get_c("elira").hp = 1
	var ev: Array[Dictionary] = s.perform(s.get_c("E_front_1"), "rend", ["elira"])
	assert_eq(s.outcome, "lose")
	assert_eq(str(_first(ev, "outcome")["outcome"]), "lose")


func test_corruption_persists_through_write_back() -> void:
	var s := _demo()
	s.get_c("elira").battle_corruption = 30
	s.get_c("elira").hp = 40
	s.write_back(GameState.party, GameState.inventory)
	assert_eq(int(GameState.party["elira"]["corruption"]), 30)
	assert_eq(int(GameState.party["elira"]["hp"]), 40)
	var s2 := _demo()
	assert_eq(s2.get_c("elira").hp, 40)
	assert_eq(s2.current_faith(s2.get_c("elira")), 3, "Tainted −1")


# --- helpers ---------------------------------------------------------------------------------------

func _first(ev: Array[Dictionary], t: String) -> Dictionary:
	for e: Dictionary in ev:
		if e.get("t", "") == t:
			return e
	return {}


func _has(ev: Array[Dictionary], t: String) -> bool:
	return not _first(ev, t).is_empty()


# --- presentation pieces ------------------------------------------------------------------------

func test_timeline_steps_run_in_order_and_end_at_one() -> void:
	var tl := Timeline.new()
	var log: Array[String] = []
	var last: Array[float] = [0.0]
	tl.at(100.0, func() -> void: log.append("a"))
	tl.add(50.0, 100.0, func(p: float) -> void: last[0] = p)
	tl.at(0.0, func() -> void: log.append("start"))
	tl.advance(60.0)
	assert_eq(log, ["start"])
	assert_almost_eq(last[0], 0.1, 0.001)
	tl.advance(100.0)
	assert_eq(log, ["start", "a"])
	assert_eq(last[0], 1.0, "a step always ends at exactly 1")
	assert_true(tl.finished())
	var tl2 := Timeline.new()
	var n: Array[int] = [0]
	tl2.add(0.0, 360.0, func(_p: float) -> void: n[0] += 1)
	tl2.seek(360.0)
	assert_eq(tl2.t_ms, 360.0)
	assert_true(n[0] >= 21, "seek plays frame by frame")


func test_dash_curve_is_continuous() -> void:
	assert_eq(BattleTimelines._dash_s(0.0), 0.0)
	assert_almost_eq(BattleTimelines._dash_s(0.5), 1.0 / 3.0, 0.0001)
	assert_almost_eq(BattleTimelines._dash_s(1.0), 1.0, 0.0001)
	for f: float in [0.1, 0.3, 0.51, 0.73, 0.95]:
		assert_almost_eq(BattleTimelines._dash_s(BattleTimelines._dash_time_of(f)), f, 0.0001)


func test_shadow_texture_has_both_ellipses() -> void:
	var tex: Texture2D = BattleStage.shadow_texture(46)
	var img: Image = tex.get_image()
	assert_eq(img.get_size(), Vector2i(59, 12))
	var centre: Color = img.get_pixel(29, 6)
	var rim: Color = img.get_pixel(29 - 26, 6)
	assert_almost_eq(rim.a, 60.0 / 255.0, 0.01, "outer ellipse")
	assert_true(centre.a > 0.7, "inner over outer")
	assert_eq(img.get_pixel(0, 0).a, 0.0)


func test_battle_place_builds_the_demo() -> void:
	var packed: PackedScene = load("res://scenes/battle/battle.tscn")
	var place: BattlePlace = packed.instantiate()
	add_child_autofree(place)
	place.enter({"battle": "demo", "active": "aldric"})
	assert_eq(place.stage_node.actors.size(), 8)
	assert_eq(place.bui.cards.size(), 4)
	assert_eq(place.menu_for(), "aldric")
	assert_eq(place.bui.menu.rows.size(), 5, "Attack, Oath Strike, Guard, Items, Flee")
	assert_false(bool(place.bui.menu.rows[1]["on"]), "Oath Strike needs 2 Resolve")
	assert_eq(GameState.busy_reason, "battle")
	place.bui.close_menu()
