class_name WorldStageFx
extends Node2D
## What moves on top of the world-map art, inside the 1920×1080 stage (section 11.1):
## bats, the marching objective route, the faint trail of an unpainted road being
## travelled, the selection ring and the player token: the Knight (Aldric's title-screen
## sprite at 1×) standing on his node, walking along the road while travelling.
## Light glows and the water shimmer are shader rects added by WorldMap.

const BAT_UP: Array[Vector2i] = [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-2, -1), Vector2i(2, -1), Vector2i(-3, 0), Vector2i(3, 0)]
const BAT_DOWN: Array[Vector2i] = [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-2, -1), Vector2i(2, -1), Vector2i(-3, 1), Vector2i(3, 1)]
const BAT_COLOR := Color("#08060A")
const DOT := Color("#F2C24E")
const DOT_SPACING: float = 14.0
const DOT_MARCH: float = 10.0  # px per second
const GOLD := Color("#C9A961")
## Rows of the hero sprite below its feet row (heroes.json feetRow 60 of 64).
const FEET_ROW: int = 60

var t: float = 0.0
var show_bats: bool = true
var bats_center: Vector2 = Vector2.ZERO
var bats_radius: Vector2 = Vector2(120, 60)
var bats: Array[Dictionary] = []  # {speed, phase}
var route: PackedVector2Array = PackedVector2Array()
var trail: PackedVector2Array = PackedVector2Array()
var token_at: Vector2 = Vector2.INF
var selected_at: Vector2 = Vector2.INF
var knight: AnimationSet
var token_facing: String = "s"
var token_walking: bool = false
## Seconds into the walk cycle.
var token_anim_t: float = 0.0


func setup(amb: Dictionary, seed_value: int) -> void:
	var b: Dictionary = amb.get("bats", {})
	bats_center = Vector2(float(b["center"][0]), float(b["center"][1]))
	bats_radius = Vector2(float(b["radius"][0]), float(b["radius"][1]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i: int in int(b.get("count", 8)):
		# TODO(design): speeds 0.25–0.6 rad/s, either direction, random phase and a little
		# per-bat wobble of the ellipse.
		bats.append({"speed": rng.randf_range(0.25, 0.6) * (1.0 if rng.randf() < 0.7 else -1.0),
			"phase": rng.randf() * TAU, "wobble": rng.randf_range(0.85, 1.1), "flap": rng.randf() * 0.15})
	knight = AnimationSet.for_sprite(str(Data.hero("aldric")["file"]))


func _draw() -> void:
	if not trail.is_empty():
		_draw_trail()
	if not route.is_empty():
		_draw_route()
	if show_bats:
		_draw_bats()
	if selected_at != Vector2.INF:
		_draw_ring(selected_at)
	if token_at != Vector2.INF:
		_draw_token(token_at.round())


func bat_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for b: Dictionary in bats:
		var a: float = float(b["phase"]) + t * float(b["speed"])
		out.append((bats_center + Vector2(cos(a) * bats_radius.x, sin(a) * bats_radius.y) * float(b["wobble"])).round())
	return out


func _draw_bats() -> void:
	var pos: Array[Vector2] = bat_positions()
	for i: int in pos.size():
		var up: bool = int(floor((t + float(bats[i]["flap"])) / 0.15)) % 2 == 0
		for o: Vector2i in (BAT_UP if up else BAT_DOWN):
			draw_rect(Rect2(pos[i] + Vector2(o), Vector2.ONE), BAT_COLOR)


## 4×4 gold dots every 14 px with a 2 px black outline, marching along the path.
func _draw_route() -> void:
	var total: float = WorldGraph.polyline_length(route)
	var s: float = fmod(t * DOT_MARCH, DOT_SPACING)
	while s < total:
		var p: Vector2 = WorldGraph.point_along(route, s).floor()
		draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color.BLACK)
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), DOT)
		s += DOT_SPACING


func _draw_trail() -> void:
	var total: float = WorldGraph.polyline_length(trail)
	var s: float = 0.0
	while s < total:
		draw_rect(Rect2(WorldGraph.point_along(trail, s).floor() - Vector2.ONE, Vector2(2, 2)), Color(DOT, 0.35))
		s += 6.0


func _draw_ring(p: Vector2) -> void:
	var r: float = 18.0 + 2.0 * sin(t * 4.0)
	draw_arc(p.round(), r, 0.0, TAU, 32, Color(GOLD, 0.9), 2.0)
	draw_arc(p.round(), r + 3.0, 0.0, TAU, 32, Color(0, 0, 0, 0.6), 1.0)


## The Knight's current frame with its feet on the node point, over a dark contact
## shadow and a thin gold ring so he reads against the night map.
func _draw_token(p: Vector2) -> void:
	var tex: Texture2D = token_texture()
	draw_set_transform(p + Vector2(0, -1), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 22.0, Color(0, 0, 0, 0.55))
	draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 40, Color(GOLD, 0.85), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if tex != null:
		draw_texture(tex, token_rect().position)


func token_texture() -> Texture2D:
	if knight == null:
		return null
	return knight.frame("walk" if token_walking else "idle", token_facing, token_anim_t)


## The token's rect (stage pixels), for picking and the "YOU ARE HERE" line.
func token_rect() -> Rect2:
	var tex: Texture2D = token_texture()
	var s: Vector2 = tex.get_size() if tex != null else Vector2(40, 64)
	return Rect2(Vector2(token_at.x - floorf(s.x / 2.0), token_at.y - FEET_ROW), s)
