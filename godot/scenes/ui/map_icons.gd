class_name MapIcons
extends RefCounted
## The world map's location icons (main quest star, side quest diamond, location castle,
## dungeon arch, shop coin, rest flame, ancient gate), drawn from the 16×16 shapes of
## reference/world/world_map_board.html, at any size, with the board's drop shadow.

const KINDS: Array[String] = ["main_quest", "side_quest", "location", "dungeon", "shop", "rest", "ancient"]


## Draws icon `kind` with its top-left at `pos`, `size` units square.
static func draw(ci: CanvasItem, kind: String, pos: Vector2, size: float, shadow: bool = true) -> void:
	if shadow:
		_draw_shape(ci, kind, pos + Vector2(0, 2), size / 16.0, true)
	_draw_shape(ci, kind, pos, size / 16.0, false)


static func _poly(ci: CanvasItem, pts: PackedVector2Array, o: Vector2, k: float, col: Color) -> void:
	var p := PackedVector2Array()
	for q: Vector2 in pts:
		p.append(o + q * k)
	ci.draw_colored_polygon(p, col)


static func _outline(ci: CanvasItem, pts: PackedVector2Array, o: Vector2, k: float, col: Color) -> void:
	var p := PackedVector2Array()
	for q: Vector2 in pts:
		p.append(o + q * k)
	p.append(p[0])
	ci.draw_polyline(p, col, maxf(1.0, k), false)


static func _rect(ci: CanvasItem, r: Rect2, o: Vector2, k: float, col: Color) -> void:
	ci.draw_rect(Rect2(o + r.position * k, r.size * k), col)


## A quadratic curve from a through control c to b, as points (b included, a not).
static func _quad(a: Vector2, c: Vector2, b: Vector2, n: int = 6) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in range(1, n + 1):
		var t: float = float(i) / n
		out.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	return out


static func _arch(x0: float, x1: float, y_base: float, y_spring: float, y_top: float) -> PackedVector2Array:
	var mid: float = (x0 + x1) / 2.0
	var p := PackedVector2Array([Vector2(x0, y_base), Vector2(x0, y_spring)])
	p.append_array(_quad(Vector2(x0, y_spring), Vector2(x0, y_top), Vector2(mid, y_top)))
	p.append_array(_quad(Vector2(mid, y_top), Vector2(x1, y_top), Vector2(x1, y_spring)))
	p.append(Vector2(x1, y_base))
	return p


static func _flame(s: float, cx: float, top: float, bottom: float, x_left: float, x_right: float) -> PackedVector2Array:
	# M8 1 Q12 6 11 10 Q10 14 8 14 Q5 14 5 10 Q5 7 8 1 (scaled for the inner flame)
	var p := PackedVector2Array([Vector2(cx, top)])
	p.append_array(_quad(Vector2(cx, top), Vector2(x_right + 1.0 * s, top + 5 * s), Vector2(x_right, bottom - 4 * s)))
	p.append_array(_quad(Vector2(x_right, bottom - 4 * s), Vector2(x_right - 1 * s, bottom), Vector2(cx, bottom)))
	p.append_array(_quad(Vector2(cx, bottom), Vector2(x_left, bottom), Vector2(x_left, bottom - 4 * s)))
	p.append_array(_quad(Vector2(x_left, bottom - 4 * s), Vector2(x_left, top + 6 * s), Vector2(cx, top)))
	return p


static func _draw_shape(ci: CanvasItem, kind: String, o: Vector2, k: float, dark: bool) -> void:
	var sh := Color(0, 0, 0, 0.6)
	match kind:
		"main_quest":
			var star := PackedVector2Array([Vector2(8, 0), Vector2(10, 6), Vector2(16, 8), Vector2(10, 10), Vector2(8, 16),
				Vector2(6, 10), Vector2(0, 8), Vector2(6, 6)])
			_poly(ci, star, o, k, sh if dark else Color("#F2C24E"))
			if not dark:
				_outline(ci, star, o, k, Color("#3A2A0A"))
				_rect(ci, Rect2(7, 7, 2, 2), o, k, Color("#FFF3C0"))
		"side_quest":
			var d := PackedVector2Array([Vector2(8, 1), Vector2(15, 8), Vector2(8, 15), Vector2(1, 8)])
			_poly(ci, d, o, k, sh if dark else Color("#6FB4E8"))
			if not dark:
				_outline(ci, d, o, k, Color("#0E2234"))
				_poly(ci, PackedVector2Array([Vector2(8, 4), Vector2(12, 8), Vector2(8, 12), Vector2(4, 8)]), o, k, Color("#BFE2FA"))
		"location":
			var gold: Color = sh if dark else Color("#C9A961")
			for r: Rect2 in [Rect2(2, 6, 12, 9), Rect2(2, 3, 2, 3), Rect2(7, 1, 2, 5), Rect2(12, 3, 2, 3)]:
				_rect(ci, r, o, k, gold)
			if not dark:
				for r: Rect2 in [Rect2(7, 10, 2, 5), Rect2(4, 8, 1, 2), Rect2(11, 8, 1, 2)]:
					_rect(ci, r, o, k, Color("#2A1E10"))
		"dungeon":
			_poly(ci, _arch(2, 14, 15, 7, 2), o, k, sh if dark else Color("#8C8780"))
			if not dark:
				_poly(ci, _arch(5, 11, 15, 8, 5), o, k, Color("#1A1416"))
				_rect(ci, Rect2(7, 9, 2, 2), o, k, Color("#D9694F"))
		"shop":
			if dark:
				ci.draw_circle(o + Vector2(8, 8) * k, 7.0 * k, sh)
			else:
				ci.draw_circle(o + Vector2(8, 8) * k, 7.0 * k, Color("#4A3410"))
				ci.draw_circle(o + Vector2(8, 8) * k, 6.0 * k, Color("#D8B04A"))
				_rect(ci, Rect2(7, 4, 2, 8), o, k, Color("#7A5A1A"))
				_rect(ci, Rect2(5, 6, 6, 1), o, k, Color("#7A5A1A"))
		"ancient":
			# A ruined gate: a lintel on two pillars over a plinth (world2 board legend).
			var stone: Color = sh if dark else Color("#B4AEA4")
			for r: Rect2 in [Rect2(1, 2, 14, 2), Rect2(3, 1, 10, 1), Rect2(3, 4, 3, 9), Rect2(10, 4, 3, 9), Rect2(1, 13, 14, 2)]:
				_rect(ci, r, o, k, stone)
			if not dark:
				for r: Rect2 in [Rect2(4, 5, 1, 7), Rect2(11, 5, 1, 7), Rect2(2, 3, 12, 1)]:
					_rect(ci, r, o, k, Color("#6E6A64"))
		"rest":
			_poly(ci, _flame(1.0, 8, 1, 14, 5, 11), o, k, sh if dark else Color("#F08A3A"))
			if not dark:
				_poly(ci, _flame(0.55, 8, 6, 13, 6.6, 9.5), o, k, Color("#FFE08A"))
				_rect(ci, Rect2(3, 14, 10, 2), o, k, Color("#5A3A20"))
			else:
				_rect(ci, Rect2(3, 14, 10, 2), o, k, sh)
