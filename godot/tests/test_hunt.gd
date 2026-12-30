extends GutTest

func before_each() -> void:
	GameState.reset()


func after_each() -> void:
	GameState.reset()


func encounter(key: String) -> BattleState:
	var target := CityHunt.battle(CityHunt.ZONES[key],Vector3.ZERO)
	var state := BattleState.from_game(World2Rules.formation_slots(target.battle.enemies),1,false,CityHunt.STATS)
	var hunt := CityHunt.new()
	hunt.bind(state,key)
	state.set_meta("hunt",hunt)
	return state


func kill(state: BattleState, enemy: Combatant) -> void:
	var events: Array[Dictionary] = []
	state._apply_damage(enemy,enemy.hp,"normal",false,"aldric",events)
	state._check_outcome(events)


func clear_zone(key: String) -> void:
	var state := encounter(key)
	for e in state.enemies():
		kill(state,e)
	assert_eq(state.outcome,"win")
	assert_eq(state.xp_total,state.get_meta("hunt").experience)
	state.finish_victory(GameState.party,GameState.inventory)


func test_unique_roster_and_safe_services() -> void:
	assert_eq(CityHunt.ZONES.size(),5)
	var seen := {}
	var types := {}
	for z: HuntTerritory in CityHunt.ZONES.values():
		assert_eq(z.residents.size(),3)
		for uid: String in z.residents:
			assert_false(seen.has(uid))
			seen[uid] = true
			var kind: String = z.residents[uid][0]
			types[kind] = types.get(kind,0)+1
			assert_true(Data.enemies().has(kind))
		for p: Array in Data.scene_json("ashford").spawn.values():
			assert_gt(z.center.distance_to(Vector2(p[0],p[1])),z.leash)
	assert_eq(types,{"skeleton":10,"zombie":2,"drowned":3})
	assert_eq(CityHunt.progress(GameState),"0/15")


func test_partial_retreat_overnight_and_reload() -> void:
	GameState.flags.silver = 30
	var state := encounter("bank")
	var foe := state.enemies()[1]
	var hunt: CityHunt = state.get_meta("hunt")
	var uid: String = hunt.slots[foe.id]
	kill(state,foe)
	var purse := Campaign.silver()
	state.enemy_defeated.emit(foe)
	assert_eq(Campaign.silver(),purse)
	assert_eq(hunt.experience,8)
	assert_false(CityHunt.claim())
	CityHunt.accept()
	var inn := preload("res://recovery/recovery.tres")
	assert_eq(inn.book(inn.estimate(1)).size(),1)
	var save := GameState.to_dict()
	GameState.reset()
	assert_true(GameState.from_dict(save))
	assert_eq(CityHunt.progress(GameState),"1/15")
	assert_false(CityHunt.ZONES.bank.survivors(GameState).has(uid))
	assert_eq(encounter("bank").enemies().size(),2)
	clear_zone("bank")
	assert_eq(GameState.quests[CityHunt.ID].steps.bank,"done")
	assert_eq(GameState.quests[CityHunt.ID].steps.gate,"todo")
	assert_eq(CityHunt.progress(GameState),"3/15")
	assert_true(GameState.from_dict(save))
	assert_eq(CityHunt.progress(GameState),"1/15")


func test_retroactive_parallel_turn_in_and_full_pack() -> void:
	clear_zone("park")
	clear_zone("graves")
	assert_eq(GameState.quests[CityHunt.ID].state,"inactive")
	CityHunt.accept()
	assert_eq(GameState.quests[CityHunt.ID].steps.park,"done")
	assert_false(CityHunt.claim())
	clear_zone("bank")
	clear_zone("gate")
	clear_zone("trail")
	assert_eq(QuestLogic.current_step(GameState,CityHunt.ID).id,"report")
	assert_eq(CityHunt.progress(GameState),"15/15")
	GameState.give_item("holy_water",20)
	var purse := Campaign.silver()
	var before: int = GameState.inventory.get("health_potion",0)
	GameState.party.aldric.hp = 5
	GameState.party.aldric.level = 1
	GameState.party.aldric.xp = 0
	assert_true(CityHunt.claim())
	assert_eq(GameState.party.aldric.hp,-1)
	assert_eq(GameState.quests[CityHunt.ID].state,"done")
	var saved := GameState.to_dict()
	GameState.reset()
	assert_true(GameState.from_dict(saved))
	assert_false(CityHunt.claim())
	assert_eq(Campaign.silver(),purse+CityHunt.PAY)
	assert_eq(int(GameState.flags.ashford_reputation),10)
	assert_eq(GameState.inventory.health_potion,before+3)
	assert_eq(int(GameState.flags.watch_supplies.holy_water),2)
	GameState.give_item("holy_water",-3)
	CityHunt.collect()
	CityHunt.collect()
	assert_eq(GameState.inventory.holy_water,19)
	for z: HuntTerritory in CityHunt.ZONES.values():
		assert_true(z.survivors(GameState).is_empty())


func test_physical_patrol_routes_los_and_independent_territories() -> void:
	var scene: BakedScene = preload("res://scenes/explore_baked/baked_scene.tscn").instantiate()
	add_child_autofree(scene)
	scene.enter({"scene":"ashford","spawn":"start"})
	var streets := scene.streets
	var captain := scene.npcs[0].sim
	assert_eq(Vector2(captain.x,captain.y),CityHunt.CAPTAIN)
	assert_true(scene.grid.circle_free(captain.x,captain.y,scene.body_radius))
	assert_eq(streets.actors.size(),15)
	var start := Vector2(scene.hero.sim.x,scene.hero.sim.y)
	for a in streets.actors:
		assert_true(a.visible and a.hostile)
		assert_true(scene.grid.circle_free(a.home.x,a.home.y,scene.body_radius))
		assert_false(streets.path_around_people(start,a.home).is_empty(),a.id)
	var guard := streets.actors[0]
	scene.hero.sim = guard.sim+Vector3(24,0,0)
	streets.grace = 0
	streets.tick(0.01)
	assert_eq(guard.mode,HuntPatrol.Mode.SUSPICIOUS)
	assert_eq(streets.actors[2].mode,HuntPatrol.Mode.SUSPICIOUS)
	assert_eq(streets.actors[3].mode,HuntPatrol.Mode.IDLE)
	for i in 20:
		streets.tick(0.033)
	assert_eq(guard.mode,HuntPatrol.Mode.CHASE)
	scene.hero.sim = guard.sim+Vector3(-300,0,0)
	streets.tick(0.033)
	assert_eq(guard.mode,HuntPatrol.Mode.RETURN)
	for i in 60:
		streets.tick(0.033)
	assert_lt(guard.feet().distance_to(guard.home),guard.zone.patrol_radius+1)
	assert_false(scene.grid.segment_free(Vector2(3476,2396),Vector2(3476,2180),2))
