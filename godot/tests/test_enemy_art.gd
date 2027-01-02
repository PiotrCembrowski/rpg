extends GutTest

const Assault = preload("res://scenes/battle/enemies/assault.gd")
const SCENE = preload("res://scenes/battle/battle.tscn")


func before_each() -> void:
	GameState.reset()


func after_each() -> void:
	GameState.reset()


func _battle(kinds: Array) -> BattlePlace:
	var b: BattlePlace = SCENE.instantiate()
	add_child_autofree(b)
	b.enter({"battle":{"enemies":kinds,"arena":"graveyard"},"active":"aldric","ui":false})
	return b


func test_all_fifteen_residents() -> void:
	var total := 0
	for zone in CityHunt.ZONES.values():
		var ids := []
		for row in zone.residents.values():
			ids.append(row[0])
		var b := _battle(ids)
		b.state = BattleState.from_game(World2Rules.formation_slots(ids),23,false,CityHunt.STATS)
		b.timelines.state = b.state
		for c in b.state.enemies():
			var id: String = c.actions[0].id
			var action := {"skill":id,"targets":["aldric"]}
			b.timelines.prepare(c,action,350).seek(350)
			var ev := b.state.perform(c,id,action.targets)
			var tl := b.timelines.build(c.id,id,action.targets,ev)
			tl.seek(170)
			var body: BattleActor = b.stage_node.actors[c.id]
			assert_true(body.pose is Assault)
			tl.seek(2200)
			assert_null(body.pose)
			assert_eq(body.offset,Vector2.ZERO)
			total += 1
	assert_eq(total,15)


func test_all_silhouettes_and_contact_frames() -> void:
	var count := 0
	for group in [["skeleton","zombie","ghoul","revenant"],["drowned","drowned_fisherman","marine_ghost","wraith"],
			["bandit","bandit_crossbow","thief","brawler"],["hooligan","werewolf","vampire","necromancer"]]:
		var b := _battle(group)
		var cues := b.timelines.opening(900)
		cues.seek(450)
		for c in b.state.enemies():
			if c.def_id in ["werewolf","necromancer"]:
				assert_eq(b.stage_node.actors[c.id].pose.mode,"intro")
		cues.seek(900)
		# Four preparations run together without sharing live pose state.
		for c in b.state.enemies():
			b.timelines.prepare(c,{"skill":c.actions[0].id,"targets":["aldric"]},350).seek(350)
		for c in b.state.enemies():
			var body: BattleActor = b.stage_node.actors[c.id]
			var rig := body.pose as Assault
			assert_eq(rig.role,c.def_id)
			for key in rig.art.mesh:
				assert_false(Geometry2D.triangulate_polygon(rig.art.mesh[key]).is_empty(),c.def_id+" "+key)
			var at := 170
			if c.def_id=="bandit_crossbow":
				at = 230
			elif c.def_id in ["wraith","marine_ghost"]:
				at = 320
			var skill: String = c.actions[0].id
			var ev: Array[Dictionary] = [{"t":"use","actor":c.id,"skill":skill,"name":skill},
				{"t":"damage","target":"aldric","amount":7,"hp":42,"crit":false}]
			var before := b.bui.shown_hp.aldric
			if c.def_id in ["ghoul","zombie"]:
				ev.append({"t":"damage","target":"aldric","amount":7,"hp":35,"crit":false})
			var tl := b.timelines.build(c.id,skill,["aldric"],ev)
			tl.seek(at-1)
			assert_eq(b.bui.shown_hp.aldric,before)
			tl.seek(at)
			assert_eq(b.bui.shown_hp.aldric,42)
			assert_same(body.pose,rig)
			if not rig.stationary:
				var tip := rig.position+body.offset+(rig._point(rig._hand(rig._phase(at)))-rig.foot)*rig.scale
				assert_almost_eq(tip,rig.target,Vector2.ONE)
			if ev.size()==3:
				tl.seek(at+139)
				assert_eq(b.bui.shown_hp.aldric,42)
				tl.seek(at+140)
				assert_eq(b.bui.shown_hp.aldric,35)
			tl.seek(2000)
			assert_null(body.pose)
			assert_eq(body.offset,Vector2.ZERO)
			count += 1
	assert_eq(count,16)


func test_miss_and_interruption() -> void:
	var b := _battle(["bandit"])
	var c := b.state.enemies()[0]
	var body: BattleActor = b.stage_node.actors[c.id]
	var before := b.bui.shown_hp.aldric
	var ev: Array[Dictionary] = [{"t":"use","actor":c.id,"skill":"cleave","name":"Cleave"},
		{"t":"miss","target":"aldric","evaded":true}]
	var tl := b.timelines.build(c.id,"cleave",["aldric"],ev)
	tl.seek(180)
	assert_true(body.pose.missed)
	assert_false(b.stage_node.in_hitstop())
	var rig := body.pose as Assault
	var interrupt := Timeline.new()
	b.timelines._apply_event(interrupt,0,{"t":"interrupted","target":c.id})
	interrupt.seek(110)
	assert_true(rig.cancelled)
	assert_eq(body.pose.mode,"break")
	tl.seek(1600)
	interrupt.seek(400)
	assert_eq(b.bui.shown_hp.aldric,before)
	assert_null(body.pose)
	assert_true(body.sprite.visible)


func test_action_catalog_including_windups_and_recovery() -> void:
	for group in [["skeleton","zombie","ghoul","revenant"],["drowned","drowned_fisherman","marine_ghost","wraith"],
			["bandit","bandit_crossbow","thief","brawler"],["hooligan","werewolf","vampire","necromancer"]]:
		var b := _battle(group)
		for c in b.state.enemies():
			for act in c.actions:
				for phase in (2 if act.has("windup") else 1):
					for h in b.state.heroes():
						h.hp = h.max_hp
					var cmd := {"skill":act.id,"targets":["aldric"]}
					b.timelines.prepare(c,cmd,350).seek(350)
					var ev := b.state.perform(c,act.id,cmd.targets)
					var tl := b.timelines.build(c.id,act.id,cmd.targets,ev)
					var body: BattleActor = b.stage_node.actors[c.id]
					tl.seek(110)
					assert_true(body.pose is Assault,act.id)
					tl.seek(3000)
					assert_null(body.pose,act.id)
					assert_true(body.sprite.visible,act.id)


func test_redirect_and_actor_death() -> void:
	var b := _battle(["bandit_crossbow"])
	var c := b.state.enemies()[0]
	var body: BattleActor = b.stage_node.actors[c.id]
	var ev: Array[Dictionary] = [{"t":"use","actor":c.id,"skill":"bolt","name":"Bolt"},
		{"t":"redirect","from":"aldric","to":"garron"},
		{"t":"damage","target":"garron","amount":7,"hp":42,"crit":false}]
	var tl := b.timelines.build(c.id,"bolt",["aldric"],ev)
	tl.seek(90)
	assert_true(body.pose.guarded)
	assert_eq(body.pose.target,b.stage_node.actors.garron.target_box().get_center())
	body.die()
	assert_null(body.pose)
	tl.seek(1300)
	assert_false(b.stage_node.in_hitstop())
	assert_eq(body.offset,Vector2.ZERO)
