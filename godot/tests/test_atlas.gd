extends GutTest
## End-to-end atlas checks use the shipped grid, hero and input bindings.
var world: WorldScene
var save_dir: String


func before_each() -> void:
	save_dir = SaveService.dir
	SaveService.dir = "user://atlas_tests"
	GameState.reset()
	Debug.encounters_off = true
	world = preload("res://scenes/world2/world_scene.tscn").instantiate()
	add_child(world)
	world.enter({"world":{"spawn":"ashford_gate_east","return_to":{"campaign":"town"}}})


func after_each() -> void:
	for slot: String in ["autosave","1"]:
		if SaveService.has_save(slot):
			DirAccess.remove_absolute(SaveService.slot_path(slot))
	SaveService.dir = save_dir
	Input.action_release("move_right")
	Debug.encounters_off = false
	world.queue_free()
	GameState.reset()


func test_automatic_routes_walk_to_every_trigger() -> void:
	var start := world.hero.sim
	for site: Dictionary in world.locations:
		world.hero.sim = start
		world.trigger = {}
		world.choose_destination(site.id)
		assert_eq(world.selected,site.id)
		var prev := world.ground()
		for p: Vector2 in world.path:
			assert_true(world.grid.segment_free(prev,p,world.body_radius),site.id)
			prev = p
		for i: int in 4000:
			if world.path.is_empty():
				break
			world._move_player(0.0625)
		world._update_trigger()
		assert_eq(world.trigger.get("id",""),site.id)
		assert_lt(world.ground().distance_to(world.arrival_point(site)),0.01,site.id)


func test_click_navigation_and_interrupts() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = world.atlas.labels.morlaine.get_rect().get_center()
	world._unhandled_input(event)
	assert_eq(world.selected,"morlaine")
	assert_gt(world.path.size(),1)
	event.button_index = MOUSE_BUTTON_RIGHT
	world._unhandled_input(event)
	assert_true(world.path.is_empty())
	assert_false(world.click_at(Vector2(2350,600)),"Deep water")
	world.choose_destination("splitwood")
	Input.action_press("move_right")
	world._move_player(0.016)
	assert_true(world.path.is_empty())
	assert_true(world.walking)
	assert_eq(world.marker,Vector3.INF)
	assert_lt(world.velocity.length(),world.walk_speed,"Accelerating")


func test_zoom_anchor_camera_bounds_and_pan() -> void:
	var anchor := Vector2(498,225)
	var land := world.stage_to_bg(anchor)
	world.change_zoom(2.0,anchor)
	for i: int in 90:
		world._move_camera(0.016)
	assert_almost_eq(world.zoom,0.5,0.001)
	assert_almost_eq(world.bg_to_stage(land),anchor,Vector2.ONE*0.1)
	assert_eq(world.clamp_camera(Vector2(-90,6000)),Vector2(0,1080))
	assert_false(world.follow)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	world._unhandled_input(key)
	assert_true(world.follow)
	world.change_zoom(0.01,anchor)
	assert_eq(world.zoom_goal,WorldScene.FIT)


func test_story_updates_route_and_quest_icons() -> void:
	GameState.set_flag("won_chapel")
	QuestLogic.activate(GameState,"q_ashen_vow")
	world.atlas._process(0.016)
	assert_eq(world.atlas.goal,"stonebridge")
	assert_true(world.atlas.icons.has("old_mill"))
	GameState.set_flag("mill_searched")
	GameState.set_flag("crossed")
	world.atlas._process(0.016)
	assert_eq(world.atlas.goal,"splitwood")
	assert_false(world.atlas.icons.has("old_mill"))
	assert_eq(world.atlas.guide[-1],world.arrival_point(world.atlas.locations.splitwood))


func test_save_restores_camera_heading_and_return_chapter() -> void:
	world.zoom_goal = 0.79
	world.route_visible = false
	world.miniature.sector = 7
	world._update_location()
	assert_eq(SaveService.save("1"),OK)
	GameState.reset()
	assert_true(SaveService.load("1"))
	var target := PlaceTargets.from_location(GameState.location)
	assert_eq(target.world.return_to,{"campaign":"town"})
	assert_almost_eq(float(target.world.zoom),0.79,0.001)
	assert_false(target.world.route)
	assert_eq(int(target.world.sector),7)


func test_traders_use_campaign_silver_and_rest_needs_discovery_for_fast_travel() -> void:
	var site: Dictionary = world.atlas.locations.travellers_camp
	assert_false(world.can_fast_travel(site))
	GameState.discover(site.id)
	assert_true(world.can_fast_travel(site))
	GameState.set_flag("silver",8)
	var panel := LocationPanel.new(site)
	world.ui.add_child(panel)
	var count: int = GameState.inventory.get("health_potion",0)
	panel.choose("shop")
	panel.list.chosen.emit(0)
	assert_eq(Campaign.silver(),4)
	assert_eq(int(GameState.inventory.get("health_potion",0)),count+1)


func test_tracking_apothecaries_reaches_the_correct_settlement() -> void:
	for site: String in WorldScene.SHOPS:
		world.trigger = {}
		world.track_world_shop(site)
		assert_eq(world.pharmacy,site)
		for i: int in 4000:
			if world.path.is_empty():
				break
			world._move_player(0.0625)
		world._update_trigger()
		assert_eq(world.trigger.get("id",""),site)
		assert_eq(world.pharmacy,site)
		world._cancel_order()
		assert_eq(world.pharmacy,"")


func test_travel_healing_counts_motion_only() -> void:
	GameState.party.aldric.hp = 20
	var before := world.ground()
	world._move_player(0.1)
	world.cam_pos += Vector2(30,40)
	world._move_player(0.1)
	assert_eq(GameState.party.aldric.hp,20)
	assert_false(GameState.party.aldric.has("walk_distance"))
	world.choose_destination("morlaine")
	var distance := 0.0
	for i: int in 80:
		before = world.ground()
		world._move_player(0.016)
		distance += world.ground().distance_to(before)
	assert_gt(distance,28.0)
	assert_eq(GameState.party.aldric.hp,20+floori(distance/28))
	var held: int = GameState.party.aldric.hp
	world._cancel_order()
	world.encountering = true
	world.walked(280)
	assert_eq(GameState.party.aldric.hp,held)
