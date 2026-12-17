extends GutTest
## The Knight's walk: Aldric's frames in heroes.json, the lookup by sprite, the town actor,
## the world-map token and the data checks.

const KNIGHT := "res://assets/heroes/aldric.png"


func _knight() -> AnimationSet:
	return AnimationSet.for_sprite(KNIGHT)


func test_knight_has_idle_and_walk_frames_for_every_direction() -> void:
	var a: AnimationSet = _knight()
	assert_true(a.has_walk())
	assert_eq(a.fallback, load(KNIGHT))
	assert_eq(a.frame("idle", "s", 0.0), load(KNIGHT), "standing and facing us he is the title-screen Knight")
	for dir: String in AnimationSet.DIRECTIONS:
		assert_eq(a.frames["walk"][dir].size(), 4, "4 walk frames facing " + dir)
		assert_true(a.frames["idle"].has(dir), "an idle frame facing " + dir)
		for t: Texture2D in a.frames["walk"][dir]:
			assert_eq(Vector2i(t.get_size()), Vector2i(40, 64), "every frame at the sprite's own scale")
	assert_eq(a.frames["walk"]["se"], a.frames["walk"]["e"], "diagonals use the side view (alias)")
	assert_eq(a.frames["walk"]["nw"], a.frames["walk"]["w"])


func test_walk_cycles_through_its_frames() -> void:
	var a: AnimationSet = _knight()
	var seen: Array[Texture2D] = []
	for i: int in 4:
		var t: Texture2D = a.frame("walk", "e", (i + 0.5) / a.fps)
		assert_false(seen.has(t), "frame %d differs from the ones before" % i)
		seen.append(t)
	assert_eq(a.frame("walk", "e", 4.5 / a.fps), seen[0], "the cycle repeats")
	assert_ne(a.frame("walk", "s", 0.0), a.frame("idle", "s", 0.0), "walking is not the idle frame")


func test_frames_only_use_the_knights_colours() -> void:
	var allowed: Dictionary = {}
	var src: Image = (load(KNIGHT) as Texture2D).get_image()
	for y: int in src.get_height():
		for x: int in src.get_width():
			var c: Color = src.get_pixel(x, y)
			if c.a > 0.0:
				allowed[c.to_html(false)] = true
	var a: AnimationSet = _knight()
	for state: String in ["idle", "walk"]:
		for dir: String in ["s", "n", "e", "w"]:
			for t: Texture2D in a.frames[state][dir]:
				var img: Image = t.get_image()
				var bad: int = 0
				for y: int in img.get_height():
					for x: int in img.get_width():
						var c: Color = img.get_pixel(x, y)
						if c.a > 0.0 and (c.a < 1.0 or not allowed.has(c.to_html(false))):
							bad += 1
				assert_eq(bad, 0, "%s %s: only opaque pixels in the Knight's palette" % [state, dir])


func test_other_sprites_keep_their_single_frame() -> void:
	var e: AnimationSet = AnimationSet.for_sprite("res://assets/heroes/elira.png")
	assert_false(e.has_walk())
	assert_eq(e.frame("walk", "n", 0.7), e.fallback)
	assert_same(AnimationSet.for_sprite(KNIGHT), _knight(), "cached per path")


func test_flat_actor_walks_with_the_knights_frames() -> void:
	var f := FlatActor.new("aldric", KNIGHT, 60)
	add_child_autofree(f)
	f.place(Vector2(100, 100))
	f.walk_path(PackedVector2Array([Vector2(160, 100)]))
	f.step_path(0.1)
	assert_eq(f.facing, "e")
	f._process(0.01)
	assert_true(_knight().frames["walk"]["e"].has(f.sprite.texture), "a side walk frame while walking east")
	f.stop()
	f._process(0.01)
	assert_eq(f.sprite.texture, _knight().frame("idle", "e", 0.0), "stands facing the way he went")


func test_baked_player_shows_walk_frames_and_is_never_flipped() -> void:
	var b := BakedActor.new("player")
	add_child_autofree(b)
	b.set_animations(_knight())
	assert_eq(b.sprite.texture, load(KNIGHT))
	assert_eq(b.size(), Vector2i(40, 64), "feet row 60 = size.y - 4, as BakedRules expects")
	b.facing = AnimationSet.direction_of(BakedScene.screen_dir(Vector2(-1, 0)))
	assert_eq(b.facing, "nw", "world -x is screen up-left")
	b.walking = true
	b.anim_t = 0.2
	b._apply_frame()
	assert_eq(b.sprite.texture, _knight().frame("walk", "nw", 0.2))
	assert_false(b.flip)


func test_screen_dir_follows_the_projection() -> void:
	var proj: Dictionary = {"ox": 0.0, "oy": 0.0}
	for v: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(-2, 1)]:
		var a: Vector2 = BakedRules.project(proj, Vector3(0, 0, 0))
		var b: Vector2 = BakedRules.project(proj, Vector3(v.x, v.y, 0))
		assert_almost_eq(BakedScene.screen_dir(v), b - a, Vector2(0.0001, 0.0001))


func test_world_token_is_the_knight_standing_on_the_node() -> void:
	var fx := WorldStageFx.new()
	add_child_autofree(fx)
	fx.knight = _knight()
	fx.token_at = Vector2(500, 300)
	assert_eq(fx.token_texture(), load(KNIGHT), "standing still he faces us")
	assert_eq(fx.token_rect(), Rect2(480, 240, 40, 64), "feet row 60 on the node point")
	fx.token_walking = true
	fx.token_facing = AnimationSet.direction_of(Vector2(-3, -1))
	assert_eq(fx.token_facing, "w")
	assert_true(_knight().frames["walk"]["w"].has(fx.token_texture()))


func test_bad_hero_animations_are_reported() -> void:
	var d: Dictionary = Data.doc("heroes").duplicate(true)
	var anim: Dictionary = d["heroes"][0]["animations"]
	anim["walk"]["up"] = anim["walk"]["n"]
	anim["idle"]["n"] = ["res://assets/heroes/aldric_walk/nope.png"]
	anim["walk"]["e"] = anim["walk"]["e"] + ["res://assets/battle/portraits/aldric.png"]
	var errs: PackedStringArray = DataValidators.heroes(d, "heroes.json")
	var all: String = "\n".join(errs)
	assert_string_contains(all, "unknown direction up")
	assert_string_contains(all, "nope.png")
	assert_string_contains(all, "the other frames are")
	assert_eq(DataValidators.heroes(Data.doc("heroes"), "heroes.json").size(), 0, "the real file is clean")
