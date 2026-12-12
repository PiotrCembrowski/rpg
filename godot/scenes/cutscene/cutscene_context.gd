class_name CutsceneContext
extends RefCounted
## What cutscene commands act on: the scene, the cast, marks, the dialogue box, fades,
## overlays, and the skip / fast-forward state.

var player: CutscenePlayer
var scene: FlatScene
var script_data: Dictionary
var skipping: bool = false
var paused: bool = false
var dialogue: DialogueView
var _sprites: Dictionary[String, Texture2D] = {}


func _init(p: CutscenePlayer, s: FlatScene, data: Dictionary) -> void:
	player = p
	scene = s
	script_data = data


## Holding confirm fast-forwards: typing ×4, fades ×2.
func fast() -> bool:
	return Input.is_action_pressed("confirm") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func frame() -> void:
	await player.get_tree().process_frame


## Waits `seconds` of cutscene time (stops early when skipping; holds while paused).
func wait(seconds: float, fade_speedup: bool = false) -> void:
	var left: float = seconds
	while left > 0.0 and not skipping:
		var dt: float = player.get_process_delta_time()
		await frame()
		if paused:
			continue
		left -= dt * (2.0 if fade_speedup and fast() else 1.0)


func mark(name: String) -> Vector2:
	var m: Array = script_data.get("marks", {}).get(name, [0, 0])
	return Vector2(float(m[0]), float(m[1]))


func cast(id: String) -> Dictionary:
	return script_data.get("cast", {}).get(id, {})


## The actor for a cast id: the scene's hero for the player hero, else created on first use.
func actor(id: String) -> FlatActor:
	if scene.actors.has(id):
		return scene.actors[id]
	var c: Dictionary = cast(id)
	if c.get("sprite") == null:
		return null
	var a: FlatActor = scene.add_actor(id, str(c["sprite"]), Vector2(-100, -100))
	return a


func sprite_of(id: String) -> Texture2D:
	if not _sprites.has(id):
		var c: Dictionary = cast(id)
		_sprites[id] = load(str(c["sprite"])) if c.get("sprite") != null else null
	return _sprites[id]


func set_black(alpha: float) -> void:
	await Router.fade_to(alpha, 0.0)


func fade(alpha: float, seconds: float) -> void:
	var start: float = Router.fade_alpha()
	var t: float = 0.0
	while t < seconds and not skipping:
		var dt: float = player.get_process_delta_time()
		await frame()
		if paused:
			continue
		t += dt * (2.0 if fast() else 1.0)
		Router.set_fade(lerpf(start, alpha, clampf(t / seconds, 0.0, 1.0)))
	Router.set_fade(alpha)


func caption(text: String, seconds: float) -> void:
	var card := LocationCard.new()
	player.overlay.add_child(card)
	card.show_caption(text)
	card.modulate.a = 0.0
	await _fade_node(card, 1.0, 0.4)
	await wait(seconds)
	await _fade_node(card, 0.0, 0.4)
	card.queue_free()


func _fade_node(n: CanvasItem, to: float, seconds: float) -> void:
	var from: float = n.modulate.a
	var t: float = 0.0
	while t < seconds and not skipping:
		var dt: float = player.get_process_delta_time()
		await frame()
		if paused:
			continue
		t += dt * (2.0 if fast() else 1.0)
		n.modulate.a = lerpf(from, to, clampf(t / seconds, 0.0, 1.0))
	n.modulate.a = to


func _dialogue() -> DialogueView:
	if dialogue == null or not is_instance_valid(dialogue):
		dialogue = DialogueView.new()
		dialogue.name = "DialogueView"
		dialogue.visible = false
		scene.ui.add_child(dialogue)
		dialogue.advanced.connect(func() -> void: player.line_done.emit())
	return dialogue


func say(who: String, text: String) -> void:
	var dv: DialogueView = _dialogue()
	var c: Dictionary = cast(who)
	dv.show_line(str(c.get("name", who)), text, sprite_of(who), c.get("portrait"))
	player.waiting = dv
	await player.line_done
	player.waiting = null
	dv.visible = false


func choose(who: String, options: Array[String]) -> int:
	var dv: DialogueView = _dialogue()
	var c: Dictionary = cast(who)
	player.waiting = dv
	var call := func() -> void:
		var i: int = await dv.choose(str(c.get("name", who)), options, sprite_of(who), c.get("portrait"))
		player.choice_result = i
		player.line_done.emit()
	call.call()
	await player.line_done
	player.waiting = null
	dv.visible = false
	return player.choice_result


func spotlight(hotspot_id: String, seconds: float) -> void:
	var h: Dictionary = {}
	for x: Dictionary in scene.hotspots:
		if x["id"] == hotspot_id:
			h = x
	if h.is_empty():
		return
	var rect := ColorRect.new()
	rect.size = Vector2(FlatScene.STAGE)
	rect.z_index = 35
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/spotlight.gdshader")
	var b: Rect2 = h["bounds"]
	m.set_shader_parameter("center", b.get_center().round())
	m.set_shader_parameter("radius", maxf(24.0, b.size.length() * 0.6))
	m.set_shader_parameter("amount", 0.0)
	rect.material = m
	scene.stage.add_to_stage(rect)
	player.spot = rect
	var t: float = 0.0
	while t < 0.3 and not skipping:
		await frame()
		t += player.get_process_delta_time()
		m.set_shader_parameter("amount", clampf(t / 0.3, 0.0, 1.0))
	await wait(seconds)
	t = 0.0
	while t < 0.3 and not skipping:
		await frame()
		t += player.get_process_delta_time()
		m.set_shader_parameter("amount", 1.0 - clampf(t / 0.3, 0.0, 1.0))
	rect.queue_free()
	player.spot = null


func title_card(text: String, seconds: float) -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.overlay.add_child(root)
	player.card = root
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(black)
	var size: int = 192  # Jacquard 24 at 8× its pixel size: the largest whole size that fits
	for pass_i: int in 2:
		var l := Label.new()
		l.text = text
		l.add_theme_font_override("font", Palette.display())
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", Color("#3E1E1A") if pass_i == 0 else Color("#ECE4D3"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = Vector2(1920, 1080)
		l.position = Vector2(8, 8) if pass_i == 0 else Vector2.ZERO
		root.add_child(l)
	root.modulate.a = 0.0
	await _fade_node(root, 1.0, 0.8)
	await wait(seconds)
	await _fade_node(root, 0.0, 0.8)
	root.queue_free()
	player.card = null


func toast(text: String, sub: String) -> void:
	Toast.show_on(scene.ui, text, sub)


func apply_set(values: Dictionary) -> void:
	for k: String in values:
		GameState.set_flag(k, values[k])
		if k == "aldric_resolve":
			GameState.aldric_resolve = str(values[k])


func run_list(list: Array) -> void:
	for raw: Dictionary in list:
		var c: CutsceneCommand = CutsceneCommand.make(raw)
		if skipping:
			c.apply_skip(self)
			continue
		if c.blocking():
			await c.run(self)
			if skipping and c.skip_after_interrupt():
				c.apply_skip(self)
		else:
			c.run(self)


func give_control(actor_id: String) -> void:
	player.cleanup()
	Router.set_fade(0.0)
	scene.end_cutscene(actor_id, script_data)
