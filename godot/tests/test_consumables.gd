extends GutTest
## Consumables: potions, Holy Water, Antidote, Purification Elixir — effects, the temporary
## Faith and resistance modifier (battle-long, no stacking, up to 100%), the pack (stacks, saves, use outside battle),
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
	assert_eq(_cfg("holy_water")["duration"], "battle")
	assert_eq(int(_cfg("greater_holy_water")["faithBonus"]), 5)
	assert_almost_eq(float(_cfg("greater_holy_water")["magicResistanceBonus"]), 0.25, 1e-9)
	assert_eq(_cfg("greater_holy_water")["duration"], "battle")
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
	bal["consumables"]["greater_holy_water"]["duration"] = 4
	bal["consumables"].erase("antidote")
	bal["consumables"]["health_potion"]["heal"] = 10
	items["consumables"][0]["rarity"] = "legendary"
	var errs: String = "\n".join(ItemBook.validate(items, bal, "items.json", "balance.json"))
	assert_string_contains(errs, "balance.json: consumables.holy_water.magicResistanceBonus")
	assert_string_contains(errs, "balance.json: consumables.holy_water.usableOutsideCombat")
	assert_string_contains(errs, "balance.json: consumables.greater_holy_water.duration")
	assert_string_contains(errs, "balance.json: consumables.antidote: missing")
	assert_string_contains(errs, "consumables.health_potion.heal: unknown key")
	assert_string_contains(errs, "items.json: consumables[0].rarity")


func test_effect_text_comes_from_the_numbers() -> void:
	var book := ItemBook.from_data()
	assert_eq(ItemBook.effect_text(book.def("health_potion")), "Restores 50 HP. Removes Bleeding.")
	assert_eq(ItemBook.effect_text(book.def("greater_health_potion")), "Restores 100 HP. Removes Bleeding.")
	assert_eq(ItemBook.effect_text(book.def("holy_water")),
			"Increases Faith by 3 and magic resistance by 15% until the battle ends. Reduces Corruption by 1.")
	assert_eq(ItemBook.effect_text(book.def("greater_holy_water")),
			"Increases Faith by 5 and magic resistance by 25% until the battle ends.")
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

## Sets `c`'s base Faith so their effective Faith (before any Holy Water) is `f`.
func _faith_to(s: BattleState, c: Combatant, f: int) -> void:
	c.faith_base += f - s.current_faith(c)
	assert_eq(s.current_faith(c), f)


## Ends the demo fight with a win: every foe down but one, then Aldric strikes the last.
func _win(s: BattleState) -> Array[Dictionary]:
	var foes: Array[Combatant] = s.enemies(true)
	for i: int in foes.size() - 1:
		foes[i].hp = 0
	foes[-1].hp = 1
	var ev: Array[Dictionary] = s.perform(s.get_c("aldric"), "attack", [foes[-1].id])
	assert_eq(s.outcome, "win")
	return ev


func _holy_anywhere(s: BattleState) -> bool:
	for c: Combatant in s.combatants:
		if c.has_status("holy_water"):
			return true
	return false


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
	s.end_battle()
	assert_eq(s.current_faith(m), before, "Faith is back to its normal formula")
	assert_eq(m.faith_base, base)
	var party: Dictionary = GameState.party.duplicate(true)
	s.write_back(party, {})
	assert_eq(int(party["malachai"]["faith_base"]), base, "original Faith is never modified")


func test_holy_water_resistance_is_added_after_the_faith_formula() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	_use(s, "elira", "holy_water", "aldric")
	var f: int = s.current_faith(a)
	assert_almost_eq(s.magic_resist_of(a), float(f) / (f + 12.0) + 0.15, 1e-9)
	assert_almost_eq(s.magic_resist_bonus(a), 0.15, 1e-9, "+15 percentage points, not ×1.15")
	# Not applied twice: Faith already carries the +3, the bonus adds 0.15 once.
	assert_almost_eq(s.magic_resist_of(a) - r.magic_resist(f), 0.15, 1e-9)


func test_magic_resistance_can_reach_exactly_100_percent() -> void:
	assert_eq(r.magic_resist(36.0, 0.25), 1.0, "75% base + 25% = 100%")
	var s := _demo()
	var m: Combatant = s.get_c("malachai")
	_faith_to(s, m, 31)  # +5 from Greater Holy Water → 36 → 36 / 48 = 75%
	_use(s, "elira", "greater_holy_water", "malachai")
	assert_eq(s.current_faith(m), 36)
	assert_eq(s.magic_resist_of(m), 1.0)


func test_magic_resistance_never_exceeds_100_percent() -> void:
	assert_eq(r.magic_resist(108.0, 0.25), 1.0, "90% base + 25% is still 100%")
	assert_eq(r.magic_resist(1000.0, 0.9), 1.0)
	assert_lt(r.magic_resist(1000000.0), 1.0, "Faith alone never reaches 100%")
	assert_almost_eq(r.magic_resist(1000.0), 1000.0 / 1012.0, 1e-9, "no cap below 100% any more")
	assert_almost_eq(r.magic_resist(0.0, 0.15), 0.15, 1e-9, "a bonus works at 0 Faith")
	var s := _demo()
	var m: Combatant = s.get_c("malachai")
	m.faith_base = 200
	_use(s, "elira", "greater_holy_water", "malachai")
	assert_eq(s.magic_resist_of(m), 1.0)


func test_the_resistance_examples() -> void:
	# The spec's examples: 45% + 15% = 60%, 75% + 25% = 100%, 90% + 25% = 100%.
	var f45: float = 0.45 * 12.0 / 0.55
	var f75: float = 0.75 * 12.0 / 0.25
	var f90: float = 0.90 * 12.0 / 0.10
	assert_almost_eq(r.magic_resist(f45, 0.15), 0.60, 1e-9)
	assert_almost_eq(r.magic_resist(f75, 0.25), 1.0, 1e-9)
	assert_eq(r.magic_resist(f90, 0.25), 1.0)


func test_full_magic_resistance_takes_no_magical_damage() -> void:
	var s := _demo()
	var m: Combatant = s.get_c("malachai")
	var wraith: Combatant = s.get_c("E_back_1")
	_faith_to(s, m, 31)
	_use(s, "elira", "greater_holy_water", "malachai")
	var hp0: int = m.hp
	var ev: Array[Dictionary] = s.perform(wraith, "shadow_bolt", ["malachai"])
	assert_eq(m.hp, hp0, "Shadow Bolt does nothing at 100%")
	var dmg: Array = ev.filter(func(e: Dictionary) -> bool: return e["t"] == "damage")
	assert_eq(int(dmg[0]["amount"]), 0)
	m.statuses["guard"] = {"turns": 1}
	s.perform(wraith, "shadow_bolt", ["malachai"])
	assert_eq(m.hp, hp0, "guarding never turns 0 into 1")
	m.statuses.erase("guard")
	wraith.hp = wraith.max_hp - 10
	s.perform(wraith, "soul_drain", ["malachai"])
	assert_eq(m.hp, hp0, "Soul Drain's hit is magical too")
	assert_eq(wraith.hp, wraith.max_hp - 10, "nothing dealt, nothing tethered back")
	# Its Faith theft is not damage and keeps working (36 → 35), so the next hit gets through.
	assert_eq(s.current_faith(m), 35)
	assert_lt(s.magic_resist_of(m), 1.0)
	assert_eq(r.magic_damage(100, 36, 0.0, 0.25), 0)
	assert_eq(r.magic_damage(100, 36, 0.5, 0.25), 50, "pierce still gets through 100%")
	assert_eq(r.magic_damage(1, 36, 0.0, 0.24), 1, "below 100% a hit still does at least 1")


func test_physical_damage_ignores_magic_resistance() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var ghoul: Combatant = s.get_c("E_front_1")
	var hp0: int = a.hp
	s.perform(ghoul, "rend", ["aldric"])
	var plain: int = hp0 - a.hp
	a.hp = hp0
	_faith_to(s, a, 31)
	_use(s, "elira", "greater_holy_water", "aldric")
	assert_eq(s.magic_resist_of(a), 1.0)
	s.perform(ghoul, "rend", ["aldric"])
	assert_eq(hp0 - a.hp, plain, "a physical hit is the same at 100% magic resistance")
	assert_gt(plain, 0)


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


func test_holy_water_lasts_the_whole_battle() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	_use(s, "elira", "holy_water", "aldric")
	assert_false(a.statuses["holy_water"].has("turns"), "no turn counter")
	for i: int in 12:
		s.pass_turn(s.get_c("elira"))
		s.pass_turn(s.get_c("E_front_1"))
		s.pass_turn(a)
	assert_true(a.has_status("holy_water"), "still there after twelve rounds")
	assert_almost_eq(s.magic_resist_bonus(a), 0.15, 1e-9)


func test_holy_water_does_not_expire_after_the_holders_turn() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	_use(s, "elira", "greater_holy_water", "aldric")
	var f: int = s.current_faith(a)
	for i: int in 4:
		s.pass_turn(a)
		assert_true(a.has_status("holy_water"), "after Aldric's turn %d" % (i + 1))
		assert_eq(s.current_faith(a), f)


func test_holy_water_ends_with_a_victory() -> void:
	var s := _demo()
	_use(s, "elira", "holy_water", "aldric")
	_use(s, "malachai", "greater_holy_water", "garron")
	var ev: Array[Dictionary] = _win(s)
	assert_false(_holy_anywhere(s))
	var offs: Array = ev.filter(func(e: Dictionary) -> bool: return e["t"] == "status_off" and e["status"] == "holy_water")
	assert_eq(offs.size(), 2, "the UI is told each dose ended")
	assert_eq(s.magic_resist_bonus(s.get_c("aldric")), 0.0)


func test_holy_water_ends_with_a_defeat() -> void:
	var s := _demo()
	_use(s, "elira", "holy_water", "aldric")
	_use(s, "malachai", "holy_water", "garron")
	for id: String in ["elira", "malachai", "garron"]:
		s.get_c(id).hp = 0
	var a: Combatant = s.get_c("aldric")
	a.hp = 1
	s.perform(s.get_c("E_front_1"), "rend", ["aldric"])
	assert_eq(s.outcome, "lose")
	assert_false(_holy_anywhere(s), "even the dose on a hero who fell earlier is gone")


func test_holy_water_ends_when_the_party_flees() -> void:
	var s := _demo()
	_use(s, "elira", "holy_water", "aldric")
	s.fixed_roll = 0.0
	var ev: Array[Dictionary] = s.perform(s.get_c("garron"), "flee")
	assert_eq(s.outcome, "fled")
	assert_false(_holy_anywhere(s))
	assert_true(ev.any(func(e: Dictionary) -> bool: return e["t"] == "status_off" and e["status"] == "holy_water"))


func test_an_interrupted_battle_also_cleans_up() -> void:
	var s := _demo()
	_use(s, "elira", "holy_water", "aldric")
	s.end_battle()  # BattlePlace calls this when it leaves the tree, however the battle ended
	assert_false(_holy_anywhere(s))
	s.end_battle()
	assert_false(_holy_anywhere(s), "safe to call twice")


func test_holy_water_never_reaches_the_next_battle() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var normal: int = s.current_faith(a)
	_use(s, "elira", "greater_holy_water", "aldric")
	_win(s)
	s.write_back(GameState.party, GameState.inventory)
	assert_false(JSON.stringify(GameState.to_dict()).contains("holy_water\":{"), "no modifier in the save")
	for k: String in GameState.party["aldric"]:
		assert_false(str(k).contains("holy") or str(k) == "statuses", "party entry key " + str(k))
	var s2 := BattleState.from_game(DEMO, 9)
	var a2: Combatant = s2.get_c("aldric")
	assert_false(a2.has_status("holy_water"))
	assert_eq(s2.magic_resist_bonus(a2), 0.0)
	assert_eq(a2.faith_base, a.faith_base)
	assert_eq(s2.current_faith(a2), normal)


func test_holy_water_does_not_stack() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var f0: int = s.current_faith(a)
	_use(s, "elira", "holy_water", "aldric")
	var held: int = int(s.inventory["holy_water"])
	var again: Dictionary = s.can_use_item(s.get_c("malachai"), "holy_water", ["aldric"])
	assert_false(again["ok"])
	assert_eq(again["reason"], "holy_active")
	assert_eq(Data.text("items.reason.holy_active"), "Holy Water is already active.")
	assert_eq(s.perform(s.get_c("malachai"), "item:holy_water", ["aldric"]), [] as Array[Dictionary])
	assert_eq(int(s.inventory["holy_water"]), held, "not consumed")
	assert_eq(s.current_faith(a), f0 + 3)
	assert_almost_eq(s.magic_resist_bonus(a), 0.15, 1e-9)
	assert_false(s.item_targets("holy_water").has(a), "not offered as a target")
	_use(s, "elira", "greater_holy_water", "garron")
	s.inventory["greater_holy_water"] = 1
	assert_eq(s.can_use_item(s.get_c("elira"), "greater_holy_water", ["garron"])["reason"], "holy_active",
			"Greater Holy Water does not stack either")


func test_greater_holy_water_replaces_a_weaker_dose() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var f0: int = s.current_faith(a)
	_use(s, "elira", "holy_water", "aldric")
	_use(s, "malachai", "greater_holy_water", "aldric")
	assert_eq(s.current_faith(a), f0 + 5, "replaced, not added")
	assert_almost_eq(s.magic_resist_bonus(a), 0.25, 1e-9)
	assert_eq(str(a.statuses["holy_water"]["item"]), "greater_holy_water")


func test_a_weaker_dose_never_replaces_greater_holy_water() -> void:
	var s := _demo()
	var a: Combatant = s.get_c("aldric")
	var f0: int = s.current_faith(a)
	_use(s, "elira", "greater_holy_water", "aldric")
	var held: int = int(s.inventory["holy_water"])
	assert_eq(s.can_use_item(s.get_c("malachai"), "holy_water", ["aldric"])["reason"], "holy_active")
	s.perform(s.get_c("malachai"), "item:holy_water", ["aldric"])
	assert_eq(int(s.inventory["holy_water"]), held)
	assert_eq(s.current_faith(a), f0 + 5)
	assert_almost_eq(s.magic_resist_bonus(a), 0.25, 1e-9)
	assert_true(ItemBook.holy_improves(ItemBook.from_data().def("greater_holy_water"), a.statuses["holy_water"]) == false)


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


func test_curses_still_land_at_full_magic_resistance() -> void:
	var s := _demo()
	var m: Combatant = s.get_c("malachai")
	var hag: Combatant = s.add_enemy("E_back_3", "test_hag", {"name": "Hag", "hp": 50, "faith": 0,
			"actions": [{"id": "hex", "status": "curse_of_decay", "potency": 30, "turns": 3}]})
	_faith_to(s, m, 31)
	_use(s, "elira", "greater_holy_water", "malachai")
	assert_eq(s.magic_resist_of(m), 1.0)
	var land: float = r.status_land_chance(s.current_faith(m), 30)
	# The curse formula on effective Faith 36: resist 0.50 + 0.07 × (36 − 30) = 0.92 → lands 8%.
	assert_almost_eq(land, 1.0 - 0.92, 1e-6)
	s.fixed_roll = land - 0.01
	s.perform(hag, "hex", ["malachai"])
	assert_true(m.has_status("curse_of_decay"), "100% magic resistance is not curse immunity")
	assert_almost_eq(r.status_land_chance(1000.0, 0.0), 0.05, 1e-9, "curses keep their own 5% floor")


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
	g.statuses["holy_water"] = {"battle": true, "faith": 3, "magic_resist": 0.15}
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
