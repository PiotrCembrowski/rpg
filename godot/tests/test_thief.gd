extends GutTest
## The Thief (thief prompt §5): a human, so the holy-only skills do nothing to him and the Rite
## finds nothing to cast out (its Devotion comes back); Pilfer, defeat and escape with the
## stolen items; Smoke and Run and what breaks it; mercy; dazzled; Hidden Blade and Brace; the
## ambush; when and where he walks; his vision; the candlestick and its quest.

const ONE: Dictionary = {"E_front_1": "thief"}
const THREE: Dictionary = {"E_front_1": "thief", "E_front_2": "thief", "E_back_1": "thief"}

var r: BattleRules


func before_each() -> void:
	GameState.reset()
	r = BattleRules.from_data()


func after_each() -> void:
	GameState.reset()


func _battle(slots: Dictionary = ONE, seed_value: int = 7, ambush: bool = false) -> BattleState:
	var s := BattleState.from_game(slots, seed_value, ambush)
	s.fixed_variance = 1.0
	s.crits = false
	return s


func _first(ev: Array[Dictionary], t: String) -> Dictionary:
	for e: Dictionary in ev:
		if e.get("t", "") == t:
			return e
	return {}


func _thief(s: BattleState, slot: String = "E_front_1") -> Combatant:
	return s.get_c(slot)


# --- data ----------------------------------------------------------------------------------

func test_thief_data_is_human_and_valid() -> void:
	var t: Dictionary = Data.enemies()["thief"]
	assert_false(bool(t["unholy"]), "the Thief is not unholy")
	assert_has(t["tags"], "human")
	assert_eq([int(t["hp"]), int(t["attack"]), int(t["defense"]), int(t["speed"]), int(t["xp"])].size(), 5)
	assert_eq(BattleData.validate_docs(Data), PackedStringArray())
	assert_eq(ThiefData.validate_doc(Data), PackedStringArray())
	assert_true(Data.battle_sprites()["sprites"].has("thief"))
	assert_true(r.balance["statuses"].has("dazzled"))
	assert_eq(str(r.balance["statuses"]["dazzled"]["kind"]), "physical")
	assert_has(ThiefData.key_item_ids(Data.items()), "chapel_silver_candlestick")


# --- holy on the living ----------------------------------------------------------------------

func test_holy_only_skills_do_nothing_to_the_living() -> void:
	var s := _battle()
	var mal: Combatant = s.get_c("malachai")
	mal.res = mal.res_max
	var smite: Dictionary = s.hero_skill(mal, "smite")
	assert_true(s.valid_targets(mal, smite).is_empty(), "Holy Water has no target among the living")
	assert_eq(s.can_use(mal, smite), {"ok": false, "reason": BattleState.REASON_LIVING})
	var wrath: Dictionary = s.hero_skill(mal, "wrath_of_heaven")
	assert_eq(BattleState.holy_reason(wrath, _thief(s)), BattleState.REASON_LIVING)
	# The menu row says why.
	var ui := BattleUI.new()
	ui.state = s
	var row: Dictionary = ui._skill_row(mal, smite)
	assert_false(bool(row["on"]))
	assert_string_contains(str(row["desc"]), Data.text("battle.reason.living"))
	ui.free()


func test_oath_strike_gets_no_undead_bonus_on_him() -> void:
	var dmg: Array[int] = []
	for undead: bool in [false, true]:
		var s := _battle()
		var al: Combatant = s.get_c("aldric")
		al.res = al.res_max
		_thief(s).unholy = undead
		_thief(s).max_hp = 999
		_thief(s).hp = 999
		var ev: Array[Dictionary] = s.perform(al, "oath_strike", ["E_front_1"])
		dmg.append(int(_first(ev, "damage")["amount"]))
	assert_lt(dmg[0], dmg[1], "vsUndead only on the undead")


func test_exorcism_on_a_living_man_refunds_the_devotion() -> void:
	var s := _battle()
	var mal: Combatant = s.get_c("malachai")
	mal.res = mal.res_max
	var sk: Dictionary = s.hero_skill(mal, "exorcism")
	assert_has(s.valid_targets(mal, sk), _thief(s), "the Rite may be tried on him")
	var before: int = mal.res
	var hp0: int = _thief(s).hp
	var ev: Array[Dictionary] = s.perform(mal, "exorcism", ["E_front_1"])
	assert_eq(str(_first(ev, "no_effect").get("reason", "")), BattleState.REASON_NOT_POSSESSED)
	assert_false(_first(ev, "refund").is_empty())
	assert_eq(mal.res, before, "the cost comes back")
	assert_eq(_thief(s).hp, hp0)
	assert_null(s.active, "the turn is spent")


# --- Pilfer ------------------------------------------------------------------------------------

func test_pilfer_takes_one_consumable() -> void:
	var s := _battle()
	s.inventory = {"health_potion": 2}
	var t: Combatant = _thief(s)
	var ev: Array[Dictionary] = s.perform(t, "pilfer", ["aldric"])
	var st: Dictionary = _first(ev, "steal")
	assert_eq(str(st.get("item", "")), "health_potion")
	assert_eq(int(s.inventory["health_potion"]), 1)
	assert_eq(t.loot, ["health_potion"] as Array[String])
	assert_false(_first(ev, "damage").is_empty(), "a light cut with it")


func test_pilfer_falls_back_on_an_empty_bag_and_stops_at_two() -> void:
	var s := _battle()
	var t: Combatant = _thief(s)
	s.inventory = {}
	var ev: Array[Dictionary] = s.perform(t, "pilfer", ["aldric"])
	assert_eq(str(_first(ev, "use")["skill"]), "quick_cut", "an empty bag: Quick Cut")
	assert_true(_first(ev, "steal").is_empty())
	s.inventory = {"health_potion": 5}
	t.loot.assign(["health_potion", "health_potion"])
	ev = s.perform(t, "pilfer", ["aldric"])
	assert_eq(str(_first(ev, "use")["skill"]), "quick_cut", "hands full: Quick Cut")
	assert_eq(int(s.inventory["health_potion"]), 5)
	assert_eq(t.loot.size(), 2)


func test_key_items_are_never_stolen() -> void:
	var s := _battle()
	s.inventory = {"chapel_silver_candlestick": 1}
	assert_true(s.stealable().is_empty())


# --- defeat, escape -------------------------------------------------------------------------------

func test_defeat_returns_his_items() -> void:
	var s := _battle()
	s.inventory = {"health_potion": 1}
	var t: Combatant = _thief(s)
	s.perform(t, "pilfer", ["aldric"])
	assert_eq(int(s.inventory.get("health_potion", 0)), 0)
	t.hp = 1
	var ev: Array[Dictionary] = s.perform(s.get_c("aldric"), "attack", ["E_front_1"])
	assert_eq(_first(ev, "recovered").get("items", []), ["health_potion"] as Array[String])
	assert_eq(int(s.inventory["health_potion"]), 1)
	assert_eq(s.outcome, "win")
	assert_eq(s.xp_total, int(Data.enemies()["thief"]["xp"]))


func test_escape_loses_the_items_and_gives_no_exp() -> void:
	var s := _battle()
	s.inventory = {"health_potion": 1}
	var t: Combatant = _thief(s)
	s.perform(t, "pilfer", ["aldric"])
	assert_true(EnemyAI.wants_to_flee(t), "holding loot: he runs")
	assert_eq(str(s.decide(t)["skill"]), BattleState.SMOKE_AND_RUN)
	var ev: Array[Dictionary] = s.perform(t, BattleState.SMOKE_AND_RUN)
	assert_false(_first(ev, "flee_windup").is_empty())
	assert_true(t.has_status("fleeing"))
	assert_true(t.alive(), "still here after the wind-up")
	ev = s.perform(t, BattleState.SMOKE_AND_RUN)
	assert_eq(_first(ev, "escaped").get("items", []), ["health_potion"] as Array[String])
	assert_eq(t.left, "escaped")
	assert_eq(s.outcome, "escaped", "the last one ran: The Thief escaped")
	assert_eq(s.xp_total, 0)
	assert_eq(int(s.inventory.get("health_potion", 0)), 0, "lost")


# --- Smoke and Run ------------------------------------------------------------------------------

func test_flee_starts_with_loot_or_low_hp() -> void:
	var s := _battle()
	var t: Combatant = _thief(s)
	assert_false(EnemyAI.wants_to_flee(t), "full HP, empty hands")
	t.hp = int(floor(t.max_hp * 0.36))
	assert_false(EnemyAI.wants_to_flee(t))
	t.hp = int(floor(t.max_hp * 0.35))
	assert_true(EnemyAI.wants_to_flee(t), "at 35%")
	t.hp = t.max_hp
	t.loot.assign(["antidote"])
	assert_true(EnemyAI.wants_to_flee(t), "holding loot")


func test_pinning_shot_stun_and_domination_break_the_windup() -> void:
	var s := _battle()
	var t: Combatant = _thief(s)
	t.max_hp = 999
	t.hp = 999
	t.loot.assign(["antidote"])
	s.perform(t, BattleState.SMOKE_AND_RUN)
	assert_true(t.has_status("fleeing"))
	var el: Combatant = s.get_c("elira")
	el.res = el.res_max
	var ev: Array[Dictionary] = s.perform(el, "pinning_shot", ["E_front_1"])
	assert_false(t.has_status("fleeing"), "Pinning Shot breaks it")
	assert_true(bool(_first(ev, "interrupted").get("flee", false)))
	assert_true(t.alive() and t.left.is_empty(), "he lost the wind-up, not the battle")
	assert_eq(str(s.decide(t)["skill"]), BattleState.SMOKE_AND_RUN, "he may try again")
	for how: String in ["stunned", "dominated"]:
		s.perform(t, BattleState.SMOKE_AND_RUN)
		assert_true(t.has_status("fleeing"))
		var ev2: Array[Dictionary] = []
		s._status_on(t, how, {"turns": 1}, ev2)
		assert_false(t.has_status("fleeing"), how + " breaks it")
		s._status_off(t, how, ev2)


# --- mercy ----------------------------------------------------------------------------------------

func test_mercy_fires_once_at_twenty_percent_before_fleeing() -> void:
	var s := _battle()
	var t: Combatant = _thief(s)
	t.loot.assign(["antidote"])
	t.hp = int(floor(t.max_hp * 0.21))
	assert_eq(str(s.decide(t)["skill"]), BattleState.SMOKE_AND_RUN, "above 20%: he runs")
	t.hp = int(floor(t.max_hp * 0.2))
	assert_eq(str(s.decide(t)["skill"]), BattleState.BEG, "at 20%: he begs, before running")
	var ev: Array[Dictionary] = s.perform(t, BattleState.BEG)
	assert_eq(str(_first(ev, "beg")["chooser"]), "aldric")
	assert_eq(s.pending_mercy, t.id)
	assert_true(t.begged)
	s.pending_mercy = ""
	assert_eq(str(s.decide(t)["skill"]), BattleState.SMOKE_AND_RUN, "only once")


func test_mercy_chooser_falls_to_the_first_standing_hero() -> void:
	var s := _battle()
	s.get_c("aldric").hp = 0
	var who: Combatant = s.mercy_chooser()
	assert_not_null(who)
	assert_ne(who.id, "aldric")
	assert_true(who.alive())


func test_spare_returns_the_items_and_gives_no_exp() -> void:
	var s := _battle()
	s.inventory = {"health_potion": 1}
	var t: Combatant = _thief(s)
	s.perform(t, "pilfer", ["aldric"])
	t.hp = int(floor(t.max_hp * 0.2))
	s.perform(t, BattleState.BEG)
	var ev: Array[Dictionary] = s.resolve_mercy(true)
	assert_eq(_first(ev, "mercy_spared").get("items", []), ["health_potion"] as Array[String])
	assert_eq(int(s.inventory["health_potion"]), 1)
	assert_eq(t.left, "spared")
	assert_eq(s.outcome, "win")
	assert_eq(s.xp_total, 0)
	assert_eq(s.pending_mercy, "")
	ThiefRules.after_battle(s, GameState)
	assert_eq(int(GameState.flags.get(ThiefRules.COUNT_SPARED, 0)), 1)
	assert_true(GameState.flag(ThiefRules.FLAG_RETURNED_BY_THIEF))
	assert_false(GameState.has_item(ThiefRules.key_item()), "he takes it back himself")
	assert_true(GameState.flag(ThiefRules.FLAG_GONE))


func test_finish_kills_him_with_exp() -> void:
	var s := _battle()
	var t: Combatant = _thief(s)
	t.hp = int(floor(t.max_hp * 0.2))
	s.perform(t, BattleState.BEG)
	var ev: Array[Dictionary] = s.resolve_mercy(false)
	assert_eq(str(_first(ev, "mercy_finish")["by"]), "aldric")
	assert_false(_first(ev, "death").is_empty())
	assert_eq(t.hp, 0)
	assert_eq(s.outcome, "win")
	assert_eq(s.xp_total, int(Data.enemies()["thief"]["xp"]))
	var lines: Array[String] = ThiefRules.after_battle(s, GameState)
	assert_eq(int(GameState.flags.get(ThiefRules.COUNT_KILLED, 0)), 1)
	assert_true(GameState.has_item(ThiefRules.key_item()), "the candlestick is found on him")
	assert_eq(lines, ["Found: Silver Candlestick"] as Array[String])


# --- dazzled, Hidden Blade ---------------------------------------------------------------------------

func test_dazzled_delays_the_next_turn_whatever_the_faith() -> void:
	var s := _battle()
	var al: Combatant = s.get_c("aldric")
	al.faith_base = 60
	var t0: float = al.timer
	var t: Combatant = _thief(s)
	var ev: Array[Dictionary] = s.perform(t, "lantern_flash", ["aldric"])
	assert_true(al.has_status("dazzled"), "Faith does not resist a physical flash")
	var pct: float = float(r.balance["statuses"]["dazzled"]["delayPct"]) / 100.0
	assert_almost_eq(al.timer - t0, r.delay(al.speed) * pct, 1e-4)
	assert_eq(str(_first(ev, "status_on")["status"]), "dazzled")
	# Ends after his next turn.
	s.pass_turn(al)
	assert_false(al.has_status("dazzled"))
	# Cooldown: two of the Thief's own turns before he can flash again.
	for k: int in 2:
		var choices: Array = t.actions.filter(func(x: Dictionary) -> bool: return int(t.cooldowns.get(str(x["id"]), 0)) <= 0)
		assert_false(choices.any(func(x: Dictionary) -> bool: return x["id"] == "lantern_flash"), "cooling down %d" % k)
		s.pass_turn(t)
	assert_eq(int(t.cooldowns.get("lantern_flash", 0)), 0)


func test_hidden_blade_aims_at_the_back_row_and_brace_takes_it() -> void:
	var s := _battle()
	var t: Combatant = _thief(s)
	var blade: Dictionary = s.enemy_action(t, "hidden_blade")
	assert_true(bool(blade.get("prefersBackRow", false)))
	assert_eq(str(blade["type"]), "pierce")
	var back: Combatant = null
	for h: Combatant in s.heroes(true):
		if not s.is_front(h):
			back = h
	assert_not_null(back)
	var gar: Combatant = s.get_c("garron")
	gar.res = gar.res_max
	s.perform(gar, "brace", [back.id])
	assert_true(back.has_status("braced"))
	var ev: Array[Dictionary] = s.perform(t, "hidden_blade", [back.id])
	assert_eq(str(_first(ev, "redirect").get("to", "")), "garron")
	assert_eq(str(_first(ev, "damage")["target"]), "garron")


# --- ambush ----------------------------------------------------------------------------------------

func test_ambush_gives_every_hero_the_first_turns() -> void:
	for seed_value: int in [1, 2, 3, 4, 5]:
		var s := _battle(THREE, seed_value, true)
		var n: int = s.heroes(true).size()
		var first: Array[String] = []
		for i: int in n:
			var turn: Dictionary = s.next_turn()
			var a: Combatant = turn["actor"]
			assert_true(a.is_hero(), "turn %d is a hero's (seed %d)" % [i, seed_value])
			first.append(a.id)
			s.pass_turn(a)
		assert_eq(first.size(), n)
	# Without the ambush the thieves (speed 8) do not wait for everyone.
	var plain := _battle(THREE, 1, false)
	var any_enemy: bool = false
	for i: int in plain.heroes(true).size():
		var a2: Combatant = plain.next_turn()["actor"]
		any_enemy = any_enemy or not a2.is_hero()
		plain.pass_turn(a2)
	assert_true(any_enemy)


# --- the town -----------------------------------------------------------------------------------

func test_he_appears_only_at_night_in_ashford_after_the_prologue() -> void:
	var f: Dictionary = {"prologue_done": true}
	assert_true(ThiefRules.can_appear("ashford", 22.0, f))
	assert_true(ThiefRules.can_appear("ashford", 3.0, f), "midnight")
	assert_false(ThiefRules.can_appear("ashford", 12.0, f), "day")
	assert_false(ThiefRules.can_appear("ashford", 19.0, f), "dusk")
	assert_false(ThiefRules.can_appear("tavern", 22.0, f))
	assert_false(ThiefRules.can_appear("ashford", 22.0, {}), "before the prologue")
	f[ThiefRules.FLAG_GONE] = true
	assert_false(ThiefRules.can_appear("ashford", 22.0, f), "once per night")


func test_dawn_clears_the_night_and_counts_it() -> void:
	GameState.flags = {"prologue_done": true, ThiefRules.FLAG_GONE: true}
	GameState.time_hours = 22.0
	assert_eq(ThiefRules.night_index(GameState.flags), 1)
	GameState.advance_hours(4.0)  # 02:00
	assert_true(GameState.flag(ThiefRules.FLAG_GONE), "still the same night")
	GameState.advance_hours(5.0)  # 07:00
	assert_false(GameState.flag(ThiefRules.FLAG_GONE))
	assert_eq(ThiefRules.night_index(GameState.flags), 2)
	GameState.rest_until_morning()  # a full day to the next 06:00
	assert_eq(ThiefRules.night_index(GameState.flags), 3)
	assert_eq(ThiefRules.dawns_between(5.0, 2.0), 1)
	assert_eq(ThiefRules.dawns_between(7.0, 22.0), 0)
	assert_eq(ThiefRules.dawns_between(7.0, 48.0), 2)


func test_group_size_follows_the_night() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen: Dictionary = {}
	for night: int in [1, 2, 3, 7]:
		seen[night] = {}
		for i: int in 200:
			seen[night][ThiefRules.group_size(night, rng)] = true
	assert_eq(seen[1].keys(), [1])
	assert_eq(seen[2].keys().size(), 2)
	assert_true(seen[3].has(2) and seen[3].has(3) and not seen[3].has(1))
	assert_eq(seen[7].keys().size(), 2, "the last row holds for later nights")


func test_vision_is_blocked_by_walls_and_clear_in_the_open() -> void:
	var lines: Array[String] = []
	for y: int in 20:
		var row: String = ""
		for x: int in 60:
			row += "#" if x == 30 and y < 15 else "."
		lines.append(row)
	var g := BakedRules.WalkGrid.from_rows(lines, 8.0)
	var me := Vector2(100, 40)
	var east := Vector2(1, 0)
	assert_true(ThiefRules.sees(me, east, Vector2(200, 40), g), "open street ahead")
	assert_false(ThiefRules.sees(me, east, Vector2(300, 40), g), "a wall between")
	assert_true(ThiefRules.sees(me, east, Vector2(300, 140), g) == ThiefRules.line_clear(me, Vector2(300, 140), g))
	assert_false(ThiefRules.sees(me, east, Vector2(20, 40), g), "behind him")
	assert_false(ThiefRules.sees(me, east, Vector2(100 + 400, 40), BakedRules.WalkGrid.from_rows([".".repeat(80)], 8.0)), "out of range")
	assert_false(ThiefRules.sees(me, east, Vector2(100, 120), g), "90° off: outside the 100° cone")
	assert_true(ThiefRules.sees(me, east, Vector2(160, 70), g), "inside the cone")


func test_town_thief_walks_spots_and_is_caught() -> void:
	GameState.flags = {"prologue_done": true}
	GameState.time_hours = 23.0
	var scene: BakedScene = (load("res://scenes/explore_baked/baked_scene.tscn") as PackedScene).instantiate()
	add_child(scene)
	await scene.enter({"scene": "ashford", "spawn": "gate_south"})
	var th: TownThief = scene.thief
	assert_not_null(th, "he walks at night")
	assert_lt(th.walk_speed(), BakedRules.WALK_SPEED)
	assert_lt(th.flee_speed(), BakedRules.WALK_SPEED * BakedRules.RUN_FACTOR, "Aldric's run is faster")
	assert_false(th.path.is_empty(), "a path on the walk grid")
	var far := Vector2(scene.hero.sim.x, scene.hero.sim.y)
	var p0: Vector2 = th.pos()
	for i: int in 30:
		th.tick(0.1, far)
	assert_gt(th.pos().distance_to(p0), 1.0, "he moves along the route")
	# Spotted: lantern, then off to a gate.
	th.spot()
	assert_eq(th.mode, TownThief.Mode.SPOTTED)
	assert_eq(th.sprite.texture, load(str(ThiefRules.cfg()["sprites"]["spotted"])))
	for i: int in 8:
		th.tick(0.1, far)
	assert_eq(th.mode, TownThief.Mode.FLEE)
	# Caught while fleeing: a normal start.
	var got: Array = []
	th.caught.connect(func(unseen: bool) -> void: got.append(unseen))
	scene.thief.caught.disconnect(scene._on_thief_caught)
	th.tick(0.016, th.pos() + Vector2(10, 0))
	assert_eq(got, [false])
	scene.queue_free()
	await get_tree().process_frame


func test_no_thief_by_day_or_once_he_is_gone() -> void:
	GameState.flags = {"prologue_done": true}
	GameState.time_hours = 12.0
	var scene: BakedScene = (load("res://scenes/explore_baked/baked_scene.tscn") as PackedScene).instantiate()
	add_child(scene)
	await scene.enter({"scene": "ashford", "spawn": "gate_south"})
	assert_null(scene.thief)
	scene.queue_free()
	await get_tree().process_frame


# --- the candlestick ---------------------------------------------------------------------------------

func test_the_candlestick_drops_once_and_its_return_ends_the_quest() -> void:
	var holy0: int = int(GameState.inventory.get("holy_water", 0))
	for k: int in 2:
		var s := _battle()
		_thief(s).hp = 0
		s._die(_thief(s), [] as Array[Dictionary])
		s._check_outcome([] as Array[Dictionary])
		ThiefRules.after_battle(s, GameState)
		GameState.flags.erase(ThiefRules.FLAG_GONE)
	assert_eq(int(GameState.inventory.get(ThiefRules.key_item(), 0)), 1, "only one ever exists")
	assert_eq(str(GameState.quests["q_stolen_silver"]["state"]), "active", "starts with it in the bag")
	var line: String = ThiefRules.return_candlestick(GameState, true)
	assert_string_contains(line, "Malachai")
	assert_false(GameState.has_item(ThiefRules.key_item()))
	assert_true(GameState.flag(ThiefRules.FLAG_RETURNED))
	assert_eq(str(GameState.quests["q_stolen_silver"]["state"]), "done")
	assert_eq(int(GameState.inventory.get("holy_water", 0)), holy0 + 2, "2 Holy Water")
	assert_eq(ThiefRules.return_candlestick(GameState, true), "", "nothing more to return")


func test_a_spared_thief_returns_it_himself() -> void:
	var holy0: int = int(GameState.inventory.get("holy_water", 0))
	GameState.flags[ThiefRules.FLAG_CANDLESTICK] = true
	GameState.flags[ThiefRules.FLAG_RETURNED_BY_THIEF] = true
	var line: String = ThiefRules.return_candlestick(GameState, false)
	assert_string_contains(line, "sacristy")
	assert_string_contains(line.to_lower(), "mercy")
	assert_eq(str(GameState.quests["q_stolen_silver"]["state"]), "done")
	assert_eq(int(GameState.inventory.get("holy_water", 0)), holy0 + 2)


func test_thief_state_survives_a_save() -> void:
	GameState.flags = {"prologue_done": true, ThiefRules.FLAG_DAWNS: 2, ThiefRules.COUNT_SPARED: 1,
		ThiefRules.FLAG_GONE: true, ThiefRules.FLAG_CANDLESTICK: true}
	GameState.give_item(ThiefRules.key_item())
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	GameState.from_dict(d)
	assert_eq(ThiefRules.night_index(GameState.flags), 3)
	assert_eq(int(GameState.flags[ThiefRules.COUNT_SPARED]), 1)
	assert_true(GameState.flag(ThiefRules.FLAG_GONE))
	assert_true(GameState.has_item(ThiefRules.key_item()))
	assert_eq(str(GameState.quests["q_stolen_silver"]["state"]), "active")
