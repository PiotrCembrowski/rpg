class_name BattleActor
extends RefCounted
## The visuals of one combatant on the battle stage (5_battle.md §1–§5): its sprite
## (layer 5), contact shadow (layer 3), sprite glows (layer 6) and ground light (layer 2),
## idle life, light flicker, flashes, knockback and the death dissolve.

const ANCHOR := Vector2(64, 124)
const GLOW_SPREAD: float = 2.2

var id: String
var sprite_id: String
var def: Dictionary
var feet: Vector2               # the slot (feet point)
var offset: Vector2 = Vector2.ZERO   # action motion (dash, lunge, knockback)
var idle_kind: String = ""
var idle_period: float = 1.6  # sway loop (s); sprites.json idlePeriodS overrides it
var phase: float = 0.0
var idle_on: bool = true
var dead: bool = false
var gone: bool = false          # fully dissolved
var reflected_light := 0.0
var _last_light := 0.0
var light_boost: float = 1.0    # holy skills ramp the crucifix to 2.0; the wraith's fingers brighten
var flicker_on: bool = true

var burn: Node2D
var ward: Node2D
var reaction: Node2D
var pose: Node2D
var sprite: Sprite2D
var shadow: Sprite2D
var glows: Array[Dictionary] = []   # {rect: ColorRect, light: Dictionary, k: float}
var ground: Dictionary = {}         # {rect, light, k}
var mat: ShaderMaterial
var textures: Dictionary[String, Texture2D] = {}

var _stage: BattleStage
var _shadow_w: int = 46
var _flicker: float = 1.0
var _flicker_next: float = 0.0
var _flash_until: float = -1.0


func _init(stage: BattleStage, combatant_id: String, spr: String, feet_point: Vector2) -> void:
	_stage = stage
	id = combatant_id
	sprite_id = spr
	feet = feet_point
	def = Data.battle_sprites().get("sprites", {}).get(spr, {})
	textures["base"] = Paint.figure(spr, load(str(def.get("file", ""))))
	if Data.battle_sprites().get("sprites", {}).has(spr + "_strike"):
		var strike: Dictionary = Data.battle_sprites()["sprites"][spr + "_strike"]
		textures["strike"] = Paint.figure(spr,load(str(strike["file"])))
	match spr:
		"skeleton":
			idle_kind = "sway"
		"ghoul":
			idle_kind = "twitch"
		"wraith":
			idle_kind = "float"
		_:
			idle_kind = "bob"
	if def.has("idle"):
		idle_kind = str(def["idle"])
		idle_period = float(def.get("idlePeriodS", idle_period))
	_shadow_w = int(def.get("shadowWidth", 46))
	sprite = Sprite2D.new()
	sprite.name = id
	sprite.centered = false
	sprite.texture = textures["base"]
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.flip_h = sprite.texture is AtlasTexture and def.get("faces","right") == "left"
	sprite.scale = Vector2(128,128) / sprite.texture.get_size()
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/battle_sprite.gdshader")
	if sprite.texture is AtlasTexture:
		var at := sprite.texture as AtlasTexture
		var atlas_size := at.atlas.get_size()
		mat.set_shader_parameter("vertical_uv",Vector2(at.region.position.y,at.region.size.y)/atlas_size.y)
	mat.set_shader_parameter("spectral", spr in ["marine_ghost","wraith","necromancer"])
	sprite.material = mat
	stage.layer("actors").add_child(sprite)
	shadow = Sprite2D.new()
	shadow.centered = false
	stage.layer("shadows").add_child(shadow)
	for l: Dictionary in def.get("lights", []):
		var rect: ColorRect = _glow_rect(int(ceil(float(l["r"]) * GLOW_SPREAD)) + 1, int(ceil(float(l["r"]) * GLOW_SPREAD)) + 1)
		var m: ShaderMaterial = rect.material
		m.set_shader_parameter("radius", Vector2.ONE * float(l["r"]) * GLOW_SPREAD)
		m.set_shader_parameter("color", Color(str(l["color"])))
		m.set_shader_parameter("steps", 5.0)
		m.set_shader_parameter("falloff_pow", 2.0)
		m.set_shader_parameter("strength", 0.45)
		stage.layer("glows").add_child(rect)
		glows.append({"rect": rect, "light": l, "k": float(l["k"])})
	if def.has("groundLight"):
		var g: Dictionary = def["groundLight"]
		var w: float = float(g["w"])
		var rect2: ColorRect = _glow_rect(int(ceil(w)) + 1, int(ceil(w * 0.28)) + 1)
		var m2: ShaderMaterial = rect2.material
		m2.set_shader_parameter("radius", Vector2(w, w * 0.28))
		m2.set_shader_parameter("color", Color(str(g["color"])))
		m2.set_shader_parameter("steps", 4.0)
		m2.set_shader_parameter("falloff_pow", 1.5)
		m2.set_shader_parameter("strength", 0.35)
		stage.layer("ground_lights").add_child(rect2)
		ground = {"rect": rect2, "light": g, "k": float(g["k"])}


func _glow_rect(hx: int, hy: int) -> ColorRect:
	var rect := ColorRect.new()
	rect.size = Vector2(hx * 2 + 1, hy * 2 + 1)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_meta("half", Vector2i(hx, hy))
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/dither_glow.gdshader")
	m.set_shader_parameter("center", Vector2(hx + 0.5, hy + 0.5))
	m.set_shader_parameter("bayer_local", true)
	rect.material = m
	return rect


## The feet point as drawn (whole pixels), including motion and idle life.
func draw_feet() -> Vector2i:
	var p: Vector2 = feet + offset + idle_offset()
	return Vector2i(roundi(p.x), roundi(p.y))


func idle_offset() -> Vector2:
	if not idle_on or dead:
		return Vector2.ZERO
	var t: float = _stage.stage_t + phase
	if sprite_id in ["zombie","ghoul","drowned","drowned_fisherman"]:
		var drag := sin(t*2.15)
		return Vector2(roundf(drag*1.6),roundf(1.4*drag+sin(t*9)*0.45))*Settings.motion_level
	if sprite_id in ["werewolf","vampire"]:
		return Vector2(roundf(sin(t*2.6)),roundf(cos(t*2.6)*1.6))*Settings.motion_level
	match idle_kind:
		"bob":
			return Vector2(0, 1) if fposmod(t, 1.2) >= 0.6 else Vector2.ZERO
		"twitch":
			return Vector2(0, 1) if fposmod(t, 0.9) >= 0.45 else Vector2.ZERO
		"sway":
			return Vector2(1, 0) if fposmod(t, idle_period) >= idle_period / 2.0 else Vector2.ZERO
		"float":
			return Vector2(0, roundi(2.0 * sin(t * 1.7)))
	return Vector2.ZERO


func use_texture(which: String) -> void:
	if textures.has(which):
		sprite.texture = textures[which]
		sprite.skew = (-0.13 if sprite.flip_h else 0.13) if which == "strike" else 0.0


func flash(color: Color, amount: float = 1.0) -> void:
	mat.set_shader_parameter("flash_color", color)
	mat.set_shader_parameter("flash", amount)


func unflash() -> void:
	mat.set_shader_parameter("flash", 0.0)
	mat.set_shader_parameter("flash_dither", false)


## A dithered flash: `share` of the pixels (Bayer order) in `color`, the rest untouched.
func flash_dithered(color: Color, share: float) -> void:
	mat.set_shader_parameter("flash_color", color)
	mat.set_shader_parameter("flash_dither", true)
	mat.set_shader_parameter("flash", share)


func set_dissolve(p: float, mode: int) -> void:
	mat.set_shader_parameter("dissolve_mode", mode)
	mat.set_shader_parameter("dissolve", p)
	if p >= 1.0:
		gone = true
		sprite.visible = false
		shadow.visible = false


func die() -> void:
	dead = true
	if reaction: reaction.clear()
	if pose:
		pose.release()
	for g: Dictionary in glows:
		(g["rect"] as ColorRect).visible = false
	if not ground.is_empty():
		(ground["rect"] as ColorRect).visible = false


func revive() -> void:
	dead = false
	gone = false
	sprite.visible = true
	shadow.visible = true
	set_dissolve(0.0, 0)
	for g: Dictionary in glows:
		(g["rect"] as ColorRect).visible = true
	if not ground.is_empty():
		(ground["rect"] as ColorRect).visible = true


## Called every frame by the stage.
func update(real_t: float) -> void:
	# Simultaneous casts share the brightest contribution at each figure.
	if reflected_light != _last_light:
		mat.set_shader_parameter("reflected_light",reflected_light)
		_last_light = reflected_light
	reflected_light = 0
	var f: Vector2i = draw_feet()
	var breath := sin((_stage.stage_t+phase)*TAU/idle_period)*0.007 if idle_on and not dead else 0.0
	sprite.scale.y = (128.0+128.0*breath)/sprite.texture.get_height()
	# Pivot at the boots through a lunge or breath.
	sprite.position = Vector2(f) - sprite.transform.basis_xform(ANCHOR * sprite.texture.get_size()/128.0)
	# The shadow stays on the ground: it ignores the float, and shrinks at its top.
	var ground_feet := Vector2i(roundi(feet.x + offset.x + (idle_offset().x if idle_kind == "sway" else 0.0)), roundi(feet.y + offset.y))
	var w: int = _shadow_w
	if idle_kind == "float":
		w -= 2 * maxi(0, -int(idle_offset().y))
	shadow.texture = BattleStage.shadow_texture(w)
	shadow.position = Vector2(ground_feet) + Vector2(-(w / 2) - 6, -6)
	_update_flicker(real_t)
	var k_mult: float = _flicker * light_boost
	for g: Dictionary in glows:
		var rect: ColorRect = g["rect"]
		var l: Dictionary = g["light"]
		var half: Vector2i = rect.get_meta("half")
		var lp := Vector2i(f.x - 64 + int(l["x"]), f.y - 124 + int(l["y"]))
		rect.position = Vector2(lp - half)
		var m: ShaderMaterial = rect.material
		m.set_shader_parameter("gain", float(g["k"]) * k_mult * 0.55)
		m.set_shader_parameter("bayer_origin", rect.position)
	if not ground.is_empty():
		var gr: ColorRect = ground["rect"]
		var gl: Dictionary = ground["light"]
		var half2: Vector2i = gr.get_meta("half")
		var cp := Vector2i(ground_feet.x + int(gl["dx"]), ground_feet.y + int(gl["dy"]))
		gr.position = Vector2(cp - half2)
		var m2: ShaderMaterial = gr.material
		m2.set_shader_parameter("gain", float(ground["k"]) * k_mult)
		m2.set_shader_parameter("bayer_origin", gr.position)


## Ember eyes: k × random 0.7–1.0 every 120–200 ms. The crucifix pulses 0.75–1.0 over
## 2.4 s; the wraith 0.8–1.0.
func _update_flicker(real_t: float) -> void:
	if not flicker_on:
		_flicker = 1.0
		return
	match sprite_id:
		"skeleton":
			if real_t >= _flicker_next:
				_flicker = Fx.rng.randf_range(0.7, 1.0)
				_flicker_next = real_t + Fx.rng.randf_range(0.12, 0.2)
		"malachai":
			_flicker = 0.875 + 0.125 * sin((real_t + phase) * TAU / 2.4)
		"wraith":
			_flicker = 0.9 + 0.1 * sin((real_t + phase) * TAU / 1.9)
		_:
			_flicker = 1.0


## The targetBox in stage pixels, where the actor is drawn now.
func target_box() -> Rect2:
	var b: Array = def.get("targetBox", [0, 0, 128, 128])
	var f: Vector2i = draw_feet()
	var o := Vector2(f) - ANCHOR
	return Rect2(o + Vector2(float(b[0]), float(b[1])), Vector2(float(b[2]) - float(b[0]), float(b[3]) - float(b[1])))


func free_nodes() -> void:
	if burn: burn.queue_free()
	if ward: ward.queue_free()
	if reaction:
		reaction.fx.queue_free()
		if reaction.veil: reaction.veil.queue_free()
		reaction.queue_free()
	if pose:
		pose.release()
	for n: Node in [sprite, shadow]:
		n.queue_free()
	for g: Dictionary in glows:
		(g["rect"] as Node).queue_free()
	if not ground.is_empty():
		(ground["rect"] as Node).queue_free()
