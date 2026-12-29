class_name FlatActor
extends Node2D
## A 40×64 character in a flat scene: a Node2D at the feet (for Y-sort) with the sprite
## offset so feet row 60 sits on it. Simulation position stays float; drawing is rounded.

signal arrived

const SPEED: float = 60.0

var id: String = ""
var sim_pos: Vector2 = Vector2.ZERO
var path: PackedVector2Array = PackedVector2Array()
var speed: float = SPEED
var facing: String = "s"
var walking: bool = false
var show_ring: bool = false
var anims: AnimationSet
var sprite: Sprite2D
var ring: ActorRing
var mat: ShaderMaterial
var costume: Sprite2D
var _t: float = 0.0


func _init(actor_id: String = "", texture_path: String = "", feet_row: int = 60) -> void:
	id = actor_id
	name = "Actor_" + actor_id
	anims = AnimationSet.for_sprite(texture_path)
	ring = ActorRing.new()
	ring.visible = false
	add_child(ring)
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.texture = anims.fallback
	var w: int = sprite.texture.get_width() if sprite.texture != null else 40
	sprite.offset = Vector2(-w / 2, -feet_row)
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/actor.gdshader")
	sprite.material = mat
	var shadow := Sprite2D.new()
	shadow.texture = BattleStage.shadow_texture(34)
	shadow.scale = Vector2(0.85,0.72)
	add_child(shadow)
	add_child(sprite)
	if id == "aldric":
		mat.set_shader_parameter("walker",Paint.sheet("walk"))
		mat.set_shader_parameter("knight",true)
		return
	var tex := Paint.figure(id)
	if tex:
		costume = Paint.place_image(self,tex,Rect2(-31,-61,62,62))
		costume.z_index = sprite.z_index
		sprite.visible = false


func place(p: Vector2) -> void:
	sim_pos = p
	path = PackedVector2Array()
	walking = false
	position = sim_pos.round()


func set_tint(f: float) -> void:
	mat.set_shader_parameter("tint", Color(f, f, f, 1.0))
	if costume:
		costume.self_modulate = Color(f,f,f).lerp(Color.WHITE, 0.45)


func set_ring(on: bool, rows: Array[String] = PixelGlyphs.RING_36x13, outer: Color = Color("#C9A961"), inner: Color = Color("#786439")) -> void:
	ring.visible = on
	ring.rows = rows
	ring.palette = {"O": outer, "i": inner}
	ring.queue_redraw()


func walk_path(p: PackedVector2Array, spd: float = SPEED) -> void:
	path = p
	speed = spd
	walking = not p.is_empty()


func stop() -> void:
	path = PackedVector2Array()
	walking = false


## Moves along the path; returns true on the frame it arrives.
func step_path(delta: float) -> bool:
	if path.is_empty():
		return false
	var r: Dictionary = FlatRules.follow_path(sim_pos, path, speed * delta)
	sim_pos = r["pos"]
	path = r["path"]
	if r["heading"] != Vector2.ZERO:
		facing = AnimationSet.direction_of(r["heading"])
	position = sim_pos.round()
	if path.is_empty():
		walking = false
		arrived.emit()
		return true
	return false


func _process(delta: float) -> void:
	_t += delta
	if costume:
		costume.flip_h = "w" in facing
		var cycle := _t * (13.0 if walking else 2.4)
		var rise := sin(cycle) * (1.2 if walking else 0.48) * Settings.motion_level if not Fx.capture_mode else 0.0
		costume.position.y = -61 + rise
	if id == "aldric":
		Paint.stride(mat, facing, walking, _t * anims.fps)
	var tex: Texture2D = anims.frame("walk" if walking else "idle", facing, _t)
	if tex != null and tex != sprite.texture:
		sprite.texture = tex


class ActorRing:
	extends Node2D
	var rows: Array[String] = PixelGlyphs.RING_36x13
	var palette: Dictionary = {}

	func _draw() -> void:
		PixelGlyphs.draw(self, rows, Vector2i(rows[0].length() / 2, rows.size() / 2 - 2), Vector2.ZERO, palette)
