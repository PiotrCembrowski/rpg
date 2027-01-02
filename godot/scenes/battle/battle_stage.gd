class_name BattleStage
extends Node2D
## The battle's World node inside the 640×360 PixelStage (5_battle.md §1). Its children are
## the ten layers, back to front; the node itself is offset by the screen shake, so every
## layer shakes together in whole pixels and the UI does not.
##
## Hit-stop: the stage clock (idle life, particles, motion) stops for a time while real
## time and the action timeline go on.

const LAYERS: Array[String] = [
	"bg", "ground_lights", "shadows", "afterimages", "actors", "glows", "vfx", "fog", "vignette", "flash",
]
const RING_COLOR := Color8(201, 169, 97)
const AFTERIMAGE_COLOR := Color8(90, 100, 140)
const SHADOW_INNER := Color8(2, 3, 4, 170)
const SHADOW_OUTER := Color8(2, 3, 4, 60)

static var _shadow_cache: Dictionary[int, Texture2D] = {}

var stage_t: float = 0.0
var real_t: float = 0.0
var frozen: bool = false          # capture mode: no idle life, no flicker
var actors: Dictionary[String, BattleActor] = {}
var ring: ActiveRing
var flash_rect: ColorRect
var _layers: Dictionary[String, Node2D] = {}
var _last_contact := -1.0
var _hitstop_left: float = 0.0
var _shake: Dictionary = {}
var _flash: Dictionary = {}
var _particles: Array = []  # BattleVfx.Particles (freed ones drop out)


func _init() -> void:
	name = "World"
	for l: String in LAYERS:
		var n := Node2D.new()
		n.name = l
		add_child(n)
		_layers[l] = n


func layer(n: String) -> Node2D:
	return _layers[n]


## `variant` (optional) reuses an arena with another fog: {id, fogColor}. The fog keeps its
## shape and alpha; its colour is scaled so that its mean becomes fogColor (riverbank_tint:
## the graveyard with green-grey water fog until a riverbank arena exists).
func setup(arena: String, variant: Dictionary = {}) -> void:
	var dir: String = "res://assets/battle/arena/"
	var background := "lakeshore" if variant.get("id","") == "riverbank_tint" else arena
	Paint.place_image(layer("bg"), Paint.arena(background), Rect2(-4,-4,648,368))
	if variant.has("fogColor"):
		var fog_tex := load(dir + "graveyard_fog.png") as Texture2D
		var fog := _sprite(layer("fog"),fog_tex)
		fog.modulate = fog_tint(fog_tex.get_image(), Color(str(variant["fogColor"])))
	ring = ActiveRing.new()
	ring.stage = self
	ring.visible = false
	flash_rect = ColorRect.new()
	flash_rect.size = Vector2(640, 360)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/screen_flash.gdshader")
	flash_rect.material = m
	flash_rect.visible = false
	layer("flash").add_child(flash_rect)


## The modulate that moves the fog's alpha-weighted mean colour to `target` (may exceed 1).
static func fog_tint(img: Image, target: Color) -> Color:
	var sum := Vector3.ZERO
	var w: float = 0.0
	for y: int in range(0, img.get_height(), 2):
		for x: int in range(0, img.get_width(), 2):
			var c: Color = img.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b) * c.a
			w += c.a
	if w <= 0.0:
		return Color.WHITE
	var m: Vector3 = sum / w
	return Color(target.r / maxf(m.x, 0.01), target.g / maxf(m.y, 0.01), target.b / maxf(m.z, 0.01))


func _sprite(parent: Node2D, tex: Texture2D) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.texture = tex
	parent.add_child(s)
	return s


func add_actor(id: String, sprite_id: String, feet: Vector2, phase: float) -> BattleActor:
	var a := BattleActor.new(self, id, sprite_id, feet)
	a.phase = phase
	a.idle_on = not frozen
	a.flicker_on = not frozen
	actors[id] = a
	# The ring sits over the shadows, under the fighters.
	if ring.get_parent() != null:
		ring.get_parent().remove_child(ring)
	layer("shadows").add_child(ring)
	a.update(real_t)
	return a


func freeze() -> void:
	frozen = true
	for a: BattleActor in actors.values():
		a.idle_on = false
		a.flicker_on = false
		a.update(real_t)


func _process(delta: float) -> void:
	real_t += delta
	var sd: float = delta
	if _hitstop_left > 0.0:
		var used: float = minf(_hitstop_left, delta)
		_hitstop_left -= used
		sd = delta - used
	if not frozen:
		stage_t += sd
	for a: BattleActor in actors.values():
		a.update(real_t)
		if a.reaction: a.reaction.step(delta*1000*Settings.battle_speed_mult())
	_sort_actors()
	if not frozen:
		_drip(sd)
	var keep: Array = []
	for p: Variant in _particles:
		if is_instance_valid(p):
			(p as BattleVfx.Particles).step(sd)
			if is_instance_valid(p) and not (p as Node).is_queued_for_deletion():
				keep.append(p)
	_particles = keep
	_update_shake(delta)
	_update_flash(delta)
	ring.queue_redraw()


## Combatants sorted by feet y, then x.
func _sort_actors() -> void:
	var list: Array[BattleActor] = []
	for a: BattleActor in actors.values():
		list.append(a)
	list.sort_custom(func(x: BattleActor, y: BattleActor) -> bool:
		var fx: Vector2i = x.draw_feet()
		var fy: Vector2i = y.draw_feet()
		return fx.y < fy.y or (fx.y == fy.y and fx.x < fy.x))
	for i: int in list.size():
		var body := list[i]
		var visual: Node2D = body.reaction if body.reaction and body.reaction.visible else body.sprite
		layer("actors").move_child(body.pose if body.pose else visual,i)


## All victims on the same beat share a sound and one camera impulse.
func contact(hit: Dictionary) -> void:
	var power: float = 0.26+hit.tier*0.46+float(hit.crit)*0.63+float(hit.fatal)*0.45
	if hit.role=="aldric" and hit.tier>=2: power *= 1.16
	if hit.outcome=="block": power *= 0.56
	hitstop(hit.pause/Settings.battle_speed_mult())
	if _last_contact==real_t: return
	if real_t-_last_contact<0.24: power *= 0.45
	_last_contact = real_t
	impulse(hit.axis,power)
	Audio.sfx("hit_heavy" if power>1.3 else "hit")


func hitstop(ms: float) -> void:
	_hitstop_left = maxf(_hitstop_left, ms / 1000.0)


func in_hitstop() -> bool:
	return _hitstop_left > 0.0


## Shake by px in a random direction, steps times over dur_ms (whole pixels).
func shake(px: int, steps: int, dur_ms: float) -> void:
	if frozen or Fx.capture_mode or not Settings.screen_shake:
		return
	_shake = {"px": px, "steps": steps, "dur": dur_ms / 1000.0, "t": 0.0, "step": -1}


func impulse(direction: Vector2,force: float) -> void:
	if frozen or Fx.capture_mode or not Settings.screen_shake or Settings.motion_level==0:
		return
	_shake = {"axis":direction,"px":force*Settings.motion_level,"dur":0.16,"t":0.0}


func _update_shake(delta: float) -> void:
	if _shake.is_empty():
		position = Vector2.ZERO
		return
	_shake["t"] = float(_shake["t"]) + delta
	var d: float = float(_shake["dur"])
	if float(_shake["t"]) >= d:
		_shake = {}
		position = Vector2.ZERO
		return
	if _shake.has("axis"):
		var p: float = _shake.t/d
		position = _shake.axis*_shake.px*cos(p*TAU)*(1-p)*(1-p)
		return
	var step: int = int(float(_shake["t"]) / (d / int(_shake["steps"])))
	if step != int(_shake["step"]):
		_shake["step"] = step
		var a: float = Fx.rng.randf() * TAU
		var px: int = int(_shake["px"])
		position = Vector2(roundi(cos(a) * px), roundi(sin(a) * px))


## The radial screen flash (layer 10): strength held for hold_ms, then faded over fade_ms.
func screen_flash(center: Vector2, radius: Vector2, strength: float, hold_ms: float, fade_ms: float) -> void:
	_flash = {"s": strength, "hold": hold_ms / 1000.0, "fade": fade_ms / 1000.0, "t": 0.0}
	var m: ShaderMaterial = flash_rect.material
	m.set_shader_parameter("center", center)
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("strength", strength)
	flash_rect.visible = true


## Sets the flash for a point in its life (timelines drive it in timeline time).
func flash_at(t_s: float) -> void:
	if _flash.is_empty():
		return
	_flash["t"] = t_s
	_apply_flash()


func _update_flash(delta: float) -> void:
	if _flash.is_empty() or _flash.get("driven", false):
		return
	_flash["t"] = float(_flash["t"]) + delta
	_apply_flash()


func _apply_flash() -> void:
	var t: float = float(_flash["t"])
	var hold: float = float(_flash["hold"])
	var fade: float = float(_flash["fade"])
	var k: float = 1.0 if t <= hold else clampf(1.0 - (t - hold) / maxf(0.001, fade), 0.0, 1.0)
	(flash_rect.material as ShaderMaterial).set_shader_parameter("strength", float(_flash["s"]) * k)
	if k <= 0.0:
		_flash = {}
		flash_rect.visible = false


func drive_flash(on: bool) -> void:
	if not _flash.is_empty():
		_flash["driven"] = on


## A silhouette of a sprite (afterimages): opaque pixels in one colour.
func afterimage(tex: Texture2D, feet: Vector2i, alpha: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.texture = tex
	s.position = Vector2(feet) - BattleActor.ANCHOR
	s.scale = Vector2(128,128) / tex.get_size()
	s.flip_h = tex is AtlasTexture
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/silhouette.gdshader")
	m.set_shader_parameter("fill", Color(AFTERIMAGE_COLOR, alpha))
	s.material = m
	layer("afterimages").add_child(s)
	return s


func set_afterimage_alpha(s: Sprite2D, alpha: float) -> void:
	(s.material as ShaderMaterial).set_shader_parameter("fill", Color(AFTERIMAGE_COLOR, alpha))


func add_particles(p: BattleVfx.Particles) -> void:
	layer("vfx").add_child(p)
	_particles.append(p)


## Contact shadow (5_battle.md §1, layer 3): an outer (w+12)×11 ellipse at 0.24 and an
## inner w×7 one at 0.67, around the feet point. The texture's origin is (−w/2−6, −6).
static func shadow_texture(w: int) -> Texture2D:
	if _shadow_cache.has(w):
		return _shadow_cache[w]
	var hw: int = w / 2
	var img := Image.create(2 * (hw + 6) + 1, 12, false, Image.FORMAT_RGBA8)
	var inner: Color = SHADOW_INNER
	var outer: Color = SHADOW_OUTER
	var both := Color(inner.r, inner.g, inner.b, 1.0 - (1.0 - inner.a) * (1.0 - outer.a))
	for y: int in 12:
		for x: int in img.get_width():
			var px: int = x - hw - 6
			var py: int = y - 6
			var in_outer: bool = _in_box_ellipse(px, py, -hw - 6, -6, hw + 6, 5)
			var in_inner: bool = _in_box_ellipse(px, py, -hw, -4, hw, 3)
			if in_inner:
				img.set_pixel(x, y, both)
			elif in_outer:
				img.set_pixel(x, y, outer)
	var tex := ImageTexture.create_from_image(img)
	_shadow_cache[w] = tex
	return tex


## A filled ellipse in an inclusive pixel box, like PIL's ellipse (within a few pixels).
static func _in_box_ellipse(px: int, py: int, x0: int, y0: int, x1: int, y1: int) -> bool:
	var cx: float = (x0 + x1) / 2.0
	var cy: float = (y0 + y1) / 2.0
	var rx: float = (x1 - x0) / 2.0 + 0.5
	var ry: float = (y1 - y0) / 2.0 + 0.5
	return pow((px - cx) / rx, 2.0) + pow((py - cy) / ry, 2.0) <= 1.0


## The active hero's dotted ring (5_battle.md §6): 2×1 dots every 12° on a 26×7 ellipse,
## turning 12° every 150 ms.
class ActiveRing:
	extends Node2D
	var stage: BattleStage
	var feet: Vector2i = Vector2i.ZERO

	func _draw() -> void:
		var turn: int = 0 if stage.frozen else int(stage.real_t / 0.15)
		for i: int in 30:
			var a: float = deg_to_rad(float(i * 12 + turn * 12))
			# int() truncates toward zero, as in the reference composer.
			var x: int = feet.x + int(26.0 * cos(a))
			var y: int = feet.y + int(7.0 * sin(a))
			draw_rect(Rect2(x, y, 2, 1), BattleStage.RING_COLOR)


## Drowned bodies drip: 1 px #6A8A88 drops from the lower half of the body (2 per second per
## dripping actor, sprites.json "drips"), falling to the feet.
var _drip_acc: Dictionary = {}
var _drip_rng := RandomNumberGenerator.new()
var _drips: BattleVfx.Particles = null


func _drip(dt: float) -> void:
	for a: BattleActor in actors.values():
		if a.dead or not bool(a.def.get("drips", false)):
			continue
		var acc: float = float(_drip_acc.get(a.id, _drip_rng.randf())) + 2.0 * dt
		while acc >= 1.0:
			acc -= 1.0
			if _drips == null or not is_instance_valid(_drips) or _drips.is_queued_for_deletion():
				_drips = BattleVfx.Particles.new()
				_drips.gravity = 90.0
				add_particles(_drips)
			var box: Rect2 = a.target_box()
			var p := Vector2(roundf(_drip_rng.randf_range(box.position.x + 4, box.end.x - 4)),
					roundf(_drip_rng.randf_range(box.get_center().y, box.end.y - 14)))
			var fall: float = maxf(4.0, float(a.draw_feet().y) - p.y)
			_drips.add(p, Vector2.ZERO, BattleVfx.WATER_DARK, sqrt(2.0 * fall / 90.0))
		_drip_acc[a.id] = acc
