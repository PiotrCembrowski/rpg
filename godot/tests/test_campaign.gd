extends GutTest

const CHOICES := preload("res://scenes/campaign/route.tscn")


func before_each() -> void:
	GameState.reset()
	QuestLogic.activate(GameState, "q_ashen_vow")


func after_each() -> void:
	GameState.reset()


func _win(id: String) -> void:
	assert_true(Campaign.available(id), id)
	Campaign.victory(id, {})


func test_either_road_but_not_half_of_each() -> void:
	assert_false(Campaign.accessible("town"))
	assert_true(Campaign.encounter("chapel","town").noFlee)
	_win("chapel")
	assert_false(Campaign.available("graves"))
	_win("park")
	assert_false(Campaign.accessible("wood"))
	_win("graves")
	assert_true(Campaign.accessible("wood"))
	_win("bandits")
	_win("shore")
	assert_false(Campaign.accessible("city"))
	_win("tide")
	assert_true(Campaign.accessible("city"))
	assert_gt(Data.enemies().marine_ghost.hp, Data.enemies().wraith.hp)


func test_city_and_manor_gates_survive_save() -> void:
	for id: String in ["chapel","bridge","bandits","ridge","tenements","market"]:
		_win(id)
	assert_false(Campaign.accessible("fork"))
	assert_false(Campaign.available("foyer"))
	GameState.location = {"kind":"campaign","area":"city"}
	assert_true(GameState.from_dict(JSON.parse_string(JSON.stringify(GameState.to_dict()))))
	assert_eq(PlaceTargets.from_location(GameState.location), {"scene":"ashford","spawn":"gate_east"})
	_win("tower")
	assert_true(Campaign.accessible("house"))
	assert_true(Campaign.accessible("village"))
	assert_false(Campaign.available("count"))
	_win("foyer")
	assert_false(Campaign.available("count"))
	_win("crypt")
	assert_eq(Campaign.encounter("count","house").battle.enemies, ["vampire","necromancer","vampire"])
	assert_eq(Campaign.victory("count",{}), {"campaign":"ending"})
	assert_eq(GameState.quests.q_ashen_vow.state,"done")
	assert_false(Campaign.cleared("village"))


func test_rewards_and_equipment_are_not_duplicated() -> void:
	_win("chapel")
	assert_eq(Campaign.buy("sun_blade"), "Not enough silver.")
	_win("grove")
	var attack := BattleState.for_party(GameState.party).get_c("aldric").attack
	Campaign.buy("sun_blade")
	assert_eq(BattleState.for_party(GameState.party).get_c("aldric").attack, attack + 8)
	_win("lake")
	Campaign.buy("sun_blade")
	Campaign.victory("lake", {})
	assert_eq(Campaign.silver(), 24)
	GameState.give_item("health_potion", 40)
	Campaign.buy("health_potion")
	assert_eq(Campaign.silver(), 24)
	Campaign.buy("purification_elixir")
	assert_eq(Campaign.silver(), 18)


func test_all_story_choices_and_enemy_formations() -> void:
	_win("chapel")
	for area: String in ["town","wood","city","fork","village","house","ending"]:
		assert_true(Campaign.accessible(area),area)
		var choices: Node = CHOICES.instantiate()
		add_child_autofree(choices)
		choices.enter({"campaign":area})
		assert_gte(choices.list.selected, 0)
		if area != "ending":
			assert_true(choices.overlay.has_node("ResumeExploration"))
		if area in ["city","town"]:
			for page: String in ["services","forge","elixirs",""]:
				choices._page(page)
				assert_gte(choices.list.selected, 0)
		for id: String in Campaign.DISTRICTS.get(area, []):
			var t := Campaign.encounter(id,area)
			var s := BattleState.from_game(World2Rules.formation_slots(t.battle.enemies), 7)
			assert_eq(s.enemies().size(), t.battle.enemies.size())
			for foe: Combatant in s.enemies():
				var art: Dictionary = Data.battle_sprites().sprites[foe.def_id]
				assert_not_null(load(art.file))
				assert_not_null(load(art.portrait.file))
			_win(id)
		choices._page("")
		assert_gte(choices.list.selected, 0)
		choices.queue_free()
		await get_tree().process_frame


func test_old_world_save_returns_to_ashford_without_resetting_party() -> void:
	var save := GameState.to_dict()
	save.location = {"kind":"world"}
	save.quests.q_ashen_vow = {"state":"done","steps":{"road":"done","gate":"done","house":"done"}}
	save.party.aldric.level = 4
	assert_true(GameState.from_dict(save))
	assert_true(Campaign.won("chapel"))
	assert_eq(PlaceTargets.from_location(GameState.location), {"scene":"ashford","spawn":"gate_east"})
	assert_eq(QuestLogic.objective(GameState).id, "gate")
	assert_eq(GameState.party.aldric.level, 4)


func test_blood_feast_heals_the_vampire_for_damage_dealt() -> void:
	var s := BattleState.from_game({"E_front_1":"vampire"}, 14)
	var vampire := s.get_c("E_front_1")
	vampire.hp = 50
	var victim := s.get_c("aldric")
	var before := victim.hp
	s.perform(vampire, "blood_feast", ["aldric"])
	assert_lt(victim.hp, before)
	assert_eq(vampire.hp, 50 + int((before - victim.hp) * 0.55))

func test_service_save_returns_to_the_room_and_position() -> void:
	_win("chapel")
	var room := {"scene":"tavern","position":[105.0,202.0,6.0]}
	var choices := CHOICES.instantiate()
	add_child_autofree(choices)
	choices.enter({"campaign":"town","page":"services","return_to":room})
	assert_true(GameState.from_dict(JSON.parse_string(JSON.stringify(GameState.to_dict()))))
	assert_eq(PlaceTargets.from_location(GameState.location),room)
	assert_true(Campaign.won("chapel"))
