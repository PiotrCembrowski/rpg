extends GutTest
## Consumables: potions, Holy Water, Antidote, Purification Elixir — effects, the temporary
## Faith and resistance modifier, durations, the pack (stacks, saves, use outside battle),
## the battle command, data validation.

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
	s.inventory = {"health_potion": 3, "greater_health_potion": 2, "holy_water": 2, "greater_holy_water": 1,
			"antidote": 2, "purification_elixir": 2, "smelling_salts": 1}
	return s


## A use with the battle's own checks; asserts it was accepted.
func _use(s: BattleState, user: String, item: String, target: String) -> Array[Dictionary]:
	var ok: Dictionary = s.can_use_item(s.get_c(user), item, [target])
	assert_true(ok["ok"], "%s on %s: %s" % [item, target, ok["reason"]])
	return s.perform(s.get_c(user), "item:" + item, [target])


func _cfg(id: String) -> Dictionary:
	return Data.balance()["consumables"][id]


# --- data --------------------------------------------------------------------------------

func test_consumable_data_validates() -> void:
	assert_eq(ItemBook.validate_doc(Data), PackedStringArray())


func test_balance_json_holds_the_numbers() -> void:
	assert_eq(int(_cfg("health_potion")["healing"]), 50)
	assert_eq(int(_cfg("greater_health_potion")["healing"]), 100)
	assert_eq(int(_cfg("holy_water")["faithBonus"]), 3)
	assert_almost_eq(float(_cfg("holy_water")["magicResistanceBonus"]), 0.15, 1e-9)
	assert_eq(int(_cfg("holy_water")["duration"]), 3)
	assert_eq(int(_cfg("greater_holy_water")["faithBonus"]), 5)
	assert_almost_eq(float(_cfg("greater_holy_water")["magicResistanceBonus"]), 0.25, 1e-9)
	assert_eq(int(_cfg("greater_holy_water")["duration"]), 4)
	assert_eq(_cfg("antidote")["removesStatus"], ["poison"])
	assert_eq(int(_cfg("purification_elixir")["corruptionReduction"]), 15)
	var book := ItemBook.from_data()
	for id: String in ["health_potion", "greater_health_potion", "holy_water", "greater_holy_water", "antidote", "purification_elixir"]:
		assert_eq(book.max_stack(id), 20, id)
		assert_true(book.usable_in_combat(id), id)
	assert_false(book.usable_outside("holy_water"))
	assert_false(book.usable_outside("greater_holy_water"))
	assert_true(book.usable_outside("health_potion"))
	assert_true(book.usable_outside("antidote"))
	assert_true(book.usable_outside("purification_elixir"))
	assert_eq(book.rarity("health_potion"), "common")
	assert_eq(book.rarity("antidote"), "common")
	assert_eq(book.rarity("holy_water"), "uncommon")
	assert_eq(book.rarity("greater_health_potion"), "uncommon")
	assert_eq(book.rarity("greater_holy_water"), "rare")
	assert_eq(book.rarity("purification_elixir"), "rare")
	assert_eq(book.category("holy_water"), "protection")
	assert_eq(book.category("purification_elixir"), "purification")
	assert_eq(book.category("antidote"), "healing")


func test_bad_consumable_data_is_reported() -> void:
	var items: Dictionary = Data.items().duplicate(true)
	var bal: Dictionary = Data.balance().duplicate(true)
	bal["consumables"]["holy_water"]["magicResistanceBonus"] = 15
	bal["consumables"]["holy_water"]["usableOutsideCombat"] = true
	bal["consumables"].erase("antidote")
	bal["consumables"]["health_potion"]["heal"] = 10
	items["consumables"][0]["rarity"] = "legendary"
	var errs: String = "\n".join(ItemBook.validate(items, bal, "items.json", "balance.json"))
	assert_string_contains(errs, "balance.json: consumables.holy_water.magicResistanceBonus")
	assert_string_contains(errs, "balance.json: consumables.holy_water.usableOutsideCombat")
	assert_string_contains(errs, "balance.json: consumables.antidote: missing")
	assert_string_contains(errs, "consumables.health_potion.heal: unknown key")
	assert_string_contains(errs, "items.json: consumables[0].rarity")


func test_effect_text_comes_from_the_numbers() -> void:
	var book := ItemBook.from_data()
	assert_eq(ItemBook.effect_text(book.def("health_potion")), "Restores 50 HP.")
	assert_eq(ItemBook.effect_text(book.def("greater_health_potion")), "Restores 100 HP.")
	assert_eq(ItemBook.effect_text(book.def("holy_water")),
			"Temporarily increases Faith by 3 and magic resistance by 15% for 3 turns.")
	assert_eq(ItemBook.effect_text(book.def("greater_holy_water")),
			"Temporarily increases Faith by 5 and magic resistance by 25% for 4 turns.")
	assert_eq(ItemBook.effect_text(book.def("antidote")), "Removes Poison.")
	assert_eq(ItemBook.effect_text(book.def("purification_elixir")), "Reduces Corruption by 15.")


func test_every_consumable_has_an_icon() -> void:
	var book := ItemBook.from_data()
	for id: String in book.ids():
		var tex: Texture2D = ItemBook.icon(book.def(id))
		assert_not_null(tex, id)
		if tex != null:
			assert_eq(tex.get_size(), Vector2(16, 16), id)


# --- healing -----------------------------------------------------------------------------

func test_health_potion_restores_exactly_50() -> void:
	var s := _demo()
	var g: Combatant = s.get_c("garron")
	g.hp = g.max_hp - 80
	_use(s, "elira", "health_potion", "garron")
	assert_eq(g.hp, g.max_hp - 30)


func test_greater_health_potion_restores_exactly_100() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	a.hp = a.max_hp - 150
	_use(s, "elira", "greater_health_potion", "aldric")
	assert_eq(a.hp, a.max_hp - 50)


func test_healing_never_exceeds_max_hp() -> void:
	var s := _demo()
	var g: Combatant = s.get_c("garron")
	g.hp = g.max_hp - 20
	var ev: Array[Dictionary] = _use(s, "elira", "greater_health_potion", "garron")
	assert_eq(g.hp, g.max_hp)
	for e: Dictionary in ev:
		if e["t"] == "heal":
			assert_eq(int(e["amount"]), 20, "RestoredHP = min(healing, MaxHP − HP)")


func test_potions_cannot_revive_or_target_the_unhurt() -> void:
	var s := _demo()
	var g: Combatant = s.get_c("garron")
	g.hp = 0
	assert_false(s.item_targets("health_potion").has(g), "a fallen hero is no potion target")
	assert_eq(s.can_use_item(s.get_c("elira"), "health_potion", ["garron"])["reason"], "target")
	assert_eq(s.perform(s.get_c("elira"), "item:health_potion", ["garron"]), [] as Array[Dictionary])
	assert_eq(g.hp, 0)
	assert_eq(int(s.inventory["health_potion"]), 3)
	assert_false(s.item_targets("health_potion").has(s.get_c("aldric")), "Aldric is at full HP")
	# Smelling Salts are the revive.
	_use(s, "elira", "smelling_salts", "garron")
	assert_eq(g.hp, int(g.max_hp * 0.25))


# --- Holy Water ----------------------------------------------------------------------------

func test_holy_water_raises_effective_faith_only_temporarily() -> void:
	var s := _demo()
	var m: Combatant = s.get_c("malachai")
	var base: int = m.faith_base
	var before: int = s.current_faith(m)
	_use(s, "elira", "holy_water", "malachai")
	assert_eq(s.current_faith(m), before + 3)
	assert_eq(m.faith_base, base, "the original Faith rating is untouched")
	var parts: Array = s.faith_parts(m).map(func(p: Dictionary) -> String: return str(p["source"]))
	assert_true(parts.has("holy_water"))
	assert_true(m.has_status("holy_water"))
	for i: int in 3:
		s.pass_turn(m)
	assert_false(m.has_status("holy_water"))
	assert_eq(s.current_faith(m), before, "Faith returns to normal when it expires")
	var party: Dictionary = GameState.party.duplicate(true)
	s.write_back(party, {})
	assert_eq(int(party["malachai"]["faith_base"]), base, "nothing permanent is saved")


func test_holy_water_resistance_is_added_after_the_faith_formula() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	_use(s, "elira", "holy_water", "aldric")
	var f: int = s.current_faith(a)
	var expected: float = minf(0.8, float(f) / (f + 12.0) + 0.15)
	assert_almost_eq(s.magic_resist_of(a), expected, 1e-9)
	assert_almost_eq(s.magic_resist_bonus(a), 0.15, 1e-9, "+15 percentage points, not ×1.15")
	# Not applied twice: Faith already carries the +3, the bonus adds 0.15 once.
	assert_almost_eq(s.magic_resist_of(a) - r.magic_resist(f), 0.15, 1e-9)


func test_magic_resistance_never_exceeds_80_percent() -> void:
	var s := _demo()
	var m: Combatant = s.get_c("malachai")
	m.faith_base = 40  # 43 / 55 = 0.78 before the bonus
	_use(s, "elira", "greater_holy_water", "malachai")
	assert_almost_eq(s.magic_resist_of(m), 0.8, 1e-9)
	assert_almost_eq(r.magic_resist(100.0, 0.9), 0.8, 1e-9)
	assert_almost_eq(r.magic_resist(0.0, 0.15), 0.15, 1e-9, "a bonus works at 0 Faith, never immunity")


func test_holy_water_cuts_magic_damage_but_not_physical() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var wraith: Combatant = s.get_c("E_back_1")
	var ghoul: Combatant = s.get_c("E_front_1")
	var hp0: int = a.hp
	s.perform(wraith, "shadow_bolt", ["aldric"])
	var magic_plain: int = hp0 - a.hp
	a.hp = hp0
	s.perform(ghoul, "rend", ["aldric"])
	var phys_plain: int = hp0 - a.hp
	a.hp = hp0
	_use(s, "elira", "holy_water", "aldric")
	s.perform(wraith, "shadow_bolt", ["aldric"])
	var magic_holy: int = hp0 - a.hp
	a.hp = hp0
	s.perform(ghoul, "rend", ["aldric"])
	var phys_holy: int = hp0 - a.hp
	assert_lt(magic_holy, magic_plain)
	assert_eq(magic_holy, r.magic_damage(28, s.current_faith(a), 0.0, 0.15))
	assert_eq(phys_holy, phys_plain, "physical hits ignore Holy Water")


func test_holy_water_improves_curse_resistance_through_faith() -> void:
	var s := _demo()
	var e: Combatant = s.get_c("elira")
	var hag: Combatant = s.add_enemy("E_back_3", "test_hag", {"name": "Hag", "hp": 50, "faith": 0,
			"actions": [{"id": "hex", "status": "curse_of_decay", "potency": 6, "turns": 3}]})
	var land_before: float = r.status_land_chance(s.current_faith(e), 6)
	_use(s, "malachai", "holy_water", "elira")
	var land_after: float = r.status_land_chance(s.current_faith(e), 6)
	assert_almost_eq(land_before - land_after, 0.21, 1e-6, "+3 Faith × 0.07")
	# A roll between the two chances lands without Holy Water and misses with it.
	s.fixed_roll = (land_before + land_after) / 2.0
	s.perform(hag, "hex", ["elira"])
	assert_false(e.has_status("curse_of_decay"))
	e.statuses.erase("holy_water")
	s.perform(hag, "hex", ["elira"])
	assert_true(e.has_status("curse_of_decay"))


func test_holy_water_counts_down_only_on_the_holders_turns() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var e: Combatant = s.get_c("elira")
	_use(s, "elira", "holy_water", "aldric")  # Elira's turn ends: Aldric's dose is untouched
	assert_eq(int(a.statuses["holy_water"]["turns"]), 3)
	for i: int in 5:
		s.pass_turn(e)
		s.pass_turn(s.get_c("garron"))
		s.pass_turn(s.get_c("E_front_1"))
	assert_eq(int(a.statuses["holy_water"]["turns"]), 3, "other actors never tick it")
	s.pass_turn(a)
	assert_eq(int(a.statuses["holy_water"]["turns"]), 2)
	s.pass_turn(a)
	assert_true(a.has_status("holy_water"))
	s.pass_turn(a)
	assert_false(a.has_status("holy_water"), "gone after Aldric's third turn")


func test_greater_holy_water_lasts_four_turns_and_replaces_a_lesser_dose() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var f0: int = s.current_faith(a)
	_use(s, "elira", "holy_water", "aldric")
	_use(s, "malachai", "greater_holy_water", "aldric")
	assert_eq(s.current_faith(a), f0 + 5, "doses do not stack")
	assert_almost_eq(s.magic_resist_bonus(a), 0.25, 1e-9)
	for i: int in 3:
		s.pass_turn(a)
	assert_true(a.has_status("holy_water"))
	s.pass_turn(a)
	assert_false(a.has_status("holy_water"))


func test_holy_water_cannot_be_used_outside_battle() -> void:
	var n: int = int(GameState.inventory.get("holy_water", 0))
	assert_gt(n, 0)
	var res: Dictionary = GameState.use_item("holy_water", "aldric")
	assert_false(res["ok"])
	assert_eq(res["reason"], "combat_only")
	assert_eq(int(GameState.inventory["holy_water"]), n)


func test_a_fallen_hero_loses_holy_water() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	_use(s, "elira", "holy_water", "aldric")
	a.hp = 1
	s.perform(s.get_c("E_front_1"), "rend", ["aldric"])
	assert_false(a.alive())
	assert_false(a.has_status("holy_water"))


# --- Antidote ------------------------------------------------------------------------------

func test_antidote_removes_poison_and_nothing_else() -> void:
	var s := _demo()
	var g: Combatant = s.get_c("garron")
	assert_false(s.item_targets("antidote").has(g), "no poison, no target")
	g.statuses["poison"] = {"turns": 3}
	g.statuses["burning"] = {"turns": 2}
	g.statuses["curse_of_decay"] = {"turns": 3}
	g.statuses["holy_water"] = {"turns": 2, "faith": 3, "magic_resist": 0.15}
	g.corruption = 30
	_use(s, "elira", "antidote", "garron")
	assert_false(g.has_status("poison"))
	assert_true(g.has_status("burning"))
	assert_true(g.has_status("curse_of_decay"))
	assert_true(g.has_status("holy_water"))
	assert_eq(g.corruption, 30)


func test_poison_hurts_at_the_start_of_the_victims_turn() -> void:
	var s := _demo()
	var g: Combatant = s.get_c("garron")
	g.statuses["poison"] = {"turns": 2}
	var ev: Array[Dictionary] = []
	var hp0: int = g.hp
	s._turn_start(g, ev)
	assert_eq(g.hp, hp0 - int(floor(g.max_hp * BattleState.POISON_PCT)))
	s._turn_start(g, ev)
	assert_false(g.has_status("poison"))


# --- Purification --------------------------------------------------------------------------

func test_purification_elixir_lowers_corruption_by_15_never_below_0() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var g: Combatant = s.get_c("garron")
	assert_false(s.item_targets("purification_elixir").has(a), "no Corruption, no target")
	a.corruption = 40
	g.corruption = 10
	var base: int = a.faith_base
	_use(s, "malachai", "purification_elixir", "aldric")
	assert_eq(a.corruption, 25)
	_use(s, "malachai", "purification_elixir", "garron")
	assert_eq(g.corruption, 0)
	assert_eq(a.faith_base, base, "Faith rating unchanged")
	var party: Dictionary = GameState.party.duplicate(true)
	s.write_back(party, {})
	assert_eq(int(party["aldric"]["corruption"]), 25, "permanent Corruption is saved")


func test_purification_outside_battle() -> void:
	GameState.party["garron"]["corruption"] = 20
	GameState.give_item("purification_elixir", 1)
	var res: Dictionary = GameState.use_item("purification_elixir", "garron")
	assert_true(res["ok"])
	assert_eq(int(GameState.party["garron"]["corruption"]), 5)
	assert_false(GameState.inventory.has("purification_elixir"), "the empty stack is gone")
	assert_eq(ItemsModel.result_text("Garron", res["events"]), "Garron: Corruption −15.")


# --- the pack --------------------------------------------------------------------------------

func test_using_an_item_takes_one_from_the_stack_and_writes_back() -> void:
	var s := _demo()
	s.get_c("garron").hp = 10
	_use(s, "elira", "health_potion", "garron")
	assert_eq(int(s.inventory["health_potion"]), 2)
	var inv: Dictionary = {}
	s.write_back(GameState.party, inv)
	assert_eq(int(inv["health_potion"]), 2)


func test_stacks_stop_at_max_stack() -> void:
	GameState.inventory.clear()
	assert_eq(GameState.give_item("health_potion", 15), 15)
	assert_eq(GameState.give_item("health_potion", 15), 5, "only 5 fit")
	assert_eq(int(GameState.inventory["health_potion"]), 20)
	assert_eq(GameState.give_item("health_potion", 1), 0)
	assert_eq(GameState.give_item("gate_key", 30), 30, "key items have no stack limit")


func test_empty_stacks_disappear() -> void:
	var s := _demo()
	s.inventory = {"antidote": 1}
	var g: Combatant = s.get_c("garron")
	g.statuses["poison"] = {"turns": 3}
	_use(s, "elira", "antidote", "garron")
	assert_eq(s.usable_items(), [] as Array[Dictionary])
	var inv: Dictionary = {"antidote": 1}
	s.write_back(GameState.party, inv)
	assert_false(inv.has("antidote"))
	assert_eq(ItemsModel.groups({"antidote": 0, "health_potion": 2}).size(), 1)


func test_inventory_survives_save_and_load() -> void:
	GameState.inventory.clear()
	GameState.give_item("greater_holy_water", 2)
	GameState.give_item("purification_elixir", 1)
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	assert_true(GameState.inventory.has("health_potion"), "reset gives the starting pack")
	assert_true(GameState.from_dict(d))
	assert_eq(GameState.inventory, {"greater_holy_water": 2, "purification_elixir": 1} as Dictionary[String, int],
			"a used-up starting stack stays used up")


func test_old_saves_map_retired_items() -> void:
	var d: Dictionary = GameState.to_dict()
	d["inventory"] = {"healing_draught": 3, "health_potion": 1, "holy_water_vial": 2, "gate_key": 1, "antidote": 99}
	assert_true(GameState.from_dict(d))
	assert_eq(int(GameState.inventory["health_potion"]), 4)
	assert_eq(int(GameState.inventory["holy_water"]), 2)
	assert_false(GameState.inventory.has("healing_draught"))
	assert_eq(int(GameState.inventory["gate_key"]), 1)
	assert_eq(int(GameState.inventory["antidote"]), 20, "clamped to maxStack")


func test_cancelled_or_invalid_use_consumes_nothing() -> void:
	var s := _demo()
	var e: Combatant = s.get_c("elira")
	s.active = e
	var timer: float = e.timer
	var before: Dictionary = s.inventory.duplicate()
	assert_eq(s.perform(e, "item:health_potion", ["aldric"]), [] as Array[Dictionary], "full HP")
	assert_eq(s.perform(e, "item:health_potion", ["E_front_1"]), [] as Array[Dictionary], "an enemy")
	assert_eq(s.perform(e, "item:health_potion", []), [] as Array[Dictionary], "no target")
	s.get_c("aldric").hp = 10
	s.get_c("garron").hp = 10
	assert_eq(s.perform(e, "item:health_potion", ["aldric", "garron"]), [] as Array[Dictionary], "two targets")
	assert_eq(s.perform(e, "item:no_such_item", ["aldric"]), [] as Array[Dictionary])
	assert_eq(s.inventory, before)
	assert_eq(s.active, e, "the turn is not spent")
	assert_eq(e.timer, timer)


func test_potion_outside_battle_heals_and_caps() -> void:
	var mx: int = Progression.from_data().max_hp("garron", 1)
	GameState.party["garron"]["hp"] = mx - 30
	var n: int = int(GameState.inventory["health_potion"])
	var res: Dictionary = GameState.use_item("health_potion", "garron")
	assert_true(res["ok"])
	assert_eq(int(GameState.party["garron"]["hp"]), -1, "full again (capped)")
	assert_eq(int(GameState.inventory["health_potion"]), n - 1)
	var again: Dictionary = GameState.use_item("health_potion", "garron")
	assert_false(again["ok"])
	assert_eq(again["reason"], "target")
	assert_eq(int(GameState.inventory["health_potion"]), n - 1)


func test_items_screen_groups_by_category() -> void:
	var g: Array[Dictionary] = ItemsModel.groups({"purification_elixir": 1, "holy_water": 2, "health_potion": 3, "antidote": 1, "gate_key": 1})
	var cats: Array = g.map(func(x: Dictionary) -> String: return str(x["category"]))
	assert_eq(cats, ["healing", "protection", "purification"])
	var ids: Array = ItemsModel.flat(g).map(func(x: Dictionary) -> String: return str(x["id"]))
	assert_eq(ids, ["health_potion", "antidote", "holy_water", "purification_elixir"])
	assert_string_contains(ItemsModel.blocked_reason("holy_water", GameState.party, GameState.inventory), "battle")
	assert_string_contains(ItemsModel.blocked_reason("health_potion", GameState.party, GameState.inventory), "No one")


# --- combat --------------------------------------------------------------------------------

func test_using_an_item_spends_the_turn() -> void:
	var s := _demo()
	var e: Combatant = s.get_c("elira")
	s.active = e
	e.timer = 0.0
	s.get_c("garron").hp = 10
	var ev: Array[Dictionary] = s.perform(e, "item:health_potion", ["garron"])
	assert_eq(str(ev[0]["t"]), "use")
	assert_null(s.active)
	assert_almost_eq(e.timer, r.delay(e.speed), 1e-6)


func test_no_items_after_the_battle_ends() -> void:
	var s := _demo()
	s.get_c("garron").hp = 10
	for en: Combatant in s.enemies():
		en.hp = 0
	s._check_outcome([])
	assert_eq(s.outcome, "win")
	assert_eq(s.can_use_item(s.get_c("elira"), "health_potion", ["garron"])["reason"], "ended")
	assert_eq(s.perform(s.get_c("elira"), "item:health_potion", ["garron"]), [] as Array[Dictionary])
	assert_eq(int(s.inventory["health_potion"]), 3)


func test_battle_menu_lists_only_usable_held_items() -> void:
	var s := _demo()
	s.inventory = {"health_potion": 1, "purification_elixir": 0, "holy_water": 1}
	var ids: Array = s.usable_items().map(func(d: Dictionary) -> String: return str(d["id"]))
	assert_eq(ids, ["health_potion", "holy_water"])


func test_a_full_fight_still_plays_out_with_items_in_the_pack() -> void:
	var s := BattleState.from_game(DEMO, 3)
	var guard: int = 0
	while s.outcome.is_empty() and guard < 400:
		guard += 1
		var t: Dictionary = s.next_turn()
		if t.is_empty() or t.get("skip", false):
			continue
		var a: Combatant = t["actor"]
		var cmd: Dictionary = s.decide(a) if s.is_auto(a) else {"skill": "attack", "targets": [s.enemies(true)[0].id]}
		if not s.is_auto(a) and int(s.inventory.get("health_potion", 0)) > 0 and not s.item_targets("health_potion").is_empty():
			cmd = {"skill": "item:health_potion", "targets": [s.item_targets("health_potion")[0].id]}
		s.perform(a, str(cmd["skill"]), cmd["targets"])
	assert_false(s.outcome.is_empty())
