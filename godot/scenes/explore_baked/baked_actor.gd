class_name BakedActor
extends Node2D
## A character in a baked scene: its frame drawn at its projected feet, depth-tested
## per pixel against the scene (a crop of depth.bin under the sprite, rebuilt only when it
## moves), with a contact shadow drawn before it and a light tint. The node itself sits at
## the background origin; z_index comes from the scene's x + y ranking. NPCs have one idle
## frame; an actor given an AnimationSet (the player) shows its idle or walk frame for
## `facing` instead, and is never flipped.

const SHADOW_RX: int = 12
const SHADOW_RY: float = 3.5

var id: String = ""
var preset: String = ""
## World position of the feet (float; drawing is rounded).
var sim: Vector3 = Vector3.ZERO
var flip: bool = false
## Pixels the sprite is raised this frame (idle or walk bob).
var lift: int = 0
## Idle/walk frames per direction; null for a single-frame NPC.
var anims: AnimationSet = null
var facing: String = "s"
var walking: bool = false
## Seconds into the walk cycle.
var anim_t: float = 0.0
var sprite: Sprite2D
var shadow: Sprite2D
var mat: ShaderMaterial
var shadow_mat: ShaderMaterial
var _crop_tex: ImageTexture
var _shadow_tex: ImageTexture
var _key: Array = []
var _shadow_key: Array = []
## The sprite row the feet stand on (−1: four rows above the bottom, the town sprites).
var feet_row: int = -1
## The contact shadow ellipse (25×7 in town; the world walker's is 9×3).
var shadow_size: Vector2i = Vector2i(SHADOW_RX * 2 + 1, 7)
## Rows cut from the bottom of the sprite (wading in marsh water).
var wade_rows: int = 0

static var _shadow_images: Dictionary[Vector2i, ImageTexture] = {}


func _init(actor_id: String = "", texture: Texture2D = null) -> void:
	id = actor_id
	name = "Baked_" + actor_id
	shadow = Sprite2D.new()
	shadow.name = "Shadow"
	shadow.centered = false
	shadow.texture = shadow_texture()
	shadow_mat = ShaderMaterial.new()
	shadow_mat.shader = preload("res://shaders/contact_shadow.gdshader")
	shadow.material = shadow_mat
	add_child(shadow)
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.centered = false
	sprite.texture = texture
	sprite.z_index = 1
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/actor.gdshader")
	if id == "player":
		mat.set_shader_parameter("walker",Paint.sheet("walk"))
		mat.set_shader_parameter("knight",true)
	mat.set_shader_parameter("depth_test", true)
	mat.set_shader_parameter("depth_lo_hi", true)
	sprite.material = mat
	add_child(sprite)


## The w×h ellipse; 25×7 is the one of tools/preview_baked_scene.py: (i/12)² + (j/3.5)² ≤ 1.
static func shadow_texture(sz: Vector2i = Vector2i(SHADOW_RX * 2 + 1, 7)) -> ImageTexture:
	if _shadow_images.has(sz):
		return _shadow_images[sz]
	var img := Image.create_empty(sz.x, sz.y, false, Image.FORMAT_RGBA8)
	var rx: float = (sz.x - 1) / 2.0
	var ry: float = sz.y / 2.0
	var hy: int = (sz.y - 1) / 2
	for j: int in range(-hy, sz.y - hy):
		for i: int in range(-int(rx), int(rx) + 1):
			if pow(i / rx, 2) + pow(j / ry, 2) <= 1.0:
				img.set_pixel(i + int(rx), j + hy, Color.WHITE)
	_shadow_images[sz] = ImageTexture.create_from_image(img)
	return _shadow_images[sz]


func set_shadow_size(sz: Vector2i) -> void:
	shadow_size = sz
	shadow.texture = shadow_texture(sz)
	_shadow_key = []


## Where the scene hides the sprite, draw a dithered dark silhouette instead (world map).
func set_silhouette(on: bool) -> void:
	mat.set_shader_parameter("silhouette_when_hidden", on)


## A white pulse over the whole sprite (0..1).
func set_flash(k: float, c: Color = Color.WHITE) -> void:
	mat.set_shader_parameter("flash", k)
	mat.set_shader_parameter("flash_color", c)


func set_animations(a: AnimationSet) -> void:
	anims = a
	flip = false
	_apply_frame()


func _apply_frame() -> void:
	if anims == null:
		return
	if id == "player":
		Paint.stride(mat, facing, walking, anim_t * anims.fps)
	var tex: Texture2D = anims.frame("walk" if walking else "idle", facing, anim_t)
	if tex != null and tex != sprite.texture:
		sprite.texture = tex


func size() -> Vector2i:
	return Vector2i(sprite.texture.get_size()) if sprite.texture != null else Vector2i(29, 62)


## Places the sprite and shadow for the current sim/flip/lift and rebuilds the depth crops
## when the drawn rect or depth changed.
func refresh(proj: Dictionary, depth: BakedDepth) -> void:
	_apply_frame()
	var feet: Vector2 = BakedRules.project(proj, sim)
	var s: Vector2i = size()
	var tl: Vector2i = BakedRules.sprite_top_left(feet, s, feet_row)
	var top: int = tl.y - lift
	var feet_depth: float = sim.x + sim.y + sim.z
	sprite.position = Vector2(tl.x, top)
	sprite.flip_h = flip
	var key: Array = [tl.x, top, s, snappedf(feet_depth, 0.01), snappedf(feet.y, 0.01), flip]
	if key != _key:
		_key = key
		var img: Image = depth.crop_image(tl.x, top, s.x, s.y)
		if _crop_tex == null:
			_crop_tex = ImageTexture.create_from_image(img)
		else:
			_crop_tex.update(img)
		mat.set_shader_parameter("depth_crop", _crop_tex)
		mat.set_shader_parameter("feet_depth", feet_depth)
		mat.set_shader_parameter("feet_row", feet.y - top)
		mat.set_shader_parameter("flip_h", flip)
	mat.set_shader_parameter("wade_rows", wade_rows)
	var sx: int = floori(feet.x) - (shadow_size.x - 1) / 2
	var sy: int = floori(feet.y) - (shadow_size.y - 1) / 2
	shadow.position = Vector2(sx, sy)
	var skey: Array = [sx, sy, snappedf(feet_depth, 0.01), snappedf(feet.y, 0.01)]
	if skey != _shadow_key:
		_shadow_key = skey
		var simg: Image = depth.crop_image(sx, sy, shadow_size.x, shadow_size.y)
		if _shadow_tex == null:
			_shadow_tex = ImageTexture.create_from_image(simg)
		else:
			_shadow_tex.update(simg)
		shadow_mat.set_shader_parameter("depth_crop", _shadow_tex)
		shadow_mat.set_shader_parameter("top_depth", feet_depth + 2.0 * (sy - feet.y))


func set_tint(c: Color) -> void:
	mat.set_shader_parameter("tint", Color(c.r, c.g, c.b, 1.0))


## The screen rect of the sprite (background pixels), for mouse picking.
func screen_rect() -> Rect2:
	return Rect2(sprite.position, Vector2(size()))
