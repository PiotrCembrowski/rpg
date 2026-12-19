extends GutTest
## Bandits and hooligans (humans prompt §6): the holy-only effects do nothing to them; Sundering
## Chop and Aimed Shot (wind-up, tell, what breaks it, Brace, Reload); shaken and bleeding; Gang Up;
## Lose Heart; Another Round; Stagger; Lord's Command; the bandit roll on the roads; the gang
## outside the tavern (when, who, bark / charge / talk, sent home); formations; saves.

const HUMANS: Array[String] = ["bandit", "bandit_crossbow", "hooligan", "brawler"]
const ROAD: Dictionary = {"E_front_1": "bandit", "E_back_1": "bandit_crossbow"}
const TAVERN: Dictionary = {"E_front_1": "hooligan", "E_front_2": "hooligan", "E_back_1": "brawler"}

var r: BattleRules


func before_each() -> void:
	GameState.reset()
	r = BattleRules.from_data()


func after_each() -> void:
	GameState.reset()


func _battle(slots: Dictionary = ROAD, seed_value: int = 7) -> BattleState:
	var s := BattleState.from_game(slots, seed_value)
	s.fixed_variance = 1.0
	s.crits = false
	return s


func _first(ev: Array[Dictionary], t: String) -> Dictionary:
	for e: Dictionary in ev:
		if e.get("t", "") == t:
			return e
	return {}


func _count(ev: Array[Dictionary], t: String) -> int:
	return ev.filter(func(e: Dictionary) -> bool: return e.get("t", "") == t).size()


func _tough(c: Combatant) -> Combatant:
	c.max_hp = 9999
	c.hp = 9999
	return c


func _back_hero(s: BattleState) -> Combatant:
	for h: Combatant in s.heroes(true):
		if not s.is_front(h):
			return h
	return null


func _region(id: String) -> Dictionary:
	for g: Dictionary in Data.doc("world2")["regions"]:
		if str(g["id"]) == id:
			return g
	return {}


# --- data --------------------------------------------------------------------------------------

func test_human_data_is_merged_and_valid() -> void:
	for id: String in HUMANS:
		var e: Dictionary = Data.enemies()[id]
		assert_false(bool(e["unholy"]), id)
		assert_has(e["tags"], "human", id)
		assert_true(Data.battle_sprites()["sprites"].has(id), id + " has a battle sprite")
	assert_has(Data.enemies()["bandit"]["tags"], "bandit")
	assert_has(Data.enemies()["hooligan"]["tags"], "townsfolk")
	assert_has(Data.enemies()["brawler"]["tags"], "townsfolk")
	assert_eq(BattleData.validate_docs(Data), PackedStringArray())
	assert_eq(HumanData.validate_doc(Data), PackedStringArray())
	for s: String in ["shaken", "bleeding"]:
		assert_true(r.balance["statuses"].has(s), s)


# --- holy on the living ----------------------------------------------------------------------------

func test_holy_only_effects_do_nothing_to_any_of_them() -> void:
	for id: String in HUMANS:
		var s := _battle({"E_front_1": id})
		var e: Combatant = s.get_c("E_front_1")
		var mal: Combatant = s.get_c("malachai")
		mal.res = mal.res_max
		var smite: Dictionary = s.hero_skill(mal, "smite")
		assert_true(s.valid_targets(mal, smite).is_empty(), id + ": Holy Water finds no target")
		assert_eq(BattleState.holy_reason(s.hero_skill(mal, "wrath_of_heaven"), e), BattleState.REASON_LIVING, id)
		var before: int = mal.res
		var hp0: int = e.hp
		var ev: Array[Dictionary] = s.perform(mal, "exorcism", ["E_front_1"])
		assert_eq(str(_first(ev, "no_effect").get("reason", "")), BattleState.REASON_NOT_POSSESSED, id)
		assert_eq(mal.res, before, id + ": the Rite's cost comes back")
		assert_eq(e.hp, hp0, id)


# --- Sundering Chop --------------------------------------------------------------------------------

func test_sundering_chop_winds_up_then_breaks_the_guard() -> void:
	var s := _battle()
	var b: Combatant = _tough(s.get_c("E_front_1"))
	var al: Combatant = _tough(s.get_c("aldric"))
	s.perform(al, "guard")
	assert_true(al.has_status("guard"))
	var ev: Array[Dictionary] = s.perform(b, "sundering_chop", ["aldric"])
	assert_true(b.has_status("winding"), "one turn of wind-up")
	assert_eq(str(_first(ev, "windup")["tell"]), str(s.enemy_action(b, "sundering_chop")["tell"]))
	assert_eq(_count(ev, "damage"), 0, "nothing lands on the wind-up")
	assert_eq(str(s.decide(b)["skill"]), "sundering_chop", "the next turn is the blow")
	var hp0: int = al.hp
	ev = s.perform(b, "sundering_chop", ["aldric"])
	assert_false(_first(ev, "guard_broken").is_empty())
	assert_false(al.has_status("guard"))
	assert_false(b.has_status("winding"))
	# Not halved by the Guard: the same blow on an unguarded Aldric.
	var s2 := _battle()
	var al2: Combatant = _tough(s2.get_c("aldric"))
	var b2: Combatant = s2.get_c("E_front_1")
	s2.perform(b2, "sundering_chop", ["aldric"])
	s2.perform(b2, "sundering_chop", ["aldric"])
	assert_eq(hp0 - al.hp, 9999 - al2.hp, "1.6× and the Guard does not halve it")


func test_pinning_shot_stun_and_domination_break_the_chop() -> void:
	var s := _battle()
	var b: Combatant = _tough(s.get_c("E_front_1"))
	s.perform(b, "sundering_chop", ["aldric"])
	var el: Combatant = s.get_c("elira")
	el.res = el.res_max
	var ev: Array[Dictionary] = s.perform(el, "pinning_shot", ["E_front_1"])
	assert_false(b.has_status("winding"), "Pinning Shot breaks it")
	assert_true(bool(_first(ev, "interrupted").get("blow", false)))
	assert_ne(str(s.decide(b).get("skill", "")), "", "he goes on fighting")
	for how: String in ["stunned", "dominated"]:
		s.perform(b, "sundering_chop", ["aldric"])
		assert_true(b.has_status("winding"))
		var ev2: Array[Dictionary] = []
		s._status_on(b, how, {"turns": 1}, ev2)
		assert_false(b.has_status("winding"), how + " breaks it")
		s._status_off(b, how, ev2)


# --- Aimed Shot ------------------------------------------------------------------------------------

func test_aimed_shot_locks_a_back_row_hero_and_reloads_after() -> void:
	var s := _battle()
	var cb: Combatant = s.get_c("E_back_1")
	var back: Combatant = _tough(_back_hero(s))
	assert_not_null(back)
	var act: Dictionary = s.enemy_action(cb, "aimed_shot")
	assert_true(bool(act["prefersBackRow"]))
	var ev: Array[Dictionary] = s.perform(cb, "aimed_shot", [back.id])
	assert_true(back.has_status("aimed"), "the crosshair is on him")
	assert_true(cb.has_status("winding"))
	assert_string_contains(str(_first(ev, "windup")["tell"]), back.name, "the tell names the hero")
	assert_true(bool(_first(ev, "windup")["aim"]))
	assert_eq(s.decide(cb)["targets"], [back.id], "locked on that hero")
	var hp0: int = back.hp
	ev = s.perform(cb, "aimed_shot", [back.id])
	assert_lt(back.hp, hp0)
	assert_false(back.has_status("aimed"))
	assert_eq(cb.next_action, "reload")
	assert_eq(str(s.decide(cb)["skill"]), "reload", "…cranks his crossbow")
	ev = s.perform(cb, "reload")
	assert_false(_first(ev, "reload").is_empty())
	assert_eq(_count(ev, "damage"), 0)
	assert_eq(cb.next_action, "")
	assert_ne(str(s.decide(cb)["skill"]), "reload", "Reload is never picked at random")


func test_brace_takes_the_aimed_shot_and_pinning_shot_breaks_it() -> void:
	var s := _battle()
	var cb: Combatant = s.get_c("E_back_1")
	var back: Combatant = _back_hero(s)
	var gar: Combatant = _tough(s.get_c("garron"))
	gar.res = gar.res_max
	s.perform(cb, "aimed_shot", [back.id])
	s.perform(gar, "brace", [back.id])
	var hp0: int = back.hp
	var ev: Array[Dictionary] = s.perform(cb, "aimed_shot", [back.id])
	assert_eq(str(_first(ev, "redirect").get("to", "")), "garron")
	assert_eq(str(_first(ev, "damage")["target"]), "garron")
	assert_eq(back.hp, hp0)
	# Broken: the crosshair comes off, no blow, no reload.
	var s2 := _battle()
	var cb2: Combatant = _tough(s2.get_c("E_back_1"))
	var back2: Combatant = _back_hero(s2)
	s2.perform(cb2, "aimed_shot", [back2.id])
	var el: Combatant = s2.get_c("elira")
	el.res = el.res_max
	s2.perform(el, "pinning_shot", ["E_back_1"])
	assert_false(cb2.has_status("winding"))
	assert_false(back2.has_status("aimed"), "the crosshair comes off")
	assert_eq(cb2.next_action, "")


# --- shaken and bleeding -----------------------------------------------------------------------------

func test_roar_shakes_a_hero_for_one_turn_with_a_cooldown() -> void:
	var s := _battle()
	var b: Combatant = s.get_c("E_front_1")
	var al: Combatant = s.get_c("aldric")
	var t0: float = al.timer
	s.perform(b, "roar", ["aldric"])
	assert_true(al.has_status("shaken"))
	var pct: float = float(r.balance["statuses"]["shaken"]["delayPct"]) / 100.0
	assert_almost_eq(pct, 0.15, 1e-6)
	assert_almost_eq(al.timer - t0, r.delay(al.speed) * pct, 1e-4)
	s.pass_turn(al)
	assert_false(al.has_status("shaken"), "ends with his next turn")
	assert_gt(int(b.cooldowns.get("roar", 0)), 0)
	var roar: Dictionary = s.enemy_action(b, "roar")
	assert_false(EnemyAI.usable(b, roar), "cooling down")
	for k: int in 3:
		s.pass_turn(b)
	assert_true(EnemyAI.usable(b, roar), "three of his turns later")


func test_bleeding_ticks_three_times_refreshes_and_does_not_stack() -> void:
	var s := _battle(TAVERN)
	var br: Combatant = s.get_c("E_back_1")
	br.passives.erase("stagger")
	var al: Combatant = s.get_c("aldric")
	al.max_hp = 400
	al.hp = 400
	s.fixed_roll = 0.0
	s.perform(br, "broken_bottle", ["aldric"])
	assert_true(al.has_status("bleeding"))
	var tick: int = int(floor(400 * 0.05))
	var hp0: int = al.hp
	var ev: Array[Dictionary] = []
	s.pass_turn(al, 1.0, ev)
	assert_eq(hp0 - al.hp, tick, "5% of max HP at the end of his turn")
	assert_true(bool(_first(ev, "damage").get("eot", false)))
	# A second cut refreshes the turns; one bleed, not two.
	s.perform(br, "broken_bottle", ["aldric"])
	assert_eq(int(al.statuses["bleeding"]["turns"]), 3)
	var hp1: int = al.hp
	for k: int in 3:
		s.pass_turn(al)
	assert_eq(hp1 - al.hp, tick * 3, "three ticks, never stacked")
	assert_false(al.has_status("bleeding"))
	s.pass_turn(al)
	assert_eq(hp1 - al.hp, tick * 3, "and then it stops")


func test_absolution_and_the_health_potion_stop_the_bleeding() -> void:
	var s := _battle(TAVERN)
	s.inventory = {"health_potion": 1}
	var al: Combatant = s.get_c("aldric")
	var gar: Combatant = s.get_c("garron")
	var bleed: Dictionary = {"turns": 3, "pct": 0.05, "by": "E_back_1"}
	al.statuses["bleeding"] = bleed.duplicate()
	gar.statuses["bleeding"] = bleed.duplicate()
	var mal: Combatant = s.get_c("malachai")
	mal.res = mal.res_max
	s.perform(mal, "absolution", ["aldric"])
	assert_false(al.has_status("bleeding"), "Absolution cleans the wound")
	assert_true(s.can_use_item(s.get_c("elira"), "health_potion", ["garron"])["ok"])
	s.perform(s.get_c("elira"), "item:health_potion", ["garron"])
	assert_false(gar.has_status("bleeding"), "so does a Health Potion")


# --- Gang Up and Lose Heart ----------------------------------------------------------------------------

func test_gang_up_only_after_another_hooligan_hit_the_same_hero() -> void:
	var s := _battle(TAVERN)
	var h1: Combatant = s.get_c("E_front_1")
	var h2: Combatant = s.get_c("E_front_2")
	var al: Combatant = _tough(s.get_c("aldric"))
	var gar: Combatant = _tough(s.get_c("garron"))
	s.turn_count = 5
	h2.prev_turn = 4
	# Alone: a plain blow.
	var lone: Array[Dictionary] = s.perform(h2, "cudgel", ["garron"])
	assert_true(_first(lone, "gang_up").is_empty(), "nobody else hit Garron")
	var plain: int = int(_first(lone, "damage")["amount"])
	s.hits_log.clear()
	h1.prev_turn = 3
	s.perform(h1, "cudgel", ["aldric"])
	var ev: Array[Dictionary] = s.perform(h1, "cudgel", ["aldric"])
	assert_true(_first(ev, "gang_up").is_empty(), "his own blow does not count")
	ev = s.perform(h2, "cudgel", ["aldric"])
	assert_false(_first(ev, "gang_up").is_empty(), "a mate hit Aldric this round")
	assert_gt(int(_first(ev, "damage")["amount"]), plain)
	# The swarm: the AI goes for the hero who was hit.
	assert_true(s.gang_hit(h2, al))
	assert_false(s.gang_hit(h2, gar))
	for k: int in 20:
		assert_eq(EnemyAI.choose(s, h2)["targets"], ["aldric"])
	# A round later it is gone.
	h2.prev_turn = 9
	assert_false(s.gang_hit(h2, al))


func test_lose_heart_once_half_are_down_and_runners_give_no_exp() -> void:
	var s := _battle(TAVERN)
	var h1: Combatant = s.get_c("E_front_1")
	var h2: Combatant = s.get_c("E_front_2")
	var br: Combatant = s.get_c("E_back_1")
	s.fixed_roll = 0.0
	var ev: Array[Dictionary] = []
	s._turn_start(h2, ev)
	assert_true(h2.alive(), "nobody runs while they are all up")
	h1.hp = 0
	assert_false(s.townsfolk_broken(), "one of three is not half")
	s._turn_start(h2, ev)
	assert_true(h2.alive())
	br.hp = 0
	assert_true(s.townsfolk_broken())
	s.fixed_roll = 0.31
	s._turn_start(h2, ev)
	assert_true(h2.alive(), "30%: a roll of .31 stays")
	s.fixed_roll = 0.29
	ev.clear()
	s._turn_start(h2, ev)
	assert_eq(h2.left, "ran")
	assert_false(_first(ev, "ran_off").is_empty())
	s._check_outcome(ev)
	assert_eq(s.outcome, "scattered", "the last one ran")
	assert_eq(s.xp_total, int(Data.enemies()["hooligan"]["xp"]) + int(Data.enemies()["brawler"]["xp"]),
			"no EXP for the runner")
	var got: Dictionary = HumanRules.after_battle(s, GameState)
	assert_eq(got, {"sent_home": 1, "killed": 2})
	assert_eq(int(GameState.flags[HumanRules.COUNT_SENT_HOME]), 1)
	assert_eq(int(GameState.flags[HumanRules.COUNT_KILLED]), 2)
	assert_true(GameState.flag(HumanRules.FLAG_GONE))


# --- Another Round and Stagger --------------------------------------------------------------------------

func test_another_round_once_below_seventy_percent_and_the_bonus_is_spent() -> void:
	var s := _battle(TAVERN)
	var br: Combatant = s.get_c("E_back_1")
	br.passives.erase("stagger")
	var act: Dictionary = s.enemy_action(br, "another_round")
	assert_false(EnemyAI.usable(br, act), "not at full HP")
	br.hp = int(ceil(br.max_hp * 0.7))
	assert_false(EnemyAI.usable(br, act), "not at 70%")
	br.hp = int(br.max_hp * 0.6)
	assert_true(EnemyAI.usable(br, act))
	var hp0: int = br.hp
	s.perform(br, "another_round")
	assert_eq(br.hp - hp0, int(floor(br.max_hp * 0.2)), "a fifth of his HP back")
	assert_true(br.has_status("another_round"))
	assert_false(EnemyAI.usable(br, act), "once a battle")
	var al: Combatant = _tough(s.get_c("aldric"))
	s.fixed_roll = 0.99   # no bleeding
	var ev: Array[Dictionary] = s.perform(br, "broken_bottle", ["aldric"])
	var boosted: int = int(_first(ev, "damage")["amount"])
	assert_false(br.has_status("another_round"), "spent on the next hit")
	ev = s.perform(br, "broken_bottle", ["aldric"])
	var plain: int = int(_first(ev, "damage")["amount"])
	assert_gt(boosted, plain)
	assert_almost_eq(float(boosted) / float(plain), 1.3, 0.05)
	assert_true(al.alive())


func test_stagger_wastes_about_fifteen_percent_of_his_actions() -> void:
	var s := _battle(TAVERN, 11)
	var br: Combatant = s.get_c("E_back_1")
	var al: Combatant = s.get_c("aldric")
	var n: int = 2000
	var stumbles: int = 0
	for i: int in n:
		al.max_hp = 99999
		al.hp = 99999
		al.statuses.clear()
		var ev: Array[Dictionary] = s.perform(br, "broken_bottle", ["aldric"])
		if not _first(ev, "stumble").is_empty():
			stumbles += 1
			assert_eq(_count(ev, "damage"), 0, "a stumble does nothing")
	assert_almost_eq(float(stumbles) / n, 0.15, 0.025)
	s.force_stagger = true
	assert_false(_first(s.perform(br, "broken_bottle", ["aldric"]), "stumble").is_empty(), "the debug switch")
	assert_false(s.force_stagger, "one stumble only")


# --- Lord's Command ----------------------------------------------------------------------------------

func test_lords_command_is_hidden_without_townsfolk() -> void:
	var s := _battle(ROAD)
	var al: Combatant = s.get_c("aldric")
	al.res = al.res_max
	var sk: Dictionary = s.hero_skill(al, "lords_command")
	assert_false(sk.is_empty())
	assert_false(s.skill_shown(sk))
	assert_eq(str(s.can_use(al, sk)["reason"]), "hidden")
	var ui := BattleUI.new()
	ui.state = s
	var t := _battle(TAVERN)
	assert_true(t.skill_shown(t.hero_skill(t.get_c("aldric"), "lords_command")))
	ui.free()


func test_lords_command_sends_home_only_the_beaten() -> void:
	var s := _battle({"E_front_1": "hooligan", "E_front_2": "hooligan", "E_back_1": "bandit"})
	var al: Combatant = s.get_c("aldric")
	al.res = al.res_max
	var h1: Combatant = s.get_c("E_front_1")
	var h2: Combatant = s.get_c("E_front_2")
	var b: Combatant = s.get_c("E_back_1")
	h1.hp = h1.max_hp / 2
	h2.hp = h2.max_hp / 2 + 1
	b.hp = 1
	var res0: int = al.res
	var faith0: int = al.faith_base
	var cor0: int = al.corruption
	var ev: Array[Dictionary] = s.perform(al, "lords_command")
	assert_eq(al.res, res0 - 1, "1 Resolve")
	assert_eq(h1.left, "sent_home")
	assert_true(h2.alive(), "above half he stands firm")
	assert_false(_first(ev, "stands_firm").is_empty())
	assert_true(b.alive(), "a bandit does not take orders")
	assert_eq(al.faith_base, faith0, "no Faith change")
	assert_eq(al.corruption + al.battle_corruption, cor0, "no Corruption change")
	assert_true(s.outcome.is_empty())


func test_lords_command_scatters_the_crowd_with_no_exp() -> void:
	var s := _battle(TAVERN)
	var al: Combatant = s.get_c("aldric")
	al.res = al.res_max
	for e: Combatant in s.enemies():
		e.hp = e.max_hp / 3
	var ev: Array[Dictionary] = s.perform(al, "lords_command")
	assert_eq(_count(ev, "sent_home"), 3)
	assert_eq(s.outcome, BattleState.OUTCOME_SCATTERED)
	assert_eq(int(_first(ev, "outcome")["xp"]), 0, "no EXP")
	var got: Dictionary = HumanRules.after_battle(s, GameState)
	assert_eq(got, {"sent_home": 3, "killed": 0})
	assert_eq(int(GameState.flags[HumanRules.COUNT_SENT_HOME]), 3)
	assert_false(GameState.flags.has(HumanRules.COUNT_KILLED))
	assert_ne(Data.text("battle.log.scattered_end"), "battle.log.scattered_end")


# --- bandits on the roads ---------------------------------------------------------------------------------

func test_bandits_only_on_roads_in_allowed_regions() -> void:
	var d: Dictionary = Data.doc("world2")
	var road: int = World2Rules.TERRAIN_CODES.find("road")
	var paved: int = World2Rules.TERRAIN_CODES.find("paved")
	var region: Dictionary = _region("whispering")
	assert_true(HumanRules.bandits_allowed(d, region, road))
	assert_true(HumanRules.bandits_allowed(d, region, paved))
	for t: String in ["open", "forest", "marsh", "bridge"]:
		assert_false(HumanRules.bandits_allowed(d, region, World2Rules.TERRAIN_CODES.find(t)), t)
	for id: String in ["ashford", "marsh", "ruins", "morlaine"]:
		assert_false(HumanRules.bandits_allowed(d, _region(id), road), id + " is in noRegions")
	assert_false(HumanRules.bandits_allowed(d, {"id": "nowhere", "danger": 0}, road), "danger 0")
	assert_eq(HumanRules.pool_choice(d, region, World2Rules.TERRAIN_CODES.find("open"), "day", 0.0), "region")
	assert_eq(HumanRules.arena(d), "road")


func test_bandit_share_by_time_of_day_over_ten_thousand_rolls() -> void:
	var d: Dictionary = Data.doc("world2")
	var road: int = World2Rules.TERRAIN_CODES.find("road")
	var region: Dictionary = _region("whispering")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for phase: String in TimeOfDay.ORDER:
		var n: int = 10000
		var hits: int = 0
		for i: int in n:
			if HumanRules.pool_choice(d, region, road, phase, rng.randf()) == "bandits":
				hits += 1
		assert_almost_eq(float(hits) / n, HumanRules.share(d, phase), 0.02, phase)


func test_bandit_groups_come_from_the_danger_pool() -> void:
	var d: Dictionary = Data.doc("world2")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for danger: int in [1, 2, 3]:
		var forms: Array = HumanRules.bandits(d)["pools"][str(danger)]
		for i: int in 20:
			assert_has(forms, HumanRules.pick_bandits(d, danger, rng))
	assert_has(HumanRules.bandits(d)["intro"], HumanRules.intro(d, rng))


# --- hooligans in Ashford ------------------------------------------------------------------------------

func test_the_gang_comes_from_night_two_at_night_once_a_night() -> void:
	var f: Dictionary = {"prologue_done": true}
	assert_false(HumanRules.can_appear("ashford", 23.0, f), "night 1: not yet")
	f[ThiefRules.FLAG_DAWNS] = 1
	assert_true(HumanRules.can_appear("ashford", 23.0, f), "night 2")
	assert_true(HumanRules.can_appear("ashford", 1.0, f), "midnight")
	assert_false(HumanRules.can_appear("ashford", 12.0, f), "not by day")
	assert_false(HumanRules.can_appear("saint_jude", 23.0, f), "Ashford only")
	assert_false(HumanRules.can_appear("ashford", 23.0, {ThiefRules.FLAG_DAWNS: 3}), "after the prologue")
	f[HumanRules.FLAG_GONE] = true
	assert_false(HumanRules.can_appear("ashford", 23.0, f), "once a night")


func test_dawn_clears_the_gangs_night() -> void:
	GameState.flags = {"prologue_done": true, ThiefRules.FLAG_DAWNS: 1, HumanRules.FLAG_GONE: true}
	GameState.time_hours = 23.0
	GameState.advance_hours(3.0)
	assert_true(GameState.flag(HumanRules.FLAG_GONE), "still the same night at 02:00")
	GameState.advance_hours(5.0)
	assert_false(GameState.flag(HumanRules.FLAG_GONE), "cleared after 06:00")


func test_who_comes_each_night() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	assert_eq(HumanRules.gang_for_night(1, rng), [])
	assert_eq(HumanRules.gang_for_night(2, rng), ["hooligan", "hooligan"])
	assert_eq(HumanRules.gang_for_night(3, rng), ["hooligan", "hooligan", "brawler"])
	var seen: Dictionary = {}
	for i: int in 40:
		seen[str(HumanRules.gang_for_night(4 + i % 3, rng))] = true
	assert_eq(seen.size(), 2, "4+: either gang")


func test_bark_charge_and_talk_distances() -> void:
	var c: Dictionary = HumanRules.town_cfg()
	var warn: float = float(c["radii"]["warnUnits"])
	var charge: float = float(c["radii"]["chargeUnits"])
	assert_eq(HumanRules.approach(warn + 1, false), "")
	assert_eq(HumanRules.approach(warn + 1, true), "")
	assert_eq(HumanRules.approach(warn - 1, false), "warn")
	assert_eq(HumanRules.approach(warn - 1, true), "charge", "running at them")
	assert_eq(HumanRules.approach(charge - 1, false), "charge")
	assert_true(HumanRules.can_talk(float(c["radii"]["talkUnits"])))
	assert_false(HumanRules.can_talk(float(c["radii"]["talkUnits"]) + 1))
	assert_false(HumanRules.refuses(["hooligan", "hooligan"]))
	assert_true(HumanRules.refuses(["hooligan", "hooligan", "brawler"]), "the brawler is not done drinking")


func test_talked_home_counts_them_and_ends_the_night() -> void:
	HumanRules.talked_home(GameState, 2)
	assert_eq(int(GameState.flags[HumanRules.COUNT_SENT_HOME]), 2)
	assert_true(GameState.flag(HumanRules.FLAG_GONE))
	HumanRules.talked_home(GameState, 3)
	assert_eq(int(GameState.flags[HumanRules.COUNT_SENT_HOME]), 5)


func _ashford_at_night(flags: Dictionary) -> BakedScene:
	GameState.flags.assign(flags)
	GameState.time_hours = 23.0
	var scene: BakedScene = (load("res://scenes/explore_baked/baked_scene.tscn") as PackedScene).instantiate()
	add_child(scene)
	await scene.enter({"scene": "ashford", "spawn": "gate_south"})
	return scene


func test_the_gang_stands_outside_the_tavern_barks_and_charges() -> void:
	var scene: BakedScene = await _ashford_at_night({"prologue_done": true, ThiefRules.FLAG_DAWNS: 1, ThiefRules.FLAG_GONE: true})
	var g: TownGang = scene.gang
	assert_not_null(g, "night 2: the gang is out")
	assert_eq(g.ids, ["hooligan", "hooligan"])
	assert_eq(g.members.size(), 2)
	var c: Dictionary = HumanRules.town_cfg()
	var door: Array = scene.data["spawn"][str(c["anchor"])]
	for m: TownGang.GangMember in g.members:
		assert_true(g._clear_of_doors(m.pos()), "never in a doorway")
		assert_lt(m.pos().distance_to(Vector2(float(door[0]), float(door[1]))), 260.0, "outside the tavern")
	var m0: TownGang.GangMember = g.members[0]
	var far: Vector2 = m0.pos() + Vector2(0, 600)
	g.tick(0.1, far, false)
	assert_eq(g.last_approach, "")
	assert_eq(g.mode, TownGang.Mode.STAND)
	# Within warnUnits: a bark, not a charge; the next bark waits barkEverySec.
	var near: Vector2 = far
	for k: int in 16:
		var p: Vector2 = m0.pos() + Vector2.from_angle(TAU * k / 16.0) * 150.0
		var nd: float = float(g.nearest(p)["dist"])
		if nd > float(c["radii"]["chargeUnits"]) and nd <= float(c["radii"]["warnUnits"]):
			near = p
			break
	assert_ne(near, far, "a spot in the bark band")
	g.tick(0.1, near, false)
	assert_eq(g.last_approach, "warn")
	assert_true(g.bubble.visible, "a bark")
	assert_eq(g.mode, TownGang.Mode.STAND)
	assert_gt(g._bark_cd, float(c["barkEverySec"]) - 0.5)
	g.tick(0.1, near, false)
	assert_eq(g._bark_cd < float(c["barkEverySec"]), true, "no second bark straight away")
	# Running there: they charge.
	g.tick(0.1, near, true)
	assert_eq(g.mode, TownGang.Mode.CHARGE)
	# Contact: the brawl.
	var got: Array = []
	g.brawl.disconnect(scene._on_gang_brawl)
	g.brawl.connect(func() -> void: got.append(true))
	g.tick(0.016, m0.pos() + Vector2(8, 0), false)
	assert_eq(got, [true])
	scene.queue_free()
	await get_tree().process_frame


func test_sent_home_they_walk_off_and_are_gone() -> void:
	var scene: BakedScene = await _ashford_at_night({"prologue_done": true, ThiefRules.FLAG_DAWNS: 1, ThiefRules.FLAG_GONE: true})
	var g: TownGang = scene.gang
	assert_not_null(g)
	assert_false(g.has_brawler(), "two hooligans: they go")
	g.go_home()
	assert_eq(g.mode, TownGang.Mode.LEAVE)
	var away: Vector2 = Vector2(-9999, -9999)
	for i: int in 2000:
		if scene.gang == null:
			break
		g.tick(0.05, away, false)
	assert_null(scene.gang, "they reached a gate and are gone")
	scene.queue_free()
	await get_tree().process_frame


func test_no_gang_by_day_on_night_one_or_once_dealt_with() -> void:
	for f: Dictionary in [{"prologue_done": true}, {"prologue_done": true, ThiefRules.FLAG_DAWNS: 1, HumanRules.FLAG_GONE: true}]:
		var scene: BakedScene = await _ashford_at_night(f)
		assert_null(scene.gang, str(f))
		scene.queue_free()
		await get_tree().process_frame
	GameState.reset()
	GameState.flags = {"prologue_done": true, ThiefRules.FLAG_DAWNS: 1}
	GameState.time_hours = 12.0
	var day: BakedScene = (load("res://scenes/explore_baked/baked_scene.tscn") as PackedScene).instantiate()
	add_child(day)
	await day.enter({"scene": "ashford", "spawn": "gate_south"})
	assert_null(day.gang, "not by day")
	day.queue_free()
	await get_tree().process_frame


# --- formations and saves -------------------------------------------------------------------------------

func test_formations_put_the_shooters_and_the_brawler_behind() -> void:
	assert_eq(World2Rules.formation_slots(["hooligan", "hooligan", "brawler"]),
			{"E_front_1": "hooligan", "E_front_2": "hooligan", "E_back_1": "brawler"})
	assert_eq(World2Rules.formation_slots(["bandit", "bandit_crossbow", "bandit_crossbow"]),
			{"E_front_1": "bandit", "E_back_1": "bandit_crossbow", "E_back_2": "bandit_crossbow"})
	assert_eq(World2Rules.formation_slots(["brawler", "brawler", "brawler"]),
			{"E_back_1": "brawler", "E_back_2": "brawler", "E_front_1": "brawler"}, "the front when the back is full")
	assert_eq(World2Rules.formation_slots(["hooligan", "hooligan", "hooligan"]),
			{"E_front_1": "hooligan", "E_front_2": "hooligan", "E_back_1": "hooligan"})


func test_human_flags_survive_a_save() -> void:
	GameState.flags = {"prologue_done": true, HumanRules.FLAG_GONE: true,
		HumanRules.COUNT_SENT_HOME: 4, HumanRules.COUNT_KILLED: 1}
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	GameState.from_dict(d)
	assert_true(GameState.flag(HumanRules.FLAG_GONE))
	assert_eq(int(GameState.flags[HumanRules.COUNT_SENT_HOME]), 4)
	assert_eq(int(GameState.flags[HumanRules.COUNT_KILLED]), 1)
