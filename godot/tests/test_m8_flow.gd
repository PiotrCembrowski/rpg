extends GutTest
## M8: pause menu rules, quest log contents, export presets and the export self-check.


func before_each() -> void:
	GameState.reset()


func after_each() -> void:
	GameState.reset()


func test_pause_rows_follow_save_rules() -> void:
	assert_true(PauseMenu.row_enabled("save", true, false))
	assert_false(PauseMenu.row_enabled("save", false, true), "no save in cutscenes and battles")
	assert_false(PauseMenu.row_enabled("load", true, false), "load needs a save")
	assert_true(PauseMenu.row_enabled("load", false, true))
	for r: String in ["resume", "options", "quests", "quit"]:
		assert_true(PauseMenu.row_enabled(r, false, false), r)


func test_pause_status_shows_place_and_time() -> void:
	GameState.location = {"name": "Ashford"}
	GameState.time_hours = 1.0 + 40.0 / 60.0
	GameState.play_seconds = 3900.0
	var t: String = PauseMenu.status_text()
	assert_string_contains(t, "Ashford")
	assert_string_contains(t, "%s · 01:40" % Data.text("time.midnight"))
	assert_string_contains(t, "1:05")


func test_quest_log_is_empty_before_the_prologue() -> void:
	assert_eq(QuestLog.entries(GameState).size(), 0)


func test_quest_log_reveals_only_done_and_current_steps() -> void:
	QuestLogic.activate(GameState, "q_ashen_vow")
	var rows: Array[Dictionary] = QuestLog.entries(GameState)
	assert_eq(rows[0]["kind"], "heading")
	assert_eq(rows[1]["text"], "The Ashen Vow")
	assert_eq(rows[2]["kind"], "step")
	assert_true(rows[2]["current"])
	assert_ne(rows[3]["kind"], "step", "the later steps of the main quest stay hidden")
	GameState.set_flag("won_chapel")
	rows = QuestLog.entries(GameState)
	assert_false(rows[2]["current"])
	assert_true(rows[2]["done"])
	assert_true(rows[3]["current"])
	assert_string_contains(str(rows[3]["text"]), "gate")


func test_quest_log_marks_finished_quests() -> void:
	QuestLogic.activate(GameState, "q_ashen_vow")
	GameState.mark_visited("undercroft")
	var found: bool = false
	for r: Dictionary in QuestLog.entries(GameState):
		if r["kind"] == "quest" and r["text"] == "Beneath Saint Jude's":
			found = true
			assert_true(r["done"])
	assert_true(found)


func test_export_presets_keep_json_and_bin() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var platforms: Array[String] = []
	for sec: String in cfg.get_sections():
		if sec.ends_with(".options"):
			continue
		platforms.append(str(cfg.get_value(sec, "platform")))
		assert_eq(str(cfg.get_value(sec, "include_filter")), "*.json, *.bin", sec)
		assert_string_contains(str(cfg.get_value(sec, "exclude_filter")), "tests/*", sec)
	for p: String in ["Windows Desktop", "Linux", "macOS", "Web"]:
		assert_has(platforms, p)


func test_export_check_passes_in_the_project() -> void:
	var r: Dictionary = ExportCheck.run()
	assert_true(r["ok"], str(r["errors"]))
	assert_gt(int(r["json"]), 20)
	assert_eq(int(r["bin"]), 9, "one depth.bin per baked scene and the world map's")
	assert_gt(int(r["images"]), 20)


func test_router_overlays_only_where_allowed() -> void:
	assert_false(Router.overlay_open())
	var title: Place = load("res://scenes/title/title.gd").new()
	assert_false(title.allows_pause())
	title.free()
	var p := Place.new()
	assert_true(p.allows_pause())
	p.free()


func test_ui_fonts_cover_every_ui_string() -> void:
	var missing: Array[String] = []
	var reg: Font = Palette.regular()
	for k: String in Data.doc("text").keys():
		var t: String = str(Data.doc("text")[k])
		if not SymbolFont.covers(reg, t.replace("%s", "").replace("%d", "")):
			missing.append(k)
	for s: String in ["▶", "▼", "▸ –", "■□", "✓"]:
		if not SymbolFont.covers(reg, s):
			missing.append(s)
	assert_eq(missing, [] as Array[String], "strings with glyphs no UI font draws")


func test_symbol_font_glyphs_have_ink() -> void:
	var f: FontFile = SymbolFont.font()
	for k: String in SymbolFont.GLYPHS:
		assert_true(f.has_char(k.unicode_at(0)), k)
	var liga: int = TextServerManager.get_primary_interface().name_to_tag("liga")
	assert_eq(int((Palette.regular() as FontVariation).opentype_features.get(liga, 1)), 0, "ligatures off")


func test_rest_row_only_at_rest_points() -> void:
	assert_false(PauseMenu.rows_for(false).has("rest"))
	assert_eq(PauseMenu.rows_for(true), ["resume", "party", "items", "save", "load", "rest", "options", "quests", "quit"] as Array[String])


func test_rest_until_morning() -> void:
	GameState.time_hours = 22.5
	GameState.party["aldric"]["hp"] = 12
	GameState.rest_until_morning()
	assert_almost_eq(GameState.time_hours, 6.0, 0.0001)
	assert_eq(int(GameState.party["aldric"]["hp"]), -1, "full HP")
	GameState.rest_until_morning()
	assert_almost_eq(GameState.time_hours, 6.0, 0.0001, "at 06:00 a rest lasts a full day")
	GameState.time_hours = 3.0
	GameState.rest_until_morning()
	assert_almost_eq(GameState.time_hours, 6.0, 0.0001)


func test_leaving_the_chapel_square_enters_ashford_town() -> void:
	var sc: Dictionary = JsonIO.read(str(Data.scene_entry("chapel_square")["json"]))
	var outs: Array[String] = []
	for e: Dictionary in sc["exits"]:
		if e["id"] == "to_chapel":
			continue  # the chapel door is locked after the prologue
		outs.append(str(e["id"]))
		assert_eq(str(e["to"]), "ashford", "%s leads into the town, not the world map" % e["id"])
		assert_eq(str(e["spawn"]), "chapel_door", e["id"])
		assert_false(e.has("worldNode"), e["id"])
	assert_eq(outs, ["road_to_manor", "to_town"] as Array[String])
