class_name FlatRoomFx
extends RefCounted
## Room effects for flat scenes, read from scene.json "fx" (conditions are locks.json style):
## - bob: {props (id prefix), px, period, when}: prop cut-outs bob while `when` holds.
## - pulse: {hotspot, amount, period, radius, until}: the light at a hotspot pulses ±amount
##   (hero tint within radius, plus the hotspot's green pixels), until `until` holds.
## - consecrated: {when, multiply, heroTint}: a multiply pass over the background.


static func attach(scene: FlatScene) -> void:
	if scene.scene_id == "chapel_square":
		# After the prologue the companions wait on their marks until the party leaves.
		scene.restore_story_cast("prologue_chapel", "prologue_done", "party_left_square")
	var fx: Dictionary = scene.data.get("fx", {})
	if fx.has("bob"):
		_bob(scene, fx["bob"])
	if fx.has("pulse"):
		_pulse(scene, fx["pulse"])
	if fx.has("consecrated"):
		_consecrated(scene, fx["consecrated"])


## TODO(design): a 2-frame bob (0 / −px), all matching props together.
static func _bob(scene: FlatScene, cfg: Dictionary) -> void:
	var sprites: Array[Sprite2D] = []
	var base: Array[Vector2] = []
	for p: Node in scene.sorted_root.get_children():
		if p.has_meta("prop") and str(p.get_meta("prop")["id"]).begins_with(str(cfg["props"])):
			var spr: Sprite2D = p.get_child(0)
			sprites.append(spr)
			base.append(spr.offset)
	var t: Array[float] = [0.0]
	var px: float = float(cfg.get("px", 1))
	var period: float = float(cfg.get("period", 0.5))
	scene._room_fx.append(func(delta: float) -> void:
		t[0] += delta
		var on: bool = LockRules.evaluate(GameState, str(cfg.get("when", "never"))) and not Fx.capture_mode
		var up: bool = on and int(t[0] / period) % 2 == 1
		for i: int in sprites.size():
			sprites[i].offset = base[i] - Vector2(0, px if up else 0.0))


static func _pulse(scene: FlatScene, cfg: Dictionary) -> void:
	var spot: Dictionary = {}
	for h: Dictionary in scene.hotspots:
		if h["id"] == cfg["hotspot"]:
			spot = h
	if spot.is_empty():
		push_warning("fx.pulse: no hotspot '%s' in %s" % [cfg["hotspot"], scene.scene_id])
		return
	var r: Rect2 = spot["bounds"].grow(2)
	var centre: Vector2 = Vector2(r.get_center().x, r.end.y)
	# the hotspot's green pixels, added on top so they brighten with the pulse
	var bg: Image = scene._texture("background").get_image()
	var glow := Image.create(int(r.size.x), int(r.size.y), false, Image.FORMAT_RGBA8)
	for y: int in int(r.size.y):
		for x: int in int(r.size.x):
			var c: Color = bg.get_pixel(int(r.position.x) + x, int(r.position.y) + y)
			if c.g > c.r * 1.3 and c.g > c.b * 1.1:
				glow.set_pixel(x, y, c)
	var spr := Sprite2D.new()
	spr.centered = false
	spr.position = r.position
	spr.texture = ImageTexture.create_from_image(glow)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	spr.material = mat
	spr.z_index = 5
	spr.modulate.a = 0.0
	scene.stage.add_to_stage(spr)
	var amount: float = float(cfg.get("amount", 0.1))
	var period: float = float(cfg.get("period", 2.4))
	var radius: float = float(cfg.get("radius", 56))
	var t: Array[float] = [0.0]
	var wave: Array[float] = [0.0]
	scene._room_fx.append(func(delta: float) -> void:
		t[0] += delta
		var on: bool = not LockRules.evaluate(GameState, str(cfg.get("until", "never"))) and not Fx.capture_mode
		wave[0] = sin(t[0] * TAU / period) if on else 0.0
		spr.modulate.a = maxf(wave[0], 0.0) * amount
		spr.visible = on)
	scene.light_scale_fn = func(p: Vector2) -> float:
		var k: float = clampf(1.0 - p.distance_to(centre) / radius, 0.0, 1.0)
		return 1.0 + wave[0] * amount * k


static func _consecrated(scene: FlatScene, cfg: Dictionary) -> void:
	var rect := ColorRect.new()
	rect.name = "Consecrated"
	rect.size = Vector2(FlatScene.STAGE)
	rect.color = Color(str(cfg.get("multiply", "#FFFFFF")))
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	rect.material = mat
	scene.stage.add_to_stage(rect)
	# right above the background, under props and actors
	var parent: Node = rect.get_parent()
	var bg_node: Node = parent.get_node_or_null("Background")
	parent.move_child(rect, bg_node.get_index() + 1 if bg_node != null else 1)
	var tint: float = float(cfg.get("heroTint", 1.0))
	var when: String = str(cfg.get("when", "never"))
	var apply := func(_d: float) -> void:
		var on: bool = LockRules.evaluate(GameState, when)
		rect.visible = on
	apply.call(0.0)
	scene._room_fx.append(apply)
	scene.light_scale_fn = func(_p: Vector2) -> float:
		return tint if LockRules.evaluate(GameState, when) else 1.0
