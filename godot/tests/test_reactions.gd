extends GutTest

const Contact = preload("res://scenes/battle/strikes/contact.gd")
const TUNE = preload("res://scenes/battle/strikes/feedback.tres")
var b: BattlePlace
var saved := {}


func before_each() -> void:
	GameState.reset()
	for key in ["damage_flashes","impact_pauses","blood_intensity","ambient_motion"]:
		saved[key] = Settings.get(key)
	Settings.damage_flashes = true
	Settings.impact_pauses = true
	Settings.blood_intensity = 75
	Settings.ambient_motion = "full"
	b = preload("res://scenes/battle/battle.tscn").instantiate()
	add_child_autofree(b)
	b.enter({"battle":{"enemies":["skeleton","zombie","drowned","vampire"],"arena":"graveyard"},"active":"aldric","ui":false})


func after_each() -> void:
	for key in saved:
		Settings.set(key,saved[key])
	GameState.reset()


func _hit(id: String,amount: int,by := "aldric") -> Dictionary:
	return {"t":"damage","target":id,"amount":amount,"by":by,"hp":b.bui.shown_hp[id]-amount}


func test_thresholds_and_actual_loss() -> void:
	for i in 5:
		var low: int = [0,5,15,25,40][i]
		assert_eq(TUNE.severity(low/100.0),i)
		if i: assert_eq(TUNE.severity((low-0.1)/100.0),i-1)
	var c := b.state.get_c("aldric")
	var spared := Contact.describe(c,{"t":"damage","amount":999,"hp":1},{},3)
	assert_eq(spared.tier,0)
	assert_eq(TUNE.duration(4),555.0)


func test_eight_bearings_and_per_actor_materials() -> void:
	var a: BattleActor = b.stage_node.actors.aldric
	var r := a.reaction
	var c := b.state.get_c("aldric")
	var original := c.hp
	var box := a.target_box()
	for i in 8:
		var d := Vector2.from_angle(i*PI/4)
		var origin := box.get_center()-d*100
		b.timelines._receive(_hit("aldric",int(c.max_hp*0.32)),{"origin":origin})
		r.step(135)
		assert_eq(r.tier,3)
		assert_gt((r.force*Vector2(r.facing,1)).dot(d),0.4)
		assert_eq(a.target_box(),box)
		assert_eq(c.hp,original)
		r.step(500)
		assert_false(r.visible)
		assert_eq(a.sprite.self_modulate.a,1.0)
	assert_ne(r.light,b.stage_node.actors.garron.reaction.light)
	assert_eq(r.fx.bursts.size(),4)
	r.fx._process(2)
	assert_true(r.fx.bursts.is_empty())


func test_materials_and_simultaneous_critical() -> void:
	var expected := {"skeleton":"bone","zombie":"rot","drowned":"water","vampire":"blood"}
	var tl := Timeline.new()
	for c in b.state.enemies():
		var e := _hit(c.id,int(c.hp*0.42))
		e.crit = true
		e.holy = c.def_id=="vampire"
		b.timelines._apply_event(tl,120,e)
	tl.seek(119)
	assert_false(b.stage_node.in_hitstop())
	tl.seek(120)
	for c in b.state.enemies():
		var r: Node2D = b.stage_node.actors[c.id].reaction
		assert_true(r.visible)
		assert_true(r.critical)
		assert_eq(r.fx.bursts.size(),1)
		assert_eq(r.fx.bursts[0].surface,expected[c.def_id])
		assert_eq(r.element,"holy" if c.def_id=="vampire" else "")
	assert_true(b.stage_node.in_hitstop())


func test_periodic_miss_and_immune_skip_recoil() -> void:
	var a: BattleActor = b.stage_node.actors.aldric
	for by in ["poison","bleeding","burning"]:
		b.timelines._receive(_hit("aldric",5,by),{})
		assert_true(a.reaction.fx.bursts.back().tick)
		assert_false(a.reaction.visible)
	for e in [{"t":"miss","target":"aldric","evaded":true},{"t":"no_effect","target":"aldric"},_hit("aldric",0)]:
		b.timelines._receive(e,{})
		assert_false(a.reaction.visible)
		assert_false(b.stage_node.in_hitstop())
	assert_eq(a.reaction.fx.bursts.back().outcome,"ward")


func test_accessibility_and_guard() -> void:
	Settings.damage_flashes = false
	Settings.impact_pauses = false
	Settings.blood_intensity = 0
	var a: BattleActor = b.stage_node.actors.aldric
	b.state.get_c("aldric").statuses["guard"] = {}
	b.timelines._receive(_hit("aldric",24,"E_front_1"),{})
	assert_true(a.reaction.guarded)
	assert_eq(a.reaction.light.get_shader_parameter("strength"),0.0)
	assert_false(b.stage_node.in_hitstop())
	var z := b.state.enemies()[1]
	var h := Contact.describe(z,_hit(z.id,5),{},z.hp)
	assert_eq(h.surface,"dust")


func test_wounded_idle_heal_death_and_attack_priority() -> void:
	var a: BattleActor = b.stage_node.actors.aldric
	var r := a.reaction
	b.bui.on_hp("aldric",1)
	r.step(400)
	assert_true(r.visible)
	assert_true(r.veil.visible)
	b.bui.on_hp("aldric",b.state.get_c("aldric").max_hp)
	r.step(410)
	assert_false(r.visible)
	assert_false(r.veil.visible)
	var events: Array[Dictionary] = [_hit("E_front_1",5)]
	var tl := b.timelines.build("aldric","attack",["E_front_1"],events)
	tl.seek(110)
	var attack := a.pose
	b.timelines._receive(_hit("aldric",5,"E_front_1"),{})
	assert_same(a.pose,attack)
	assert_false(r.visible)
	tl.seek(1500)
	b.timelines._receive(_hit("aldric",20,"E_front_1"),{})
	assert_true(r.visible)
	a.die()
	assert_false(r.visible)
	assert_eq(a.sprite.self_modulate.a,1.0)


func test_fatal_transition_and_heal_have_separate_cues() -> void:
	var c := b.state.enemies()[0]
	var body: BattleActor = b.stage_node.actors[c.id]
	var e := _hit(c.id,c.hp)
	e.killed = true
	var tl := Timeline.new()
	b.timelines._apply_event(tl,0,e)
	b.timelines._apply_event(tl,0,{"t":"death","target":c.id})
	tl.seek(30)
	assert_true(body.reaction.fatal)
	assert_true(body.reaction.visible)
	tl.seek(200)
	assert_true(body.dead)
	assert_false(body.reaction.visible)
	tl.seek(1500)
	var heal := Timeline.new()
	b.bui.on_hp("aldric",1)
	b.timelines._apply_event(heal,0,{"t":"heal","target":"aldric","hp":90,"amount":89})
	heal.seek(50)
	assert_true(b.stage_node.actors.aldric.reaction.fx.bursts.is_empty())
	assert_false(b.stage_node.actors.aldric.reaction.wounded)


func test_numbers_occupy_different_lanes() -> void:
	var box: Rect2 = b.stage_node.actors.aldric.target_box()
	for i in 3:
		b.bui.number(box,"15","critical","Critical")
	var rects: Array[Rect2] = []
	for n in b.bui.get_children():
		if n is BattleUI.DamageNumber:
			var bounds: Rect2 = n.bounds_at(n.origin)
			for other in rects: assert_false(other.intersects(bounds))
			rects.append(bounds)
	assert_eq(rects.size(),3)
