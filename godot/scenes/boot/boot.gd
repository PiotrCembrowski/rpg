extends Node
## Boot: Data, Settings and the theme are loaded by then (autoloads); go to the title,
## or run capture mode: -- --capture=<name> --place=<json>.


func _ready() -> void:
	var args: Dictionary = parse_args(OS.get_cmdline_user_args())
	if args.has("verify-export"):
		_verify_export()
		return
	if args.has("drive") and OS.is_debug_build():
		# Dev driver from a file outside the build (exported debug builds ignore -s).
		var runner: Node = (load(str(args["drive"])) as GDScript).new()
		runner.name = "DriveRunner"
		get_tree().root.add_child.call_deferred(runner)
	if OS.is_debug_build() and not Data.errors.is_empty():
		_show_errors()
		if not args.has("capture"):
			return
	if args.has("capture"):
		_capture(str(args["capture"]), str(args.get("place", "{\"title\": true}")), args)
		return
	if ResourceLoader.exists(Router.PLACES["title"]):
		Router.go({"title": true})
	else:
		Router.go({"test_pattern": true})


static func parse_args(argv: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for a: String in argv:
		if a.begins_with("--") and "=" in a:
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1]
		elif a.begins_with("--"):
			out[a.substr(2)] = true
	return out


func _capture(capture_name: String, place_json: String, args: Dictionary) -> void:
	Fx.capture_mode = true
	Fx.seed_rng(12345)
	Router.instant = true
	var place: Variant = JSON.parse_string(place_json)
	if not (place is Dictionary):
		push_error("capture: --place is not a JSON object: " + place_json)
		get_tree().quit(2)
		return
	if args.has("state"):
		Debug.apply_capture_state(str(args["state"]))
	await Router.go(place)
	for i: int in 10:
		await get_tree().process_frame
	if Router.current != null and Router.current.has_method("capture_ready"):
		await Router.current.capture_ready()
		for i: int in 3:
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	Debug.capture_now(capture_name)
	get_tree().quit()


## -- --verify-export: prints the ExportCheck result and quits (0 = ok, 1 = failed).
func _verify_export() -> void:
	var r: Dictionary = ExportCheck.run()
	print("export check: %s · %d json · %d bin · %d data images" % ["OK" if r["ok"] else "FAILED", r["json"], r["bin"], r["images"]])
	for e: String in r["errors"]:
		printerr("export check: " + e)
	get_tree().quit(0 if r["ok"] else 1)


func _show_errors() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var panel := ColorRect.new()
	panel.color = Color("#1a0606")
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(panel)
	var label := Label.new()
	label.position = Vector2(48, 48)
	label.size = Vector2(1824, 984)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("#E8D49A"))
	label.text = "Data errors (debug build):\n\n" + "\n".join(Data.errors)
	layer.add_child(label)
