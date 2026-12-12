extends GutTest
## M2: nav grid, A* + smoothing, nearest walkable, prop depth, polygons, examine box.

const ROWS: Array[String] = [
	"################",
	"################",
	"################",
	"################",
	"########........",
	"########........",
	"########........",
	"########........",
	"################",
	"################",
	"################",
	"################",
]


func _grid() -> NavGrid:
	return NavGrid.from_mask(WalkMask.from_rows(ROWS), 4)


func test_mask_to_cells() -> void:
	var g := _grid()
	assert_eq(g.cols, 4)
	assert_eq(g.rows, 3)
	assert_true(g.is_walkable_cell(Vector2i(0, 1)))
	assert_false(g.is_walkable_cell(Vector2i(2, 1)), "a cell with any blocked pixel is solid")
	assert_false(g.is_walkable_cell(Vector2i(3, 1)))


func test_partially_blocked_cell_is_solid() -> void:
	var rows: Array[String] = ["####", "####", "###.", "####"]
	var g := NavGrid.from_mask(WalkMask.from_rows(rows), 4)
	assert_false(g.is_walkable_cell(Vector2i(0, 0)))


func test_path_never_crosses_blocked_cells() -> void:
	var g := _grid()
	var path: PackedVector2Array = g.find_path(Vector2(14, 10), Vector2(14, 2))
	assert_false(path.is_empty())
	var prev := Vector2(14, 10)
	for p: Vector2 in path:
		assert_true(g.segment_clear(prev, p), "segment %s→%s is clear" % [prev, p])
		for k: int in 21:
			var q: Vector2 = prev.lerp(p, k / 20.0)
			assert_true(g.is_walkable_point(q), "point %s on the path is walkable" % q)
		prev = p
	assert_eq(path[path.size() - 1], Vector2(14, 2))


func test_smoothing_removes_needless_points() -> void:
	var g := _grid()
	var pts := PackedVector2Array([Vector2(2, 2), Vector2(6, 2), Vector2(10, 2), Vector2(14, 2)])
	assert_eq(g.smooth(pts).size(), 2)


func test_segment_blocked_through_wall() -> void:
	var g := _grid()
	assert_false(g.segment_clear(Vector2(14, 10), Vector2(14, 2)), "straight up through the blocked band")
	assert_true(g.segment_clear(Vector2(2, 10), Vector2(2, 2)), "the open column is clear")


func test_nearest_walkable_fallback() -> void:
	var g := _grid()
	var d: Vector2 = g.resolve_destination(Vector2(2, 2), Vector2(13, 5))
	assert_true(g.is_walkable_point(d))
	assert_almost_eq(d, Vector2(13, 3.5), Vector2(0.01, 0.01), "snaps to the nearest walkable edge")
	var exact: Vector2 = g.resolve_destination(Vector2(2, 2), Vector2(9, 10))
	assert_eq(exact, Vector2(9, 10), "a reachable point is kept")
	var below: Vector2 = g.resolve_destination(Vector2(2, 2), Vector2(2, 40))
	assert_true(g.is_walkable_point(below) and below.y < 12.0, "below the mask: %s" % below)


func test_prop_depth_rule() -> void:
	assert_true(FlatRules.prop_over_hero(292, 280), "hero north of the statue is hidden")
	assert_false(FlatRules.prop_over_hero(292, 300), "hero south of it is in front")


func test_point_in_polygon() -> void:
	var poly := FlatRules.to_polygon([[0, 0], [10, 0], [10, 10], [0, 10]])
	assert_true(FlatRules.point_in_polygon(Vector2(5, 5), poly))
	assert_false(FlatRules.point_in_polygon(Vector2(15, 5), poly))


func test_examine_box_stays_on_screen() -> void:
	var screen := Rect2(0, 0, 1920, 1080)
	var box := Vector2(600, 120)
	var anchors: Array[Rect2] = [Rect2(-50, 400, 40, 40), Rect2(1900, 400, 40, 40), Rect2(900, 10, 40, 40), Rect2(900, 1070, 40, 40)]
	for a: Rect2 in anchors:
		var p: Vector2 = FlatRules.place_box(a, box, screen, 12, 12)
		assert_true(p.x >= 12 and p.y >= 12, "left/top inside for %s" % a)
		assert_true(p.x + box.x <= 1908 and p.y + box.y <= 1068, "right/bottom inside for %s" % a)
	var mid: Vector2 = FlatRules.place_box(Rect2(900, 600, 100, 40), box, screen, 12, 12)
	assert_eq(mid, Vector2(650, 468), "centred above the anchor")


func test_light_factor() -> void:
	assert_almost_eq(FlatRules.light_factor(0), 0.55, 0.0001)
	assert_almost_eq(FlatRules.light_factor(255), 1.1, 0.0001)
	assert_almost_eq(FlatRules.light_factor(400), 1.1, 0.0001)


func test_sliding_along_a_wall() -> void:
	var m := WalkMask.from_rows(ROWS)
	var p: Vector2 = FlatRules.move_with_collision(m, Vector2(10, 3.5), Vector2(0.7, 0.7))
	assert_true(m.is_walkable(p.x, p.y))
	assert_true(p.x > 10.0, "keeps moving along the wall")
	assert_true(p.y < 4.0, "does not enter it")


func test_undercroft_scene_data() -> void:
	var d: Dictionary = Data.scene_json("undercroft")
	assert_eq(d["hotspots"].size(), 4)
	var g := NavGrid.from_mask(WalkMask.from_image((load("res://assets/scenes/flat/undercroft/walkmask.png") as Texture2D).get_image()))
	assert_true(g.is_walkable_point(Vector2(430, 292)), "the start is walkable")
	var statue: Vector2 = Vector2(235, 290)
	assert_false(g.is_walkable_point(statue), "the statue blocks")
	var d2: Vector2 = g.resolve_destination(Vector2(430, 292), statue)
	assert_true(g.is_walkable_point(d2))
