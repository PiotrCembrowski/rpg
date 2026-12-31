extends GutTest

var battle: BattlePlace


func before_each() -> void:
	GameState.reset()
	battle = preload("res://scenes/battle/battle.tscn").instantiate()
	add_child_autofree(battle)
	battle.enter({"battle":{"enemies":["skeleton","zombie","drowned"],"arena":"graveyard"},"active":"aldric","ui":false})
	battle.state.fixed_variance = 1.0
	battle.state.crits = false


func after_each() -> void:
	GameState.reset()


func test_contact_and_recovery() -> void:
	var ids := ["E_front_1","E_front_2","E_back_1"]
	for who: String in ["aldric","malachai","garron","elira"]:
		var actor: BattleActor = battle.stage_node.actors[who]
		var home := actor.feet
		for i in 4:
			var id: String = ids[i%3]
			var before := battle.bui.shown_hp[id]
			var events: Array[Dictionary] = [{"t":"damage","target":id,"amount":1,"hp":before-1,"crit":i==3}]
			var tl := battle.timelines.build(who,"attack",[id],events)
			var at := 340 if who=="aldric" else (300 if who=="elira" else 170)
			tl.seek(at-1)
			assert_eq(battle.bui.shown_hp[id],before)
			assert_eq(actor.pose.variant,i)
			tl.seek(at)
			assert_eq(battle.bui.shown_hp[id],before-1)
			assert_eq(actor.pose._phase(at),2.0)
			assert_eq(actor.feet,home)
			tl.seek(1700)
			assert_null(actor.pose)
			assert_true(actor.sprite.visible)
			assert_eq(actor.offset,Vector2.ZERO)
			assert_eq(battle.bui.shown_hp[id],before-1)


func test_volley_expands_targets_and_staggers_damage() -> void:
	var events := battle.state.perform(battle.state.get_c("elira"),"volley",[])
	var tl := battle.timelines.build("elira","volley",[],events)
	var n := 0
	for e in events:
		if e.t!="damage":
			continue
		tl.seek(299+70*n)
		assert_ne(battle.bui.shown_hp[e.target],e.hp)
		tl.seek(300+70*n)
		assert_eq(battle.bui.shown_hp[e.target],e.hp)
		n += 1
	assert_eq(n,3)
	tl.seek(2000)


func test_rites() -> void:
	for rite: String in ["smite","wrath_of_heaven","exorcism","sanctuary","last_sacrament","divine_protection","absolution","prayer"]:
		var ids := ["E_front_1"] if rite in ["smite","exorcism"] else ["aldric"]
		var events := battle.state.perform(battle.state.get_c("malachai"),rite,ids)
		var tl := battle.timelines.build("malachai",rite,ids,events)
		tl.seek(400)
		var actor: BattleActor = battle.stage_node.actors.malachai
		assert_not_null(actor.pose)
		tl.seek(2000)
		assert_null(actor.pose)


func test_no_effect_and_death_cleanup() -> void:
	var events: Array[Dictionary] = [{"t":"no_effect","target":"E_front_1","reason":"not_possessed"}]
	var tl := battle.timelines.build("malachai","exorcism",["E_front_1"],events)
	tl.seek(400)
	var actor: BattleActor = battle.stage_node.actors.malachai
	assert_eq(actor.pose.stop,0.0)
	assert_false(battle.stage_node.in_hitstop())
	actor.die()
	tl.seek(1200)
	assert_null(actor.pose)
	assert_eq(actor.offset,Vector2.ZERO)


func test_melee_contact_from_every_bearing() -> void:
	var actor: BattleActor = battle.stage_node.actors.aldric
	for i in 8:
		var point := actor.feet+Vector2.from_angle(i*PI/4)*110
		var tl := Timeline.new()
		var rig := battle.timelines._rig(tl,battle.state.get_c("aldric"),"attack",point,[],340,1100)
		tl.seek(340)
		var grip := rig._weapon(2)
		var edge := Vector2(grip.x,grip.y)+Vector2.from_angle(grip.z)*rig.reach*0.78
		var contact := actor.feet+actor.offset+(edge-rig.FOOT)*rig.scale
		assert_lt(contact.distance_to(point),0.01)
		tl.seek(1101)


func test_stun_releases_pose_and_combo_expires() -> void:
	var hero := battle.state.get_c("aldric")
	var actor: BattleActor = battle.stage_node.actors.aldric
	var tl := battle.timelines.build("aldric","attack",["E_front_1"],[])
	tl.seek(100)
	assert_not_null(actor.pose)
	hero.statuses["stunned"] = {}
	tl.seek(120)
	assert_null(actor.pose)
	assert_true(actor.sprite.visible)
	assert_eq(actor.offset,Vector2.ZERO)
	tl.seek(1200)
	battle.stage_node.real_t += 61
	assert_eq(battle.timelines._sequence(hero),0)
