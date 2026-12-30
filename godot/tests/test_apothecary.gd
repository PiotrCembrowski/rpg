extends GutTest

var shop := Apothecary.at("town")
const GREATER := "greater_health_potion"


func before_each() -> void:
	GameState.reset()
	GameState.set_flag("silver",120)


func after_each() -> void:
	GameState.reset()


func test_purchase_sale_and_repurchase() -> void:
	assert_eq(shop.trade(GREATER,"Buy",2),"")
	assert_eq(Campaign.silver(),102)
	assert_eq(GameState.inventory[GREATER],2)
	assert_eq(shop.left(GREATER,"Buy"),4)
	assert_eq(shop.trade(GREATER,"Sell",2),"")
	assert_eq(Campaign.silver(),110)
	assert_eq(shop.left(GREATER,"Buy back"),2)
	assert_eq(shop.trade(GREATER,"Buy back",2),"")
	assert_eq(Campaign.silver(),102)
	assert_ne(shop.trade(GREATER,"Buy back",1),"")
	assert_eq(GameState.inventory[GREATER],2)
	assert_eq(shop.left(GREATER,"Buy"),4)


func test_invalid_orders_are_atomic() -> void:
	var pack := GameState.inventory.duplicate()
	for n: int in [-1,0,7]:
		assert_ne(shop.trade(GREATER,"Buy",n),"")
	assert_ne(shop.trade("missing","Buy",1),"")
	assert_ne(shop.trade(GREATER,"Sell",1),"")
	assert_ne(shop.trade("holy_water","Sell",1),"")
	assert_eq(Campaign.silver(),120)
	GameState.set_flag("silver",1)
	assert_eq(shop.limit(GREATER,"Buy"),0)
	assert_ne(shop.trade(GREATER,"Buy",1),"")
	assert_eq(GameState.inventory,pack)
	assert_eq(shop.left(GREATER,"Buy"),6)
	assert_eq(Campaign.silver(),1)


func test_capacity_and_unlimited_basics() -> void:
	for city: String in ["town","city","village"]:
		var other := Apothecary.at(city)
		assert_eq(other.left("bandages","Buy"),-1)
		assert_eq(other.left("minor_healing","Buy"),-1)
	var n := shop.limit("minor_healing","Buy")
	assert_eq(n,20)
	assert_eq(shop.trade("minor_healing","Buy",n),"")
	assert_ne(shop.trade("minor_healing","Buy",1),"")
	assert_eq(Campaign.silver(),80)


func test_saved_stock_and_restock_across_midnight() -> void:
	assert_eq(shop.trade(GREATER,"Buy",6),"")
	assert_eq(shop.trade(GREATER,"Sell",1),"")
	GameState.advance_hours(47)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	assert_true(GameState.from_dict(snapshot))
	assert_eq(Apothecary.at("town").left(GREATER,"Buy"),0)
	assert_eq(Apothecary.at("city").left(GREATER,"Buy"),6)
	assert_eq(shop.left(GREATER,"Buy back"),1)
	assert_eq(GameState.inventory[GREATER],5)
	assert_eq(Campaign.silver(),70)
	GameState.advance_hours(1)
	assert_eq(shop.left(GREATER,"Buy"),6)


func test_story_gate_and_regional_stock() -> void:
	assert_eq(shop.left("sacred_elixir","Buy"),0)
	GameState.set_flag("city_saved")
	assert_eq(shop.left("sacred_elixir","Buy"),1)
	assert_eq(Apothecary.at("village").left("sacred_elixir","Buy"),0)


func test_healing_cap_and_dressing() -> void:
	assert_eq(shop.trade("minor_healing","Buy",2),"")
	assert_false(GameState.use_item("minor_healing","aldric").ok)
	GameState.party.aldric.hp = 175
	assert_true(GameState.use_item("minor_healing","aldric").ok)
	assert_eq(GameState.inventory.minor_healing,1)
	assert_eq(BattleState.for_party(GameState.party).get_c("aldric").hp,180)
	GameState.party.aldric.hp = 30
	assert_eq(shop.trade("bandages","Buy",2),"")
	assert_true(GameState.use_item("bandages","aldric").ok)
	assert_false(GameState.use_item("bandages","aldric").ok)
	GameState._process(5)
	assert_eq(GameState.party.aldric.hp,45)
	GameState._process(5)
	assert_eq(GameState.party.aldric.hp,60)
	assert_false(GameState.party.aldric.has("dressing"))


func test_battle_only_vitality_expires() -> void:
	assert_eq(shop.trade("vitality","Buy",2),"")
	assert_false(GameState.use_item("vitality","aldric").ok)
	var s := BattleState.from_game({"E_front_1":"ghoul"},7)
	var hero := s.get_c("aldric")
	s.perform(hero,"item:vitality",["aldric"])
	assert_eq(hero.max_hp,216)
	assert_false(s.item_targets("vitality").has(hero))
	s.end_battle()
	assert_eq(hero.max_hp,180)
	assert_eq(hero.hp,180)


func test_shop_location_restores_the_route_back() -> void:
	var back := {"world":{"pos":[125,300,0],"return_to":{"campaign":"city"}}}
	GameState.location = {"kind":"shop","shop":"city","feet":[940,500],"back":back}
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	assert_true(GameState.from_dict(snapshot))
	var target := PlaceTargets.from_location(GameState.location)
	assert_eq(Router.resolve(target).kind,"shop")
	assert_eq(target.shop,"city")
	assert_eq(target.back.world.return_to.campaign,"city")
	assert_eq(int(target.feet[0]),940)


func test_refreshment_and_sacred_elixir_respect_resource_cap() -> void:
	GameState.set_flag("city_saved")
	assert_eq(shop.trade("greater_mana","Buy",1),"")
	assert_eq(shop.trade("sacred_elixir","Buy",1),"")
	var s := BattleState.from_game({"E_front_1":"ghoul"},7)
	var hero := s.get_c("aldric")
	hero.res = hero.res_max-1
	s.perform(hero,"item:greater_mana",["aldric"])
	assert_eq(hero.res,hero.res_max)
	hero.res = 0
	hero.hp = 5
	hero.corruption = 10
	s.perform(hero,"item:sacred_elixir",["aldric"])
	assert_eq(hero.hp,hero.max_hp)
	assert_eq(hero.res,hero.res_max)
	assert_eq(hero.corruption,0)
