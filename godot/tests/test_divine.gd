extends GutTest

const SCENE = preload("res://scenes/battle/battle.tscn")
const Receiver = preload("res://scenes/battle/reactions/receiver.gd")


func before_each() -> void:
	GameState.reset()


func after_each() -> void:
	GameState.reset()


func _battle(kinds: Array) -> BattlePlace:
	var b: BattlePlace = SCENE.instantiate()
	add_child_autofree(b)
	b.enter({"battle":{"enemies":kinds,"arena":"graveyard"},"active":"malachai","ui":false})
	b.state.get_c("malachai").res = 10
	b.state.unlocked.append("wrath_of_heaven")
	b.state.inventory = {"holy_water":3,"greater_holy_water":1}
	return b


func _cast(b: BattlePlace,skill: String,ids: Array) -> Timeline:
	var priest := b.state.get_c("malachai")
	var events := b.state.perform(priest,skill,ids)
	return b.timelines.build(priest.id,skill,ids,events)


func test_impact_and_purification() -> void:
	var b := _battle(["skeleton","zombie"])
	var c := b.state.enemies()[0]
	var body: BattleActor = b.stage_node.actors[c.id]
	c.hp = 1
	b.bui.on_hp(c.id,1)
	var tl := _cast(b,"smite",[c.id])
	tl.seek(399)
	assert_null(body.burn)
	tl.seek(400)
	assert_true(body.burn.fatal)
	assert_eq(b.state.get_c("malachai").res,9)
	assert_eq(b.state.inventory.holy_water,3)
	tl.seek(2000)
	assert_true(body.dead)
	body.burn.step(.1)
	body.burn.step(1.81)
	assert_true(body.gone)
	body.burn.step(1.1)
	assert_null(body.burn)
	assert_eq(c.hp,0)


func test_items_ward_and_expiry() -> void:
	var b := _battle(["zombie"])
	var c := b.state.get_c("aldric")
	var body: BattleActor = b.stage_node.actors[c.id]
	_cast(b,"item:holy_water",[c.id]).seek(2000)
	assert_eq(b.state.inventory.holy_water,2)
	assert_not_null(body.ward)
	var ward := body.ward
	_cast(b,"item:greater_holy_water",[c.id]).seek(2000)
	assert_eq(b.state.inventory.get("greater_holy_water",0),0)
	assert_eq(body.ward,ward)
	assert_eq(c.statuses.holy_water.item,"greater_holy_water")
	_cast(b,"divine_protection",[c.id]).seek(2000)
	ward.strike(body.feet)
	assert_eq(ward.ripple,0.0)
	assert_null(body.burn)
	c.statuses.erase("divine_protection")
	ward._process(.01)
	assert_eq(body.ward,ward)
	c.statuses.erase("holy_water")
	ward._process(.01)
	assert_null(body.ward)


func test_exorcism_refund() -> void:
	var b := _battle(["bandit"])
	var c := b.state.enemies()[0]
	_cast(b,"exorcism",[c.id]).seek(2000)
	assert_eq(c.hp,c.max_hp)
	assert_eq(b.state.get_c("malachai").res,10)
	assert_null(b.stage_node.actors[c.id].burn)


func test_independent_burn_clocks_and_cleanup() -> void:
	var original := Settings.graphics
	for n in [3,5,10,15]:
		Settings.graphics = "high" if n in [3,15] else ("low" if n==5 else "medium")
		var b := _battle(["skeleton","zombie","drowned"])
		# Extend just this fixture beyond the campaign formation limit.
		for i in range(3,n):
			var kind: String = ["vampire","marine_ghost","skeleton","zombie","drowned"][i%5]
			var extra := b.state.add_enemy("extra_%d"%i,kind)
			var body := b.stage_node.add_actor(extra.id,kind,Vector2(45+i%5*60,124+71*(i/5)),i*.17)
			Receiver.new().setup(body,extra,b.stage_node)
		var enemies := b.state.enemies()
		for c in enemies:
			c.hp = 500
			c.max_hp = 500
			b.bui.shown_hp[c.id] = c.hp
		var first: BattleActor = b.stage_node.actors[enemies[0].id]
		_cast(b,"smite",[first.id]).seek(2000)
		var emitter := first.burn
		assert_not_null(emitter)
		emitter.step(.25)
		for c in enemies.slice(1): assert_null(b.stage_node.actors[c.id].burn)
		var wrath := _cast(b,"wrath_of_heaven",[])
		wrath.seek(400)
		assert_eq(first.burn,emitter)
		assert_eq(emitter.age,0.0)
		wrath.seek(2000)
		emitter.step(.35)
		assert_eq(b.stage_node.actors[enemies[1].id].burn.age,0.0)
		for c in enemies:
			var target: BattleActor = b.stage_node.actors[c.id]
			var hp := c.hp
			assert_lt(hp,500)
			assert_not_null(target.burn)
			target.burn.step(3.6)
			assert_null(target.burn)
			assert_eq(c.hp,hp)
	Settings.graphics = original
