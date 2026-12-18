extends Node
## Dev driver: runs a JSON list of steps against the real game (see drive.gd for the steps).
## A Node so that it also runs inside an exported debug build, where `-s` scripts are
## ignored: Boot loads it from a file path with `-- --drive=<abs path to this file> --steps=<json>`.

var steps: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	start()


func start() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var file: String = ""
	for a: String in args:
		if a.begins_with("--steps="):
			file = a.substr(8)
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not (raw is Array):
		push_error("drive: no steps in " + file)
		get_tree().quit(2)
		return
	steps = raw
	_run.call_deferred()


func _node(path: String) -> Node:
	return get_tree().root.get_node(path)


func _run() -> void:
	var fx: Node = _node("/root/Fx")
	var router: Node = _node("/root/Router")
	for s: Dictionary in steps:
		if s.has("instant"):
			router.instant = bool(s["instant"])
			fx.capture_mode = bool(s.get("capture_mode", false))
			fx.seed_rng(12345)
		if s.has("state"):
			_node("/root/Debug").apply_capture_state(JSON.stringify(s["state"]))
		if s.has("ensure_title"):  # with -s the main scene never loads; in an export Boot already went
			for i: int in 30:
				await get_tree().process_frame
			if router.current == null and not router.busy:
				await router.go({"title": true})
		if s.has("go"):
			await router.go(s["go"])
		if s.has("wait"):
			for i: int in int(s["wait"]):
				await get_tree().process_frame
		if s.has("wait_until"):  # {"wait_until": "expr", "timeout": s}
			var t0: int = Time.get_ticks_msec()
			while _eval(str(s["wait_until"])) != true and Time.get_ticks_msec() - t0 < int(float(s.get("timeout", 20.0)) * 1000.0):
				await get_tree().process_frame
		if s.has("press"):
			# {"press": a, "repeat": n, "every": s, "until": "expr"} presses up to n times.
			for i: int in int(s.get("repeat", 1)):
				if s.has("until") and _eval(str(s["until"])) == true:
					break
				_action(str(s["press"]), true)
				await get_tree().process_frame
				await get_tree().process_frame
				_action(str(s["press"]), false)
				await get_tree().process_frame
				if s.has("every"):
					await get_tree().create_timer(float(s["every"])).timeout
		if s.has("hold"):
			_action(str(s["hold"]), true)
			await get_tree().create_timer(float(s.get("secs", 0.5))).timeout
			_action(str(s["hold"]), false)
			await get_tree().process_frame
		elif s.has("secs"):
			await get_tree().create_timer(float(s["secs"])).timeout
		if s.has("key"):
			var e := InputEventKey.new()
			e.physical_keycode = ClassDB.class_get_integer_constant("@GlobalScope", str(s["key"])) if false else _key(str(s["key"]))
			e.keycode = e.physical_keycode
			e.pressed = true
			Input.parse_input_event(e)
			await get_tree().process_frame
			var u: InputEventKey = e.duplicate()
			u.pressed = false
			Input.parse_input_event(u)
			await get_tree().process_frame
		if s.has("click_exit"):  # the centre of a flat-scene exit, by id
			for e: Dictionary in router.current.exits:
				if e["data"]["id"] == s["click_exit"]:
					var c: Vector2 = FlatRules.polygon_bounds(e["poly"]).get_center()
					s["click_stage"] = [c.x, c.y]
		if s.has("click_stage"):  # stage pixels of the current place → UI units
			var sp: Array = s["click_stage"]
			var ui_p: Vector2 = router.current.stage.stage_to_ui(Vector2(float(sp[0]), float(sp[1])))
			s["click"] = [ui_p.x, ui_p.y]
		if s.has("move_mouse") or s.has("click"):
			var p: Array = s.get("click", s.get("move_mouse"))
			var phys: Vector2 = get_tree().root.get_final_transform() * Vector2(float(p[0]), float(p[1]))
			var m := InputEventMouseMotion.new()
			m.position = phys
			m.global_position = phys
			Input.parse_input_event(m)
			Input.warp_mouse(phys)
			await get_tree().process_frame
			if s.has("click"):
				for down: bool in [true, false]:
					var b := InputEventMouseButton.new()
					b.button_index = MOUSE_BUTTON_LEFT
					b.pressed = down
					b.position = phys
					b.global_position = phys
					Input.parse_input_event(b)
					await get_tree().process_frame
		if s.has("fps"):
			print("drive: fps %s = %.1f, process %.2f ms" % [s["fps"], Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
		if s.has("eval") or s.has("print"):
			var src: String = str(s.get("eval", s.get("print")))
			var r: Variant = _eval(src)
			if s.has("print"):
				print("drive: ", src, " = ", r)
		if s.has("capture"):
			await RenderingServer.frame_post_draw
			_node("/root/Debug").capture_now(str(s["capture"]))
	get_tree().quit()


func _eval(src: String) -> Variant:
	var ex := Expression.new()
	ex.parse(src, ["Router", "GameState", "Data", "Debug", "Fx", "SaveService", "Settings", "place"])
	var router: Node = _node("/root/Router")
	var r: Variant = ex.execute([router, _node("/root/GameState"), _node("/root/Data"), _node("/root/Debug"),
		_node("/root/Fx"), _node("/root/SaveService"), _node("/root/Settings"), router.current], self)
	if ex.has_execute_failed():
		print("drive: eval failed: ", src, " :: ", ex.get_error_text())
	return r


## Null-safe helpers for expressions (Expression's `and` does not short-circuit):
## here() is the current place's node name ("" while none, or while the Router is busy).
func here() -> String:
	var r: Node = _node("/root/Router")
	if r.current == null or r.busy:
		return ""
	return str(r.current.name)


## A property of the current place, or null.
func prop(n: String) -> Variant:
	var r: Node = _node("/root/Router")
	return null if r.current == null else r.current.get(n)


func _key(k: String) -> int:
	var table: Dictionary = {"KEY_ESCAPE": KEY_ESCAPE, "KEY_ENTER": KEY_ENTER, "KEY_TAB": KEY_TAB, "KEY_M": KEY_M,
		"KEY_Q": KEY_Q, "KEY_E": KEY_E, "KEY_F1": KEY_F1, "KEY_UP": KEY_UP, "KEY_DOWN": KEY_DOWN,
		"KEY_LEFT": KEY_LEFT, "KEY_RIGHT": KEY_RIGHT, "KEY_SPACE": KEY_SPACE, "KEY_BACKSPACE": KEY_BACKSPACE}
	if table.has(k):
		return table[k]
	return OS.find_keycode_from_string(k.trim_prefix("KEY_"))  # KEY_1, KEY_X, KEY_PAGEDOWN ...


func _action(a: String, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = down
	e.strength = 1.0 if down else 0.0
	Input.parse_input_event(e)
