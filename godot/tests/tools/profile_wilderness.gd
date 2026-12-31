extends Node
## godot --headless -- --drive=res://tests/tools/profile_wilderness.gd
const Journey = preload("res://wilderness/journey.gd")

func _ready() -> void:
	SaveService.dir = "user://atlas_profile"
	DirAccess.make_dir_recursive_absolute(SaveService.dir)
	await get_tree().create_timer(0.65).timeout
	Router.instant = true
	GameState.reset()
	Debug.encounters_off = true
	await Router.go({"world":{"spawn":"ashford_gate_east"}})
	var scene: WorldScene = Router.current
	var route := itinerary(scene)
	for modern in [false,true]:
		travel(scene,route,modern)
		for level in [1,3]:
			duels(modern,level)
	get_tree().quit()


func itinerary(scene: WorldScene) -> Array:
	var trace := []
	var at := scene.ground()
	var left := scene.recovery.step_distance
	for site in ["splitwood","travellers_camp","stonebridge","fishers_dock","drowned_ruins","morlaine","ironspine","watchers_keep","greenholt","sorrowing_marsh","ashford"]:
		scene.hero.sim = Vector3(at.x,at.y,0)
		scene.choose_destination(site)
		for next: Vector2 in scene.path:
			while at.distance_to(next)>=left:
				at = at.move_toward(next,left)
				left = scene.recovery.step_distance
				scene.hero.sim = Vector3(at.x,at.y,0)
				var code := scene.grid.terrain_at(at.x,at.y)
				var wa := scene.water_here()
				trace.append({"at":scene.hero.sim,"code":code,"region":World2Rules.region_at(scene.regions,at.x,at.y),
					"wa":wa,"zone":World2Rules.in_water_zone(scene.data,wa.near),
					"open":World2Rules.trigger_at(scene.locations,at.x,at.y).is_empty(),"speed":scene.grid.speed_at(at.x,at.y)})
			left -= at.distance_to(next)
			at = next
	return trace


func travel(scene: WorldScene, route: Array, modern: bool) -> void:
	var data := scene.data
	var clock := Journey.new({},8482)
	scene.encounter_clock = clock
	var rng := clock.random
	var old := World2Rules.EncounterClock.new(data.encounters.rollEveryUnits)
	var bridge := World2Rules.BridgeWatch.new()
	var grace := float(data.encounters.graceSeconds)
	var step := scene.recovery.step_distance
	var count := 0
	var repeats := 0
	var triples := 0
	var xp := 0
	var sample := []
	var n := route.size()*100
	GameState.party.aldric.level = 3
	for i in n:
		var s: Dictionary = route[i%route.size()]
		var hour := fposmod(12+(i+1)*step*data.time.hoursPerUnit,24)
		GameState.time_hours = hour
		var night := World2Rules.is_night(data,hour)
		var dg := int(s.region.danger)
		var on_bridge: bool = s.code==World2Rules.code_of("bridge")
		var eligible: bool = s.open and dg>0
		var ambush := false
		var hit := false
		if modern:
			ambush = bridge.step(data,on_bridge,night,eligible and not clock.protected(),rng)
			var risk := clock.risk(data,s.region,s.code,s.zone,hour,1) if eligible else 0.0
			hit = clock.travel(step,risk,not on_bridge and not HumanRules.on_road(data,s.code))
		else:
			grace -= step/(scene.walk_speed*s.speed)
			var chance := World2Rules.water_chance(data,dg,s.code,s.zone,night)
			hit = old.advance(step,s.open and grace<=0 and not on_bridge,chance,rng)
			ambush = bridge.step(data,on_bridge,night,s.open and grace<=0,rng)
		if not (ambush or hit):
			continue
		var group: Array
		var woodland := false
		if modern:
			scene.hero.sim = s.at
			var picked := scene.encounter_target(s.wa,s.zone,night,ambush)
			group = picked.battle.enemies
			woodland = picked.woodland
			clock.memory.steps = 0
		else:
			var water: bool = ambush or (s.zone and World2Rules.water_pool_choice(data,s.wa.kind,rng.randf())=="water")
			if not water and HumanRules.pool_choice(data,s.region,s.code,TimeOfDay.phase(hour),rng.randf())=="bandits":
				group = HumanRules.pick_bandits(data,dg,rng)
			else:
				group = World2Rules.pick_formation(data,water,World2Rules.water_danger(data,dg,s.zone,night),rng)
			old.walked = 0
			grace = data.encounters.graceSeconds
		if i<route.size()*10:
			sample.append({"at":i,"group":group,"woodland":woodland})
		clock.remember(group)
		count += 1
		repeats += int(clock.memory.repeat>=2)
		triples += int(clock.memory.repeat>=3)
		for id in group:
			xp += Data.enemies()[id].xp
	print("modern=",modern," steps=",n," fights=",count," per1000=",1000.0*count/n," gap=",float(n)/count,
		" repeats=",float(repeats)/count," triples=",triples," victory XP/1000=",1000.0*xp/n)

	# Replay the first ten circuits, carrying injuries and inventory forward.
	# Each circuit starts fresh at level 3. A defeat ends that circuit.
	var earned := 0
	var coins := 0
	var distance := 0
	var cleared := 0
	for run in 10:
		GameState.reset()
		var initial := Campaign.silver()
		for member: Dictionary in GameState.party.values():
			member.level = 3
		var prev := run*route.size()
		var survived := true
		for fight: Dictionary in sample:
			if floori(float(fight.at)/route.size())!=run:
				continue
			scene.recovery.walk(step*(fight.at-prev))
			prev = fight.at
			var overrides := Journey.CONFIG.bandit_overrides(Data.enemies()) if fight.woodland else {}
			var state := BattleState.from_game(World2Rules.formation_slots(fight.group),fight.at,false,overrides)
			play(state,true)
			if state.outcome!="win":
				survived = false
				break
			state.finish_victory(GameState.party,GameState.inventory)
			earned += state.xp_total
		coins += Campaign.silver()-initial
		cleared += int(survived)
		distance += route.size() if survived else (prev%route.size())+1
	print("Completed ",cleared,"/10 steps=",distance," XP/1000=",1000.0*earned/distance," silver=",coins)


func duels(modern: bool,level: int) -> void:
	GameState.reset()
	for h: Dictionary in GameState.party.values():
		h.level = level
	var total := 300
	var wins := 0
	var turns := 0
	var lost := 0
	var potions := 0
	var overrides := Journey.CONFIG.bandit_overrides(Data.enemies()) if modern else {}
	for seed_id in total:
		var state := BattleState.from_game({"E_front_1":"bandit","E_front_2":"bandit"},seed_id,false,overrides)
		play(state)
		wins += int(state.outcome=="win")
		turns += state.turn_count
		potions += GameState.inventory.health_potion-state.inventory.get("health_potion",0)
		for ally in state.heroes():
			lost += ally.max_hp-ally.hp
	print("modern=",modern," level=",level," wins=",wins,"/",total," turns=",float(turns)/total,
		" net hp lost=",float(lost)/total," potions=",float(potions)/total)


func play(state: BattleState, use_skills := false) -> void:
	while state.outcome.is_empty() and state.turn_count<200:
		var turn := state.next_turn()
		if turn.skip:
			continue
		var a: Combatant = turn.actor
		if state.is_auto(a):
			var cmd := state.decide(a)
			state.perform(a,cmd.skill,cmd.get("targets",[]))
			continue
		if use_skills:
			var skill: String = {"aldric":"oath_strike","elira":"volley","garron":"reach_thrust","malachai":"sanctuary"}[a.id]
			var sk := state.hero_skill(a,skill)
			var hurt := state.heroes(true).any(func(h): return h.hp<h.max_hp*0.75)
			if a.id=="malachai" and not hurt:
				state.perform(a,"prayer",[])
				continue
			if state.can_use(a,sk).ok:
				state.perform(a,skill,[state.valid_targets(a,sk)[0].id])
				continue
		var patient := ""
		for ally in state.heroes(true):
			if ally.hp<=ally.max_hp*0.35 and state.can_use_item(a,"health_potion",[ally.id]).ok:
				patient = ally.id
				break
		if patient!="":
			state.perform(a,"item:health_potion",[patient])
		else:
			var targets := state.valid_targets(a,state.hero_skill(a,"attack"))
			state.perform(a,"attack",[targets[0].id])
	assert(not state.outcome.is_empty())
