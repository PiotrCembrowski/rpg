class_name TownGang
extends Node
## A hooligan gang outside the Ashen Cup at night (humans prompt §5; town_hooligans.json).
## Two or three townsmen stand at standOffsets from the tavern_door spawn, each a depth-tested
## BakedActor (GangMember) with its own 1 px idle bob (0.6–0.9 s); hooligans raise their club
## a pixel every few seconds. They turn to face Aldric within warnUnits, and one of them barks
## a line in a bubble over his head (once every barkEverySec at most). Within chargeUnits, or
## running within chargeIfRunningWithin, they charge: each walks at Aldric on the walk grid at
## chargeSpeedMult × his walk, and the first to reach him starts the brawl. Talked to first,
## they may be sent home: they walk off to the nearest town gate and are gone.
##
## They never block a door: a stand point too near an exit is moved along the street, and
## they are no obstacle to walking. The scene only places them in Ashford (never inside), at
## night, after the prologue (HumanRules.can_appear).

signal brawl
signal gone

enum Mode { STAND, CHARGE, TALK, LEAVE, GONE }

## Reaching Aldric while charging starts the fight (world units).
const CONTACT_UNITS: float = 24.0
## A stand point at least this far from every exit (world units; 32 = 1 m).
const DOOR_CLEAR_UNITS: float = 40.0
## Stand points are nudged along the street in steps of this many units.
const SHIFT_STEP: float = 8.0
## Bubble on screen (s).
const BUBBLE_SEC: float = 2.2
## The hooligan sprite's club: columns from CLUB_X, rows up to CLUB_ROW move up 1 px together
## (the handle's lowest row stays, so the arm reaches up a pixel).
const CLUB_X: int = 21
const CLUB_ROW: int = 18
## Leaving: walk speed × this towards the gate.
const LEAVE_MULT: float = 0.8

var cfg: Dictionary = {}
var scene: Node            # BakedScene
var ids: Array = []        # enemy ids, in stand order
var members: Array[GangMember] = []
var mode: Mode = Mode.STAND
var rng := RandomNumberGenerator.new()
var bubble: SpeechBubble
var _bark_cd: float = 0.0
var _bubble_left: float = 0.0
var _bubble_on: GangMember = null
var _t: float = 0.0
## The last approach result ("", "warn", "charge"), for tools and tests.
var last_approach: String = ""


## Places the gang. `scene` is the BakedScene; `gang` the enemy ids (gangByNight).
func setup(s: Node, gang: Array, c: Dictionary = {}) -> void:
	scene = s
	cfg = c if not c.is_empty() else HumanRules.town_cfg()
	ids = gang.duplicate()
	name = "TownGang"
	var anchor: Array = scene.data.get("spawn", {})[str(cfg.get("anchor", "tavern_door"))]
	var offs: Array = cfg.get("standOffsets", [])
	for i: int in ids.size():
		var o: Array = offs[i % offs.size()]
		var at: Vector2 = stand_point(Vector2(float(anchor[0]) + float(o[0]), float(anchor[1]) + float(o[1])))
		var m := GangMember.new("gang%d_%s" % [i, str(ids[i])], load(str(cfg["sprites"][str(ids[i])])) as Texture2D)
		m.enemy_id = str(ids[i])
		m.preset = str(ids[i])
		Paint.dress(m.mat,"hooded" if m.preset == "hooligan" else m.preset,Vector2(m.size()))
		m.sim = Vector3(at.x, at.y, scene.grid.floor_at(at.x, at.y))
		m.home = at
		var b: Array = cfg.get("idle", {}).get("bobSecRange", [0.6, 0.9])
		m.bob_period = rng.randf_range(float(b[0]), float(b[1]))
		m.bob_phase = rng.randf()
		if m.enemy_id == "hooligan":
			m.make_club_frames()
			m.raise_in = _raise_wait()
		scene.actors_root.add_child(m)
		members.append(m)
	bubble = SpeechBubble.new()
	scene.ui.add_child(bubble)


## A free stand point near `p`, at least DOOR_CLEAR_UNITS from every exit: nudged along the
## street (±x, then ±y, growing steps) until it is.
func stand_point(p: Vector2) -> Vector2:
	var at: Vector2 = scene.grid.nearest_free(p, scene.body_radius)
	if _clear_of_doors(at):
		return at
	for k: int in range(1, 40):
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var q: Vector2 = p + d * SHIFT_STEP * k
			if scene.grid.walkable_at(q.x, q.y) and _clear_of_doors(q):
				return scene.grid.nearest_free(q, scene.body_radius)
	return at


func _clear_of_doors(p: Vector2) -> bool:
	for e: Dictionary in scene.data.get("exits", []):
		var r: Array = e["rect"]
		var rect := Rect2(float(r[0]), float(r[1]), float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))
		var nearest := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
		if p.distance_to(nearest) < DOOR_CLEAR_UNITS:
			return false
	return true


func _raise_wait() -> float:
	var r: Array = cfg.get("idle", {}).get("clubRaiseEverySec", [3.0, 6.0])
	return rng.randf_range(float(r[0]), float(r[1]))


## The member nearest to `p`, and the distance.
func nearest(p: Vector2) -> Dictionary:
	var best: GangMember = null
	var bd: float = INF
	for m: GangMember in members:
		var d: float = p.distance_to(m.pos())
		if d < bd:
			bd = d
			best = m
	return {"member": best, "dist": bd}


func has_brawler() -> bool:
	return HumanRules.refuses(ids, cfg)


## One frame. `player`: Aldric's world position; `running`: Shift held while moving.
func tick(delta: float, player: Vector2, running: bool) -> void:
	_t += delta
	_bark_cd = maxf(0.0, _bark_cd - delta)
	_idle(delta)
	_update_bubble(delta)
	match mode:
		Mode.STAND:
			var n: Dictionary = nearest(player)
			last_approach = HumanRules.approach(float(n["dist"]), running, cfg)
			if float(n["dist"]) <= float(cfg.get("radii", {}).get("warnUnits", 192)):
				_face(player)
			if last_approach == "charge":
				charge(player)
			elif last_approach == "warn" and _bark_cd <= 0.0:
				bark(n["member"])
		Mode.CHARGE:
			var speed: float = BakedRules.WALK_SPEED * float(cfg.get("chargeSpeedMult", 0.9))
			for m: GangMember in members:
				if m.path.is_empty() or m.path[m.path.size() - 1].distance_to(player) > 24.0:
					m.path = scene.grid.find_path(m.pos(), player, scene.body_radius)
				m.follow(delta, speed, scene)
				if m.pos().distance_to(player) <= CONTACT_UNITS:
					mode = Mode.GONE
					brawl.emit()
					return
		Mode.LEAVE:
			var any: bool = false
			for m: GangMember in members:
				if m.visible and m.follow(delta, BakedRules.WALK_SPEED * LEAVE_MULT, scene):
					any = true
				elif m.visible:
					m.visible = false
			if not any:
				vanish()


## The idle: each bobs 1 px on its own period (not while walking); hooligans raise the club.
func _idle(delta: float) -> void:
	var raise_sec: float = float(cfg.get("idle", {}).get("clubRaiseSec", 0.3))
	for m: GangMember in members:
		if m.moving:
			m.lift = 1 if int(_t / 0.25) % 2 == 1 else 0
			continue
		m.lift = 1 if fmod(_t / m.bob_period + m.bob_phase, 1.0) < 0.5 else 0
		if m.club_up_tex != null:
			m.raise_in -= delta
			if m.raise_in <= 0.0:
				m.set_club(true)
				m.raise_in = _raise_wait()
				m.raise_left = raise_sec
			if m.raise_left > 0.0:
				m.raise_left -= delta
				if m.raise_left <= 0.0:
					m.set_club(false)


## Every member turns to Aldric (the sprites face right; flipped to face left on screen).
func _face(player: Vector2) -> void:
	for m: GangMember in members:
		var sd: Vector2 = BakedScene.screen_dir(player - m.pos())
		if absf(sd.x) > 0.5:
			m.flip = sd.x < 0.0


## A random bark from the member nearest Aldric, in a bubble over his head.
func bark(m: GangMember = null) -> void:
	var lines: Array = cfg.get("barks", [])
	if lines.is_empty():
		return
	if m == null:
		m = members[0]
	say_over(m, str(lines[rng.randi_range(0, lines.size() - 1)]))
	_bark_cd = float(cfg.get("barkEverySec", 4.0))


func say_over(m: GangMember, text: String) -> void:
	_bubble_on = m
	_bubble_left = BUBBLE_SEC
	bubble.set_text(text)
	_place_bubble()


func _update_bubble(delta: float) -> void:
	if _bubble_left <= 0.0:
		bubble.visible = false
		return
	_bubble_left -= delta
	_place_bubble()


func _place_bubble() -> void:
	if _bubble_on == null or not is_instance_valid(_bubble_on) or not _bubble_on.visible:
		bubble.visible = false
		return
	var head: Vector2 = scene.bg_to_stage(BakedRules.project(scene.proj, _bubble_on.sim)) \
		+ Vector2(0, -float(_bubble_on.size().y) - 2.0)
	bubble.place(scene.stage.stage_to_ui(head))
	bubble.visible = true


## They come at him.
func charge(player: Vector2) -> void:
	if mode != Mode.STAND:
		return
	mode = Mode.CHARGE
	_bubble_left = 0.0
	bubble.visible = false
	for m: GangMember in members:
		m.set_club(false)
		m.path = scene.grid.find_path(m.pos(), player, scene.body_radius)


## Talk range: within talkUnits of a member Aldric faces, before they charge.
func talk_target(player: Vector2, facing: Vector2) -> GangMember:
	if mode != Mode.STAND:
		return null
	var best: GangMember = null
	var bd: float = INF
	for m: GangMember in members:
		var d: Vector2 = m.pos() - player
		var dist: float = d.length()
		if HumanRules.can_talk(dist, cfg) and dist < bd \
				and (dist < 0.001 or facing.dot(d / dist) >= BakedScene.TALK_FACING):
			bd = dist
			best = m
	return best


## The talk (§5): they recognise him; "Go home…" sends them home unless a brawler refuses;
## "Have it your way." is the fight. Returns "sent_home" or "fight".
func talk(view_parent: Node) -> String:
	mode = Mode.TALK
	_bubble_left = 0.0
	bubble.visible = false
	var t: Dictionary = cfg.get("talk", {})
	var names: Dictionary = {}
	for id: Variant in ids:
		names[str(id)] = str(Data.enemies().get(str(id), {}).get("name", str(id)))
	var lead: String = names.get("hooligan", names.values()[0])
	var dv := DialogueView.new()
	dv.standalone = true
	view_parent.add_child(dv)
	await scene.get_tree().process_frame
	await dv.say(lead, str(t.get("recognise", "")))
	var opts: Array[String] = []
	var results: Array[Dictionary] = []
	for ch: Dictionary in t.get("choices", []):
		opts.append(str(ch.get("text", "")))
		results.append(ch)
	var i: int = await dv.choose(str(Data.hero(BakedScene.PLAYER_HERO).get("name", "Aldric")), opts)
	var ch: Dictionary = results[i]
	var result: String = str(ch.get("result", "fight"))
	if result == "sent_home" and has_brawler():
		await dv.say(names.get(str(ch.get("unlessMember", "brawler")), lead), str(ch.get("refuseLine", "")))
		result = "fight"
	elif result == "sent_home":
		await dv.say(lead, str(t.get("sentHomeLine", "")))
	dv.queue_free()
	if result == "sent_home":
		go_home()
	return result


## Sent home: each walks off to the nearest town gate (world-map exit) and is gone.
func go_home() -> void:
	mode = Mode.LEAVE
	var gates: Array[Vector2] = []
	for e: Dictionary in scene.data.get("exits", []):
		if str(e.get("to", "")) == "world" and scene.data.get("spawn", {}).has(str(e["id"])):
			var g: Array = scene.data["spawn"][str(e["id"])]
			gates.append(scene.grid.nearest_free(Vector2(float(g[0]), float(g[1])), scene.body_radius))
	for m: GangMember in members:
		var best: Vector2 = m.pos()
		for g: Vector2 in gates:
			if best == m.pos() or m.pos().distance_to(g) < m.pos().distance_to(best):
				best = g
		m.path = scene.grid.find_path(m.pos(), best, scene.body_radius)
		m.set_club(false)


func vanish() -> void:
	mode = Mode.GONE
	for m: GangMember in members:
		m.visible = false
	bubble.visible = false
	gone.emit()


func _exit_tree() -> void:
	if bubble != null and is_instance_valid(bubble):
		bubble.queue_free()
	for m: GangMember in members:
		if is_instance_valid(m):
			m.queue_free()


## One townsman of the gang: a depth-tested town sprite with its own idle bob and, for a
## hooligan, a club-up frame (the club's pixels moved up one row; nothing resampled).
class GangMember:
	extends BakedActor
	var enemy_id: String = ""
	var home: Vector2 = Vector2.ZERO
	var bob_period: float = 0.75
	var bob_phase: float = 0.0
	var raise_in: float = 0.0
	var raise_left: float = 0.0
	var club_down_tex: Texture2D
	var club_up_tex: Texture2D
	var path: PackedVector2Array = PackedVector2Array()
	var moving: bool = false

	func pos() -> Vector2:
		return Vector2(sim.x, sim.y)

	func make_club_frames() -> void:
		club_down_tex = sprite.texture
		var img: Image = club_down_tex.get_image()
		if img.is_compressed():
			img.decompress()
		var up: Image = img.duplicate()
		for y: int in range(0, TownGang.CLUB_ROW + 1):
			for x: int in range(TownGang.CLUB_X, img.get_width()):
				up.set_pixel(x, maxi(0, y - 1), img.get_pixel(x, y))
		club_up_tex = ImageTexture.create_from_image(up)

	func set_club(raised: bool) -> void:
		if club_up_tex == null:
			return
		var want: Texture2D = club_up_tex if raised else club_down_tex
		if sprite.texture != want:
			sprite.texture = want
			_key = []

	## Along the path at `speed`; false once at its end.
	func follow(delta: float, speed: float, scene: Node) -> bool:
		if path.is_empty():
			moving = false
			return false
		var at: Vector2 = pos()
		var to: Vector2 = path[0]
		var d: float = at.distance_to(to)
		var s: float = speed * delta
		var step: Vector2 = (to - at) if d <= s else (to - at) / d * s
		if d <= s:
			path.remove_at(0)
		if step.length() > 0.0001:
			var sd: Vector2 = BakedScene.screen_dir(step)
			if absf(sd.x) > 0.001:
				flip = sd.x < 0.0
		var moved: Vector2 = at + step
		sim.x = moved.x
		sim.y = moved.y
		sim.z = scene.grid.floor_at(moved.x, moved.y)
		moving = true
		return true


## A bark over a townsman's head: InteractPrompt's dark panel and gold rule, with a tail.
class SpeechBubble:
	extends Control
	var _text: String = ""
	var _font: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		_font = Palette.regular()

	func set_text(t: String) -> void:
		_text = t
		var w: float = _font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 30
		size = Vector2(w, 42)
		queue_redraw()

	func place(above: Vector2) -> void:
		position = Vector2(round(above.x - size.x / 2.0), round(above.y - size.y - 14))

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r.grow(3.0), Color("#0A0908"))
		draw_rect(r, Color(10 / 255.0, 9 / 255.0, 8 / 255.0, 0.86))
		draw_rect(r.grow(-1.5), Color("#4A4128"), false, 3.0)
		var cx: float = size.x / 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 9, size.y + 2), Vector2(cx + 9, size.y + 2), Vector2(cx, size.y + 13)]), Color("#0A0908"))
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 6, size.y - 1), Vector2(cx + 6, size.y - 1), Vector2(cx, size.y + 8)]), Color("#4A4128"))
		var base: float = 21 + _font.get_ascent(24) / 2.0 - 2
		draw_string(_font, Vector2(15, base), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#DDD5C4"))
