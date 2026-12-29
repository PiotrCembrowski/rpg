class_name BattleVfx
extends RefCounted
## Battle effects drawn in stage pixels (5_battle.md §5): slash arcs, sparks and bone
## shards, arrows and the holy column. Every pixel lands on a whole stage pixel.

const SPARK_COLORS: Array[Color] = [Color8(255, 240, 200), Color8(232, 200, 120), Color8(220, 214, 190)]
const BONE := Color8(190, 180, 150)
const HOLY := Color("#E8B860")
const IVORY := Color("#F4ECD2")


## Three concentric arcs (radii, widths and colours from the spec), swept clockwise from
## deg[0] to deg[1]. `shown` hides the arc before `from_deg` (an erasing sweep).
class SlashArc:
	extends Node2D
	var center := Vector2i.ZERO
	var from_deg: float = 120.0
	var to_deg: float = 300.0
	var head_deg: float = 300.0   # drawn up to here
	var tail_deg: float = 120.0   # drawn from here
	var bands: Array[Dictionary] = []

	func setup(c: Vector2i, radii: Array, deg: Array) -> void:
		center = c
		from_deg = float(deg[0])
		to_deg = float(deg[1])
		tail_deg = from_deg
		head_deg = to_deg
		var spec: Array = [[Color8(255, 246, 214, 255), 3], [Color8(232, 200, 120, 230), 2], [Color8(201, 169, 97, 160), 1]]
		for i: int in 3:
			bands.append({"r": int(radii[i]), "color": spec[i][0], "w": int(spec[i][1]), "px": _ring(int(radii[i]), int(spec[i][1]))})

	func _ring(r: int, w: int) -> Array[Vector3]:
		var out: Array[Vector3] = []
		var ro: float = r + 0.5
		var ri: float = r - w + 0.5
		for y: int in range(-r - 1, r + 2):
			for x: int in range(-r - 1, r + 2):
				var d2: float = x * x + y * y
				if d2 <= ro * ro and d2 > ri * ri:
					var a: float = fposmod(rad_to_deg(atan2(y, x)), 360.0)
					out.append(Vector3(x, y, a))
		return out

	func _draw() -> void:
		for b: Dictionary in bands:
			for p: Vector3 in b["px"]:
				if _in_sweep(p.z):
					draw_rect(Rect2(center.x + p.x, center.y + p.y, 1, 1), b["color"])

	func _in_sweep(a: float) -> bool:
		var lo: float = tail_deg
		var hi: float = head_deg
		if a < from_deg - 0.001:
			a += 360.0
		return a >= lo - 0.001 and a <= hi + 0.001


## Pixel particles with gravity, fading out over life. step() runs on the stage clock.
class Particles:
	extends Node2D
	var parts: Array[Dictionary] = []   # {p: Vector2, v: Vector2, c: Color, w: int, life: float, age: float, line: bool}
	var gravity: float = 260.0

	func add(p: Vector2, v: Vector2, c: Color, life: float, w: int = 1, line: bool = false) -> void:
		parts.append({"p": p, "v": v, "c": c, "w": w, "life": life, "age": 0.0, "line": line})

	func step(dt: float) -> void:
		if dt <= 0.0:
			return
		var alive: Array[Dictionary] = []
		for q: Dictionary in parts:
			q["age"] = float(q["age"]) + dt
			if float(q["age"]) >= float(q["life"]):
				continue
			q["v"] = (q["v"] as Vector2) + Vector2(0, gravity * dt)
			q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * dt
			alive.append(q)
		parts = alive
		queue_redraw()
		if parts.is_empty():
			queue_free()

	func _draw() -> void:
		for q: Dictionary in parts:
			var c: Color = q["c"]
			c.a *= clampf(1.0 - float(q["age"]) / float(q["life"]), 0.0, 1.0)
			var p := Vector2i(roundi((q["p"] as Vector2).x), roundi((q["p"] as Vector2).y))
			if Settings.graphics == "high":
				var start := Vector2(p)
				var tail := (q["v"] as Vector2).limit_length(115.0)*0.047
				draw_line(start-tail,start,Color(c,c.a*0.42),1.25,true)
				if c.r > 0.65 or c.b > 0.56:
					draw_circle(start,2.7,Color(c,c.a*0.16))
			if q["line"]:
				# A bone shard: (x,y)–(x+2,y−1)
				draw_rect(Rect2(p.x, p.y, 2, 1), c)
				draw_rect(Rect2(p.x + 2, p.y - 1, 1, 1), c)
			else:
				draw_rect(Rect2(p.x, p.y, int(q["w"]), 1), c)


## Elira's arrow: a 1 px line with a 3 px head, from a to b.
class Arrow:
	extends Node2D
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var p: float = 0.0

	func _draw() -> void:
		var dir: Vector2 = (b - a).normalized()
		var head: Vector2 = a.lerp(b, p)
		for i: int in 12:
			var q: Vector2 = head - dir * i
			var col: Color = Color("#E8DFC8") if i < 3 else Color("#8C7A5A")
			draw_rect(Rect2(roundi(q.x), roundi(q.y), 1, 1), col)
		var n := Vector2(-dir.y, dir.x)
		for s: float in [-1.0, 1.0]:
			var q2: Vector2 = head - dir * 2 + n * s
			draw_rect(Rect2(roundi(q2.x), roundi(q2.y), 1, 1), Color("#E8DFC8"))


## Malachai's holy column: a thin dithered warm column that falls from above onto a point.
class HolyColumn:
	extends ColorRect
	func setup(foot: Vector2i, width: int, color: Color) -> void:
		size = Vector2(width, foot.y + 4)
		position = Vector2(foot.x - width / 2, 0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/holy_column.gdshader")
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("origin", position)
		material = m
		set_progress(0.0, 1.0)

	## fall: 0..1, how far down the column has fallen; k: brightness.
	func set_progress(fall: float, k: float) -> void:
		var m: ShaderMaterial = material
		m.set_shader_parameter("fall", fall)
		m.set_shader_parameter("k", k)


## Sparks and bone shards bursting from a point (Oath Strike, 5_battle.md §5).
static func burst(stage: BattleStage, at: Vector2, sparks: int, shards: int, rng: RandomNumberGenerator) -> Particles:
	var ps := Particles.new()
	for i: int in sparks:
		var a: float = rng.randf() * TAU
		var rr: float = rng.randf_range(6.0, 36.0)
		var p := Vector2(at.x + 6 + rr * cos(a), at.y + 16 + rr * sin(a) * 0.8)
		var v := Vector2(cos(a), sin(a) * 0.8) * rng.randf_range(30.0, 90.0)
		ps.add(p, v, SPARK_COLORS[rng.randi_range(0, 2)], 0.4, 1 + (i % 2))
	for i: int in shards:
		var a2: float = rng.randf_range(3.6, 5.6)
		var r0: float = rng.randf_range(10.0, 30.0)
		var p2 := Vector2(at.x + r0 * cos(a2), at.y + 20 + r0 * sin(a2))
		ps.add(p2, Vector2(cos(a2), sin(a2)) * rng.randf_range(50.0, 110.0), BONE, 0.4, 1, true)
	stage.add_particles(ps)
	return ps


## Pale motes rising (prayer, holy skills): restrained, ivory and gold.
static func motes(stage: BattleStage, around: Rect2, n: int, rng: RandomNumberGenerator) -> Particles:
	var ps := Particles.new()
	ps.gravity = -20.0
	for i: int in n:
		var p := Vector2(rng.randf_range(around.position.x, around.end.x), rng.randf_range(around.position.y + around.size.y * 0.3, around.end.y))
		ps.add(p, Vector2(0, -rng.randf_range(8.0, 20.0)), IVORY if i % 2 == 0 else HOLY, rng.randf_range(0.6, 1.0))
	stage.add_particles(ps)
	return ps


const SMOKE := Color("#8A8890")
const SMOKE_DARK := Color("#5A5860")


## Smoke and Run: a puff of 1 px smoke over the body, drifting up and out as he vanishes.
static func smoke_puff(stage: BattleStage, box: Rect2, rng: RandomNumberGenerator) -> Particles:
	var ps := Particles.new()
	ps.gravity = -30.0
	var c: Vector2 = box.get_center()
	for i: int in 40:
		var a: float = rng.randf() * TAU
		var r: float = rng.randf_range(2.0, box.size.x * 0.45)
		var p := Vector2(c.x + r * cos(a), c.y + r * sin(a) * 1.4)
		ps.add(p.round(), Vector2(cos(a), sin(a) - 0.6) * rng.randf_range(10.0, 34.0), SMOKE if i % 3 else SMOKE_DARK, rng.randf_range(0.5, 0.9))
	stage.add_particles(ps)
	return ps


const WATER := Color("#9AB0C4")
const WATER_DARK := Color("#6A8A88")


## A hit on a waterlogged body: 6–10 water pixels thrown out of the target box.
static func water_spray(stage: BattleStage, box: Rect2, rng: RandomNumberGenerator) -> Particles:
	var ps := Particles.new()
	var c: Vector2 = box.get_center()
	for i: int in rng.randi_range(6, 10):
		var a: float = rng.randf_range(PI * 1.05, PI * 1.95)  # upward fan
		var p := Vector2(c.x + rng.randf_range(-6, 6), c.y + rng.randf_range(-10, 6))
		ps.add(p.round(), Vector2(cos(a), sin(a)) * rng.randf_range(40.0, 95.0), WATER if i % 3 else WATER_DARK, rng.randf_range(0.35, 0.55))
	stage.add_particles(ps)
	return ps


## The puddle under a collapsing Drowned: a flat ring (1 px, dithered) that spreads from
## 4 to 22 px wide over `ms` and fades.
static func puddle_ring(stage: BattleStage, feet: Vector2, ms: float) -> Node2D:
	var r := PuddleRing.new()
	r.feet = feet.round()
	r.life = ms / 1000.0 + 0.4
	stage.add_particles(r)
	return r


class PuddleRing:
	extends Particles
	var feet: Vector2
	var life: float = 0.9
	var age: float = 0.0

	func step(dt: float) -> void:
		if dt <= 0.0:
			return
		age += dt
		queue_redraw()
		if age >= life:
			queue_free()

	func _draw() -> void:
		var k: float = clampf(age / life, 0.0, 1.0)
		var rx: float = 4.0 + 18.0 * k
		var ry: float = maxf(1.0, rx * 0.3)
		var last := Vector2i(-9999, -9999)
		for i: int in 48:
			var a: float = TAU * i / 48.0
			var q := Vector2i(roundi(feet.x + cos(a) * rx), roundi(feet.y + sin(a) * ry))
			# Fades by Bayer: fewer pixels as it spreads.
			if q != last and Fx.bayer(q.x, q.y) < 1.0 - k:
				draw_rect(Rect2(Vector2(q), Vector2.ONE), WATER)
			last = q


# --- humans (bandits and hooligans prompt §2) -----------------------------------------------

const BLOOD := Color("#8A2A24")
const BLOOD_DARK := Color("#5A1A18")
const GLASS := Color("#4A8A5C")
const GLASS_LIGHT := Color("#9ACAA8")
const DUST := Color("#8A7A62")
const DUST_DARK := Color("#5E5444")


## A hit on a living man: a few 1 px sparks thrown out of the target box. blood_small in dark
## reds; glass_spark (the Tavern Brawler's bottle) the same spark in bottle greens.
static func hit_spark(stage: BattleStage, box: Rect2, kind: String, rng: RandomNumberGenerator) -> Particles:
	var ps := Particles.new()
	var c: Vector2 = box.get_center()
	var cols: Array[Color] = [BLOOD, BLOOD_DARK]
	if kind == "glass_spark":
		cols = [GLASS_LIGHT, GLASS]
	for i: int in rng.randi_range(5, 8):
		var a: float = rng.randf_range(PI * 1.1, PI * 1.9)
		var p := Vector2(c.x + rng.randf_range(-5, 5), c.y + rng.randf_range(-12, 2))
		ps.add(p.round(), Vector2(cos(a), sin(a)) * rng.randf_range(30.0, 80.0), cols[i % 2], rng.randf_range(0.25, 0.45))
	stage.add_particles(ps)
	return ps


## A townsman runs off: a low 1 px dust puff at his feet.
static func dust_puff(stage: BattleStage, feet: Vector2, rng: RandomNumberGenerator) -> Particles:
	var ps := Particles.new()
	ps.gravity = -12.0
	for i: int in 14:
		var p := Vector2(feet.x + rng.randf_range(-8, 8), feet.y - rng.randf_range(0, 3))
		ps.add(p.round(), Vector2(rng.randf_range(-30, 6), -rng.randf_range(2, 14)), DUST if i % 3 else DUST_DARK, rng.randf_range(0.3, 0.55))
	stage.add_particles(ps)
	return ps
