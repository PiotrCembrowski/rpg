extends GutTest

const Journey = preload("res://wilderness/journey.gd")
const STEP = preload("res://recovery/recovery.tres")
const CONFIG = Journey.CONFIG


func before_each() -> void:
	GameState.reset()


func after_each() -> void:
	GameState.reset()


func test_woodland_is_opt_in_and_does_not_stack() -> void:
	var base := Data.enemies()
	var slots := {"E_front_1":"bandit","E_front_2":"bandit","E_back_1":"bandit_crossbow","E_back_2":"necromancer"}
	for i in 2:
		var state := BattleState.from_game(slots,123,false,CONFIG.bandit_overrides(base))
		var b := state.get_c("E_front_1")
		assert_eq(b.max_hp,245)
		assert_eq(b.attack,77)
		assert_eq(b.defense,14)
		assert_almost_eq(b.speed,3.8,0.0001)
		assert_eq(b.xp,18)
		assert_eq(state.get_c("E_back_1").hp,150)
		assert_ne(b.timer,state.get_c("E_front_2").timer)
		assert_false(state.get_c("E_back_2").woodland)
	var ordinary := BattleState.from_game(slots)
	assert_eq(ordinary.get_c("E_front_1").hp,288)
	assert_eq(ordinary.get_c("E_back_1").attack,84)


func test_missed_chop_has_recovery_and_does_not_break_guard() -> void:
	var state := BattleState.from_game({"E_front_1":"bandit"},12,false,CONFIG.bandit_overrides(Data.enemies()))
	var axe := state.get_c("E_front_1")
	var hero := state.get_c("aldric")
	var delay := state.rules.delay(axe.speed)
	var first := state.perform(axe,"sundering_chop",[hero.id])
	assert_true(first.any(func(e): return e.t=="windup"))
	assert_gt(axe.timer,delay)
	state.fixed_roll = 0.99
	hero.statuses.guard = {}
	var ev := state.perform(axe,"sundering_chop",[hero.id])
	assert_true(ev.any(func(e): return e.get("evaded",false)))
	assert_eq(hero.hp,hero.max_hp)
	assert_true(hero.has_status("guard"))
	assert_gt(axe.timer,delay)


func test_safe_distance_and_hostile_guarantee() -> void:
	var clock := Journey.new({"steps":0},5)
	assert_false(clock.travel(0,1,true))
	assert_false(clock.travel(STEP.step_distance*CONFIG.minimum_safe_steps,1,true))
	assert_true(clock.travel(STEP.step_distance,1,true))
	clock.memory.steps = CONFIG.maximum_encounter_free_steps-1
	assert_false(clock.travel(STEP.step_distance,0,true))
	assert_false(clock.travel(STEP.step_distance,1e-12,false))
	assert_true(clock.travel(STEP.step_distance,1e-12,true))


func test_save_keeps_partial_distance_rng_and_last_party() -> void:
	var clock := Journey.new(GameState.wilderness,5928)
	clock.travel(STEP.step_distance*3.25,0.02,true)
	clock.remember(["skeleton","zombie"])
	clock.remember(["zombie","skeleton"])
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	assert_true(GameState.from_dict(snapshot))
	var restored := Journey.new(GameState.wilderness,77)
	assert_eq(restored.walked,clock.walked)
	assert_eq(restored.random.state,clock.random.state)
	assert_eq(int(restored.memory.repeat),2)
	for i in 50:
		assert_eq(restored.travel(5,0.1,true),clock.travel(5,0.1,true))


func test_frequency_independent_of_chunk_size_and_check_interval() -> void:
	var a := Journey.new({},109)
	var b := Journey.new({},109)
	for i in 100:
		var hit := false
		for j in 8:
			hit = b.travel(STEP.step_distance/8,0.05,true) or hit
		assert_eq(a.travel(STEP.step_distance,0.05,true),hit)
	var c := Journey.new({"steps":100},43)
	c.balance = CONFIG.duplicate()
	c.balance.encounter_check_interval_steps = 20
	assert_false(c.travel(19*STEP.step_distance,0.01,true))
	assert_almost_eq(float(c.memory.hazard),1-pow(0.99,19),0.00001)


func test_day_night_danger_and_safe_regions() -> void:
	var data := Data.doc("world2")
	var clock := Journey.new({},17)
	var zone := {"danger":2}
	var forest := World2Rules.code_of("forest")
	var day := clock.risk(data,zone,forest,false,12,1)
	assert_gt(day,clock.risk(data,zone,World2Rules.code_of("road"),false,12,1))
	assert_gt(clock.risk(data,zone,forest,false,23,1),day)
	assert_eq(clock.risk(data,{"danger":0},forest,true,23,1),0.0)
	assert_eq(clock.risk(data,zone,forest,false,12,0),0.0)


func test_forest_progression_and_history() -> void:
	var clock := Journey.new({},113)
	for level in [1,3,5,8,11]:
		var good := true
		for i in 250:
			var group := clock.forest(level,3,i%2==0)
			clock.remember(group)
			good = good and clock.memory.repeat<=2 and group.size()<=4
			good = good and group.all(func(id): return Data.enemies().has(id))
			if level<=2:
				good = good and group.size()<=2 and not group.has("wraith")
			if level<5:
				good = good and not group.has("bandit_crossbow")
			if level>=8:
				good = good and group.size()>=3
		assert_true(good,"level %d"%level)


func test_battle_only_modifies_random_woodland_bandits() -> void:
	for woods in [false,true]:
		var place: BattlePlace = preload("res://scenes/battle/battle.tscn").instantiate()
		add_child_autofree(place)
		place.enter({"battle":{"enemies":["bandit","bandit_crossbow"]},"active":"aldric","ui":false,
			"wilderness":woods,"woodland":true})
		var state := place.state
		var b := state.get_c("E_front_1")
		assert_eq(b.woodland,woods)
		var ev := state.perform(b,"sundering_chop",["aldric"])
		var warning := place.timelines.build(b.id,"sundering_chop",["aldric"],ev)
		assert_eq(warning.length_ms,1100.0 if woods else 900.0)
		warning.seek(1200)
		state.fixed_roll = 0.999
		var strike := state.perform(b,"sundering_chop",["aldric"])
		place.timelines.build(b.id,"sundering_chop",["aldric"],strike).seek(1200)
		assert_eq(strike.any(func(e): return e.get("evaded",false)),woods)
