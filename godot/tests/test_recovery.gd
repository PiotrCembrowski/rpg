extends GutTest

const RecoveryRules = preload("res://recovery/recovery.gd")
var rules: RecoveryRules


func before_each() -> void:
	rules = preload("res://recovery/recovery.tres").duplicate()
	GameState.reset()
	GameState.flags.silver = 30


func after_each() -> void:
	GameState.reset()


func test_injury_thresholds_and_rounding() -> void:
	for hp: int in range(1,201):
		assert_eq(rules.nights_required(hp,200),0 if hp == 200 else (1 if hp >= 100 else 2))
	assert_eq(rules.nightly(103),52)
	assert_eq(rules.nights_required(0,200),0)
	assert_eq(rules.nights_required(1,103),2)


func test_shared_room_follows_the_most_injured_living_guest() -> void:
	GameState.party.aldric.hp = 91
	GameState.party.elira.hp = 1
	GameState.party.garron.hp = 0
	GameState.party.elira.corruption = 43
	var quote: Dictionary = rules.estimate(2)
	assert_eq(quote.needed,2)
	assert_eq(quote.cost,20)
	var nights: Array = rules.book(quote)
	assert_eq(nights.size(),2)
	assert_eq(GameState.party.aldric.hp,-1)
	assert_eq(GameState.party.elira.hp,-1)
	assert_eq(GameState.party.garron.hp,0)
	assert_eq(GameState.party.elira.corruption,43)
	assert_eq(Campaign.silver(),10)
	assert_eq(GameState.time_hours,6.0)
	assert_eq(GameState.flags.trade_hours,32.0)
	assert_true(rules.book(quote).is_empty())
	assert_eq(Campaign.silver(),10)


func test_partial_stay_can_be_affordable_when_full_recovery_is_not() -> void:
	GameState.flags.silver = 10
	GameState.party.aldric.hp = 35
	assert_true(rules.book(rules.estimate(2)).is_empty())
	assert_eq(GameState.time_hours,22.0)
	assert_eq(GameState.party.aldric.hp,35)
	assert_eq(rules.book(rules.estimate(1)).size(),1)
	assert_eq(GameState.party.aldric.hp,125)
	assert_eq(Campaign.silver(),0)
	assert_true(rules.book(rules.estimate(1)).is_empty())


func test_invalid_or_stale_quote_and_optional_healthy_stay() -> void:
	assert_eq(rules.estimate(1).needed,0)
	for n: int in [-1,0,2]:
		assert_true(rules.book(rules.estimate(n)).is_empty())
	var old: Dictionary = rules.estimate(1)
	rules.room_price = 12
	assert_true(rules.book(old).is_empty())
	assert_eq(rules.book(rules.estimate(1)).size(),1)
	assert_eq(Campaign.silver(),18)
	assert_eq(GameState.time_hours,6.0)


func test_inspector_values_affect_preview_and_payment() -> void:
	rules.recovery_per_night = 0.25
	rules.room_price = 3
	GameState.party.aldric.hp = 1
	var quote: Dictionary = rules.estimate(3)
	assert_eq(quote.needed,4)
	assert_eq(quote.rows[0].after,136)
	assert_eq(rules.book(quote).size(),3)
	assert_eq(GameState.party.aldric.hp,136)
	assert_eq(Campaign.silver(),21)


func test_level_and_potions_clear_partial_steps() -> void:
	GameState.party.aldric.hp = 23
	GameState.party.aldric.corruption = 18
	rules.walk(27)
	Progression.from_data().add_xp("aldric",GameState.party.aldric,200)
	var hero := BattleState.for_party(GameState.party).get_c("aldric")
	assert_eq(hero.level,4)
	assert_eq(hero.hp,216)
	assert_eq(hero.hp,hero.max_hp)
	assert_eq(hero.corruption,18)
	assert_false(GameState.party.aldric.has("walk_distance"))
	GameState.party.aldric.hp = 200
	rules.walk(15)
	assert_true(GameState.use_item("health_potion","aldric").ok)
	assert_false(GameState.party.aldric.has("walk_distance"))


func test_fractional_walk_survives_saves_and_never_revives() -> void:
	GameState.party.aldric.hp = 22
	GameState.party.garron.hp = 0
	rules.walk(14.25)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	assert_true(GameState.from_dict(snapshot))
	rules.walk(13.5)
	assert_eq(GameState.party.aldric.hp,22)
	rules.walk(0.25)
	assert_eq(GameState.party.aldric.hp,23)
	rules.walk(14*200)
	assert_eq(GameState.party.aldric.hp,123)
	assert_eq(GameState.party.garron.hp,0)
	rules.walk(14*200)
	assert_eq(GameState.party.aldric.hp,-1)
	assert_false(GameState.party.aldric.has("walk_distance"))
	rules.walk(27)
	assert_false(GameState.party.aldric.has("walk_distance"))


func test_same_distance_at_different_frame_rates() -> void:
	for fps: int in [30,60,144]:
		GameState.party.aldric.hp = 5
		GameState.party.aldric.erase("walk_distance")
		for frame: int in fps:
			rules.walk(140.0/fps)
		assert_eq(GameState.party.aldric.hp,10)


func test_two_nights_refresh_daily_stock_and_save_the_dawn() -> void:
	var shop := Apothecary.at("town")
	assert_eq(shop.trade("health_potion","Buy",1),"")
	GameState.party.aldric.hp = 1
	assert_eq(shop.left("health_potion","Buy"),9)
	var stay: Array = rules.book(rules.estimate(2))
	assert_eq(stay[0].rows[0].after,91)
	assert_eq(stay[1].rows[0].after,180)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	assert_true(GameState.from_dict(snapshot))
	assert_eq(shop.left("health_potion","Buy"),10)
	assert_eq(GameState.party.aldric.hp,-1)
	assert_eq(GameState.time_hours,6.0)
	assert_eq(Campaign.silver(),6)
