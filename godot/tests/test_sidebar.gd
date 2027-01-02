extends GutTest
## The in-game sidebar (sidebar prompt §9): Profile numbers are the battle's, badges appear
## and clear, the local map's quest marker and projection, the settings store, pausing, and
## where the sidebar may not open.

const TEST_CFG: String = "user://test_sidebar_settings.cfg"

var _scene: Node = null
var _saved_current: Node = null


func before_each() -> void:
	GameState.reset()
	_saved_current = Router.current


func after_each() -> void:
	Input.action_release("move_right")
	if Router.sidebar.is_open:
		Router.sidebar.close()
	get_tree().paused = false
	Router.current = _saved_current
	Router.busy = false
	if _scene != null:
		_scene.queue_free()
		_scene = null
	GameState.busy_reason = ""
	if Settings.path == TEST_CFG:
		Settings.path = Settings.PATH_DEFAULT
		Settings.reset_to_defaults(false)
		Settings.load_settings()
		Settings.apply()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	GameState.reset()


## Loads a place under the Router's place root and makes it the current place (no fades).
func _place(t: Dictionary) -> Node:
	var r: Dictionary = Router.resolve(t)
	_scene = (load(Router.PLACES[r["kind"]]) as PackedScene).instantiate()
	Router.get_node("PlaceRoot").add_child(_scene)
	await _scene.enter(r["target"])
	Router.current = _scene
	return _scene


# --- Profile = battle -------------------------------------------------------------------

func test_profile_values_equal_battle_values_at_levels_1_3_10() -> void:
	for lv: int in [1, 3, 10]:
		for id: String in Data.hero_ids():
			GameState.party[id]["level"] = lv
			GameState.party[id]["hp"] = -1
		var battle: BattleState = BattleState.from_game({}, 1)
		for id: String in Data.hero_ids():
			var m: Dictionary = ProfilePanel.model(id)
			var c: Combatant = battle.get_c(id)
			assert_eq(int(m["level"]), lv, "%s level" % id)
			assert_eq(int(m["max_hp"]), c.max_hp, "%s max HP at %d" % [id, lv])
			assert_eq(int(m["attack"]), c.attack, "%s attack at %d" % [id, lv])
			assert_eq(int(m["defense"]), c.defense, "%s defense at %d" % [id, lv])
			assert_eq(int(m["speed"]), int(c.speed), "%s speed at %d" % [id, lv])
			assert_eq(int(m["faith"]), battle.current_faith(c), "%s faith at %d" % [id, lv])
			assert_eq(int(m["resource"]["max"]), c.res_max, "%s resource max" % id)
			assert_eq(int(m["next"]), battle.progression.xp_to_next(lv), "%s EXP to next" % id)


func test_profile_skills_follow_the_battle_menu_and_all_have_descriptions() -> void:
	for id: String in Data.hero_ids():
		var m: Dictionary = ProfilePanel.model(id)
		var battle: BattleState = BattleState.from_game({}, 1)
		var c: Combatant = battle.get_c(id)
		var menu: Array[String] = []
		for sk: Dictionary in c.skills:
			var locked: String = str(sk.get("lockedUntil", ""))
			if locked.is_empty() or battle.unlocked.has(locked):
				menu.append(str(sk["id"]))
		var shown: Array[String] = []
		for sk: Dictionary in m["skills"]:
			shown.append(str(sk["id"]))
			assert_false(str(sk["desc"]).is_empty(), "%s %s has a description" % [id, sk["id"]])
			if not sk["tag"].is_empty() and sk["kind"] == SbSkillCard.TAG_COST:
				assert_true(sk["tag"].begins_with(str(sk["tag"].to_int())), "a cost tag starts with its number")
		assert_eq(shown, menu, "%s: battle-menu order" % id)


func test_corruption_pips_scale_from_100() -> void:
	GameState.party["aldric"]["corruption"] = 35
	var m: Dictionary = ProfilePanel.model("aldric")
	assert_eq(int(m["corruption"]), 35, "the true number")
	assert_eq(int(m["corruption_pips"]), 4, "35 of 100 → 4 of 10 pips (rounded)")


# --- badges -----------------------------------------------------------------------------

func test_level_badge_appears_and_clears_per_hero() -> void:
	assert_false(SidebarLogic.profile_badge())
	GameState.party["elira"]["level"] = 4
	assert_true(SidebarLogic.profile_badge(), "a level-up shows the Profile badge")
	assert_true(SidebarLogic.hero_unseen("elira"))
	assert_false(SidebarLogic.hero_unseen("aldric"))
	var notices: Array[String] = SidebarLogic.take_notices()
	assert_eq(notices, ["Elira reached level 4"] as Array[String])
	assert_eq(SidebarLogic.take_notices().size(), 0, "each notice once")
	SidebarLogic.mark_hero_seen("aldric")
	assert_true(SidebarLogic.profile_badge(), "seeing another hero does not clear it")
	SidebarLogic.mark_hero_seen("elira")
	assert_false(SidebarLogic.profile_badge())


func test_map_badge_appears_on_a_new_step_and_clears_when_seen() -> void:
	assert_false(SidebarLogic.map_badge())
	QuestLogic.activate(GameState, "q_ashen_vow")
	assert_true(SidebarLogic.map_badge(), "a new quest step shows the Map badge")
	SidebarLogic.mark_map_seen()
	assert_false(SidebarLogic.map_badge())
	GameState.ui["seen_quest_step"] = "q_ashen_vow:an_older_step"
	assert_true(SidebarLogic.map_badge(), "any later step shows it again")


func test_seen_state_is_saved() -> void:
	GameState.party["garron"]["level"] = 3
	SidebarLogic.mark_hero_seen("garron")
	GameState.ui["map_markers"]["ashford"] = [100.0, 200.0]
	GameState.ui["sidebar_last_panel"] = "settings"
	var d: Dictionary = GameState.to_dict()
	GameState.reset()
	assert_true(GameState.from_dict(d))
	assert_eq(int(GameState.ui["seen_levels"]["garron"]), 3)
	assert_eq(GameState.ui["map_markers"]["ashford"], [100.0, 200.0])
	assert_eq(GameState.ui["sidebar_last_panel"], "settings")


func test_an_old_save_gets_ui_defaults() -> void:
	var d: Dictionary = GameState.to_dict()
	d.erase("ui")
	GameState.reset()
	assert_true(GameState.from_dict(d))
	for k: String in ["seen_levels", "notified_levels", "seen_quest_step", "map_markers", "sidebar_last_panel"]:
		assert_true(GameState.ui.has(k), k)
	assert_false(SidebarLogic.profile_badge())


# --- the local map ----------------------------------------------------------------------

func test_morlaine_step_puts_the_marker_on_the_east_gate() -> void:
	QuestLogic.activate(GameState, "q_ashen_vow")
	var q: Dictionary = SidebarLogic.quest_marker("ashford")
	assert_eq(q.get("exit"), "gate_east")
	assert_eq(q.get("label"), "Road to Morlaine House")
	# Without questExits the nearest worldSpawn to Morlaine is the same gate.
	var map: Dictionary = SidebarData.local_map("ashford").duplicate(true)
	map.erase("questExits")
	assert_eq(str(SidebarLogic.quest_exit(map, "morlaine").get("id")), "gate_east")
	# The manor steps point at the location that enters the manor, Morlaine, too.
	assert_eq(SidebarLogic.step_world_location({"marker": {"manor": "G1"}}), "morlaine")


func test_chapel_door_spawn_lands_on_the_chapel() -> void:
	var px: Variant = SidebarLogic.spawn_px(SidebarData.local_map("ashford"), "chapel_door")
	assert_true(px is Vector2)
	assert_lt((px as Vector2).distance_to(Vector2(246, 424)), 4.0, "within 4 px of (246,424): %s" % px)


func test_interiors_use_their_door_on_the_parent_map() -> void:
	assert_eq(SidebarData.local_map_id("chapel"), "ashford")
	assert_eq(SidebarData.local_map_id("ashford"), "ashford")
	assert_eq(SidebarData.local_map_id("manor_foyer"), "", "Morlaine House has no local map")
	var at: Dictionary = SidebarLogic.player_on_map("ashford", "chapel", null)
	assert_true(at["inside"])
	assert_eq(at["door"], "chapel_door")
	assert_lt((at["px"] as Vector2).distance_to(Vector2(246, 424)), 4.0)
	assert_eq(SidebarLogic.sub_location(SidebarData.local_map("ashford"), "chapel_door"), "Chapel square")


func test_sidebar_json_validates() -> void:
	var errs: PackedStringArray = SidebarData.validate(Data.doc("sidebar"), "sidebar.json", Data.hero_ids(), Data.scene_ids())
	assert_eq(errs.size(), 0, "\n".join(errs))
	var bad: Dictionary = Data.doc("sidebar").duplicate(true)
	bad["localMaps"]["ashford"]["questExits"]["morlaine"] = "nowhere"
	bad["settingsDefaults"]["display"]["ambientMotion"] = "wobbly"
	errs = SidebarData.validate(bad, "sidebar.json", Data.hero_ids(), Data.scene_ids())
	assert_eq(errs.size(), 2, "\n".join(errs))


# --- settings ---------------------------------------------------------------------------

func test_settings_persist_and_drive_the_buses() -> void:
	Settings.path = TEST_CFG
	Settings.set_value("music", 30)
	Settings.set_value("sfx", 0)
	Settings.set_value("battle_animations", "fast")
	Settings.set_value("danger_warnings", false)
	Settings.set_value("blood_intensity", 0)
	Settings.set_value("impact_pauses", false)
	Settings.set_value("damage_flashes", false)
	Settings.blood_intensity = 100
	Settings.damage_flashes = true
	Settings.impact_pauses = true
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.3), 0.01)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "0 mutes")
	assert_true(AudioServer.get_bus_index("Ambience") >= 0, "the Ambience bus exists")
	Settings.music = 90
	Settings.battle_animations = "full"
	Settings.load_settings()
	assert_eq(Settings.music, 30, "read back from the file")
	assert_eq(Settings.battle_animations, "fast")
	assert_false(Settings.danger_warnings)
	assert_eq(Settings.blood_intensity,0)
	assert_false(Settings.impact_pauses)
	assert_false(Settings.damage_flashes)
	assert_almost_eq(Settings.battle_speed_mult(), 1.6, 0.001)
	Settings.reset_to_defaults()
	assert_eq(Settings.music, 70, "sidebar.json settingsDefaults")
	assert_eq(Settings.window_mode, "fullscreen")


func test_ambient_motion_is_one_key() -> void:
	Settings.path = TEST_CFG
	Settings.set_value("ambient_motion", "reduced")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TEST_CFG), OK)
	var hits: int = 0
	for sec: String in cfg.get_sections():
		for k: String in cfg.get_section_keys(sec):
			if k.contains("motion"):
				hits += 1
	assert_eq(hits, 1, "one ambient-motion key in the store")
	assert_eq(Settings.motion_level, 0.5, "what the shader reads")


func test_text_speed_and_brightness_live_in_one_place() -> void:
	Settings.path = TEST_CFG
	Settings.set_value("text_speed", "slow")
	var dv := DialogueView.new()
	assert_almost_eq(dv.cps(), DialogueView.CPS * 0.5, 0.01)
	dv.free()
	Settings.set_value("brightness", 100)
	assert_almost_eq(Settings.brightness_mult(), 1.25, 0.001)
	Settings.set_value("brightness", 50)
	assert_almost_eq(Settings.brightness_mult(), 1.0, 0.001)


func test_a_version_1_store_is_converted() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", 4)
	cfg.set_value("video", "fullscreen", false)
	cfg.save(TEST_CFG)
	Settings.path = TEST_CFG
	Settings.load_settings()
	assert_eq(Settings.music, 40)
	assert_eq(Settings.window_mode, "windowed")


# --- pausing and where it may open ------------------------------------------------------

func test_opening_pauses_the_clock_walking_and_npcs() -> void:
	var w: WorldScene = await _place({"world": {"spawn": "ashford_gate_east"}})
	await get_tree().process_frame
	assert_true(Router.sidebar.can_show(), "exploration with control")
	# Walk first, to show the place does move while the menu is closed.
	var start: Vector3 = w.hero.sim
	Input.action_press("move_right")
	for i: int in 6:
		await get_tree().process_frame
	assert_ne(w.hero.sim, start, "walking works before the menu opens")
	assert_true(Router.sidebar.open("profile"))
	assert_true(get_tree().paused)
	assert_true(Router.sidebar.can_process(), "the sidebar keeps running")
	assert_false(w.can_process(), "the place stops")
	var pos: Vector3 = w.hero.sim
	var hours: float = GameState.time_hours
	var walked: float = w.encounter_clock.walked
	var clock: float = w._clock
	var played: float = GameState.play_seconds
	for i: int in 12:
		await get_tree().process_frame
	assert_eq(w.hero.sim, pos, "no walking")
	assert_eq(GameState.time_hours, hours, "the clock stops")
	assert_eq(w.encounter_clock.walked, walked, "no encounter steps")
	assert_eq(w._clock, clock, "NPC animation stops")
	assert_eq(GameState.play_seconds, played)
	Input.action_release("move_right")
	Router.sidebar.close()
	assert_false(get_tree().paused)
	assert_eq(GameState.ui["sidebar_last_panel"], "profile")


func test_it_cannot_open_in_battle_cutscene_dialogue_or_transition() -> void:
	var s: Node = await _place({"scene": "ashford", "spawn": "chapel_door"})
	await get_tree().process_frame
	assert_true(SidebarLogic.available(s))
	GameState.busy_reason = "battle"
	assert_false(Router.sidebar.open(), "a battle is starting")
	GameState.busy_reason = "cutscene"
	assert_false(SidebarLogic.available(s), "a cutscene")
	GameState.busy_reason = ""
	s.control_enabled = false
	assert_false(SidebarLogic.available(s), "director mode / the prologue")
	s.control_enabled = true
	var dv := DialogueView.new()
	s.ui.add_child(dv)
	assert_false(SidebarLogic.available(s), "dialogue")
	dv.free()
	Router.busy = true
	assert_false(SidebarLogic.available(s), "a transition")
	Router.busy = false
	assert_true(SidebarLogic.available(s))
	var battle := Node.new()
	Router.current = battle
	assert_false(SidebarLogic.available(battle), "not an exploration place")
	battle.free()
	Router.current = s
	assert_false(Router.sidebar.is_open)


func test_keys_open_panels_and_cancel_walks_back() -> void:
	await _place({"scene": "ashford", "spawn": "chapel_door"})
	await get_tree().process_frame
	var sb: Sidebar = Router.sidebar
	assert_true(sb.open("map", {"tab": "world"}))
	assert_eq(sb.current, "map")
	assert_eq((sb.panels["map"] as MapPanel).tab_name, "world", "M opens the World tab")
	sb.handle_open_input(_action("ui_down"))
	assert_eq(sb.current, "settings", "↓ moves down the nav")
	sb.handle_open_input(_action("ui_accept"))
	assert_eq(sb.zone, "panel")
	sb.handle_open_input(_action("ui_cancel"))
	assert_eq(sb.zone, "nav", "Cancel in a panel returns to the nav")
	sb.handle_open_input(_action("menu_profile"))
	assert_eq(sb.current, "profile", "1 jumps to Profile")
	sb.handle_open_input(_action("ui_cancel"))
	assert_false(sb.is_open, "Cancel on the nav closes")
	assert_true(sb.open())
	assert_eq(sb.current, "profile", "reopening returns to the last panel")
	sb.close()
	await get_tree().process_frame  # rebuilt panel rows are queue_freed


func test_the_map_marker_is_placed_and_removed() -> void:
	await _place({"scene": "ashford", "spawn": "chapel_door"})
	var sb: Sidebar = Router.sidebar
	sb.open("map", {"tab": "local"})
	var mp: MapPanel = sb.panels["map"]
	mp.cursor = Vector2(500, 300)
	mp.toggle_marker()
	var m: Array = GameState.ui["map_markers"]["ashford"]
	assert_almost_eq(float(m[0]) * 0.261072, 500.0, 0.1, "saved in scene pixels")
	mp.toggle_marker()
	assert_false(GameState.ui["map_markers"].has("ashford"), "Z on the marker removes it")
	sb.close()
	await get_tree().process_frame


func _action(a: String) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	return e
