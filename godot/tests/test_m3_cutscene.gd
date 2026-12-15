extends GutTest
## M3: cutscene validation, blocking rules, skip == watch, choice flags, line length.

const SCRIPT_ID := "prologue_chapel"
var _dir: String = "user://test_saves_m3"
var _scene: FlatScene


func before_each() -> void:
	SaveService.dir = _dir
	DirAccess.make_dir_recursive_absolute(_dir)
	GameState.reset()
	Router.instant = true


func after_each() -> void:
	Engine.time_scale = 1.0
	if _scene != null and is_instance_valid(_scene):
		_scene.queue_free()
	_scene = null
	GameState.reset()
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	SaveService.dir = "user://saves"
	Router.instant = false
	Router.set_fade(0.0)


func _errors(d: Dictionary) -> PackedStringArray:
	var c := DataCheck.new("test.json")
	CutsceneData.validate(d, c)
	return c.errors


func _tiny(script: Array) -> Dictionary:
	return {"id": "t", "scene": "chapel_square", "marks": {"a": [10, 10]},
		"cast": {"aldric": {"name": "Aldric", "sprite": "res://assets/heroes/aldric.png", "portrait": null}},
		"script": script}


# --- validation ----------------------------------------------------------------

func test_prologue_validates() -> void:
	assert_eq(_errors(Data.cutscene(SCRIPT_ID)), PackedStringArray())


func test_unknown_command_fails() -> void:
	var e := _errors(_tiny([{"cmd": "dance"}, {"cmd": "control", "actor": "aldric"}]))
	assert_false(e.is_empty())
	assert_string_contains(e[0], "test.json")
	assert_string_contains(e[0], "dance")


func test_actor_not_in_cast_fails() -> void:
	var e := _errors(_tiny([{"cmd": "place", "actor": "count", "at": "a", "face": "S"},
		{"cmd": "control", "actor": "aldric"}]))
	assert_false(e.is_empty())


func test_missing_mark_fails() -> void:
	var e := _errors(_tiny([{"cmd": "place", "actor": "aldric", "at": "nowhere", "face": "S"},
		{"cmd": "control", "actor": "aldric"}]))
	assert_false(e.is_empty())


func test_missing_control_fails() -> void:
	assert_false(_errors(_tiny([{"cmd": "black"}])).is_empty())


func test_bad_choice_option_fails() -> void:
	var e := _errors(_tiny([{"cmd": "choice", "who": "aldric", "options": [{"text": "x", "set": {}, "then": [{"cmd": "nope"}]}]},
		{"cmd": "control", "actor": "aldric"}]))
	assert_false(e.is_empty())


# --- blocking ------------------------------------------------------------------

func test_blocking_rules() -> void:
	assert_false(CutsceneCommand.make({"cmd": "move", "actor": "aldric", "to": "a", "speed": 40, "wait": false}).blocking())
	assert_true(CutsceneCommand.make({"cmd": "move", "actor": "aldric", "to": "a", "speed": 40, "wait": true}).blocking())
	assert_true(CutsceneCommand.make({"cmd": "sfx", "id": "bell_toll", "repeat": 3, "gap": 1.4}).blocking())
	assert_false(CutsceneCommand.make({"cmd": "sfx", "id": "wind_night", "loop": true}).blocking())
	assert_false(CutsceneCommand.make({"cmd": "sfx", "id": "bell_toll", "repeat": 1}).blocking())
	assert_true(CutsceneCommand.make({"cmd": "say", "who": "aldric", "text": "x"}).blocking())
	assert_true(CutsceneCommand.make({"cmd": "caption", "text": "x", "seconds": 1.0}).blocking())


func test_every_prologue_command_has_a_class() -> void:
	for raw: Dictionary in _all_commands(Data.cutscene(SCRIPT_ID).get("script", [])):
		assert_not_null(CutsceneCommand.make(raw), str(raw.get("cmd")))


# --- running the prologue --------------------------------------------------------

func _load_scene() -> FlatScene:
	_scene = (load("res://scenes/explore_flat/flat_scene.tscn") as PackedScene).instantiate()
	add_child(_scene)
	await _scene.enter({"scene": "chapel_square"})
	return _scene


## Plays the prologue; `choice` picks an option; `skip_at` skips once that many lines
## have been shown (-1 = watch to the end). Returns a snapshot of the end state.
func _play(choice: int, skip_at: int) -> Dictionary:
	var scene: FlatScene = await _load_scene()
	var player := CutscenePlayer.new()
	scene.add_child(player)
	Engine.time_scale = 25.0
	var lines: Array[int] = [0]
	var done: Array[bool] = [false]
	player.finished.connect(func() -> void: done[0] = true)
	player.start(scene, Data.cutscene(SCRIPT_ID))
	var frames: int = 0
	while not done[0] and frames < 20000:
		await get_tree().process_frame
		frames += 1
		var dv: DialogueView = player.waiting
		if dv == null or not is_instance_valid(dv):
			continue
		if skip_at >= 0 and lines[0] >= skip_at and not player.ctx.skipping:
			player.skip()
			continue
		if not dv.choices.is_empty():
			dv.choice_index = choice
			dv.advance()
			lines[0] += 1
		elif dv.visible:
			dv.advance()
			if dv.done:
				player.line_done.emit()
				lines[0] += 1
	Engine.time_scale = 1.0
	assert_true(done[0], "cutscene finished")
	return _snapshot(scene)


func _snapshot(scene: FlatScene) -> Dictionary:
	var pos: Dictionary = {}
	for id: String in scene.actors:
		pos[id] = scene.actors[id].sim_pos.round()
	var talk: Array = scene.talkers.keys()
	talk.sort()
	return {"flags": GameState.flags.duplicate(true), "quests": GameState.quests.duplicate(true),
		"resolve": GameState.aldric_resolve, "time": GameState.time_hours, "hero": scene.hero.id,
		"pos": pos, "talkers": talk, "control": scene.control_enabled, "busy": GameState.busy_reason,
		"objective": scene.objective_exit, "fade": Router.fade_alpha(),
		"autosave": SaveService.has_save("autosave")}


func test_watch_gives_control_and_flags() -> void:
	var s: Dictionary = await _play(0, -1)
	assert_true(s["control"])
	assert_eq(s["hero"], "aldric")
	assert_eq(s["busy"], "")
	assert_true(bool(s["flags"].get("prologue_done", false)))
	assert_eq(s["resolve"], "bold")
	assert_eq(str(s["quests"]["q_ashen_vow"]["state"]), "active")
	assert_eq(s["objective"], "road_to_manor")
	assert_eq(s["talkers"], ["elira", "garron", "malachai", "townsfolk"])
	assert_eq(s["pos"]["aldric"], Vector2(352, 244))
	assert_almost_eq(float(s["fade"]), 0.0, 0.001, "faded in")
	assert_true(s["autosave"], "the game saves when control is given")


func test_choice_sets_flags() -> void:
	var s: Dictionary = await _play(2, -1)
	assert_eq(s["resolve"], "duty")
	assert_eq(str(s["flags"]["aldric_resolve"]), "duty")


func test_skip_at_start_equals_watching() -> void:
	var watched: Dictionary = await _play(0, -1)
	_scene.queue_free()
	GameState.reset()
	var skipped: Dictionary = await _play(0, 0)
	assert_eq_deep(skipped, watched)


func test_skip_after_choice_equals_watching() -> void:
	var watched: Dictionary = await _play(1, -1)
	_scene.queue_free()
	GameState.reset()
	var skipped: Dictionary = await _play(1, 17)  # 16 lines + the choice, then skip
	assert_eq(skipped["resolve"], "doubt")
	assert_eq_deep(skipped, watched)


# --- dialogue box ------------------------------------------------------------------

func _all_commands(list: Array) -> Array:
	var out: Array = []
	for raw: Dictionary in list:
		out.append(raw)
		for o: Dictionary in raw.get("options", []):
			out.append_array(_all_commands(o.get("then", [])))
	return out


func test_every_line_fits_three_lines() -> void:
	var sc: Dictionary = Data.cutscene(SCRIPT_ID)
	var font: Font = Palette.regular()
	var texts: Array[Dictionary] = []
	for raw: Dictionary in _all_commands(sc["script"]):
		if raw["cmd"] == "say":
			texts.append({"who": str(raw["who"]), "text": str(raw["text"])})
		elif raw["cmd"] == "choice":
			for o: Dictionary in raw["options"]:
				texts.append({"who": str(raw["who"]), "text": str(o["text"])})
	for who: String in sc.get("afterControl", {}).get("talk", {}):
		texts.append({"who": who, "text": str(sc["afterControl"]["talk"][who])})
	assert_gt(texts.size(), 20)
	var dv := DialogueView.new()
	add_child_autofree(dv)
	for t: Dictionary in texts:
		var c: Dictionary = sc["cast"].get(t["who"], {})
		var tex: Variant = load(str(c["sprite"])) if c.get("sprite") != null else null
		dv.show_line(str(c.get("name", t["who"])), str(t["text"]), tex, c.get("portrait"))
		assert_lte(dv.lines.size(), DialogueLayout.MAX_LINES, str(t["text"]))
		var width: float = DialogueView.RECT.size.x - dv._text_x - 48.0
		for l: String in dv.lines:
			assert_lte(font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, DialogueLayout.FONT_SIZE).x, width, l)


func test_say_count_matches_spec() -> void:
	var main_says: int = 0
	for raw: Dictionary in Data.cutscene(SCRIPT_ID)["script"]:
		if raw["cmd"] == "say":
			main_says += 1
	assert_eq(main_says, 21, "21 lines and one 3-way choice")


func test_portrait_scale_and_frame() -> void:
	var dv := DialogueView.new()
	add_child_autofree(dv)
	var c: Dictionary = Data.cutscene(SCRIPT_ID)["cast"]["malachai"]
	dv.show_line("Father Malachai", "x", load(str(c["sprite"])), c["portrait"])
	assert_true(dv.portrait.visible)
	assert_eq(dv.portrait.size, Vector2(24, 28) * 6)
	dv.show_line("Townsfolk", "x", null, null)
	assert_false(dv.portrait.visible, "no portrait when null")


func test_cast_takes_the_place_of_townsfolk_figures() -> void:
	var scene: FlatScene = await _load_scene()
	scene._stage_opening_cast(SCRIPT_ID)
	var hidden: Array[String] = []
	for p: Node in scene.sorted_root.get_children():
		if p.has_meta("prop") and not p.visible:
			hidden.append(str(p.get_meta("prop")["id"]))
	hidden.sort()
	assert_eq(hidden, ["figure_12.6_5.6", "figure_13.0_6.4"], "only the figures on Garron's mark")
