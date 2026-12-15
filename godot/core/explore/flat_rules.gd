class_name FlatRules
extends RefCounted
## Pure rules of flat scenes: light tint, keyboard movement with sliding, path following,
## prop depth, polygons and the examine box placement.

const LIGHT_MIN: float = 0.55
const LIGHT_MAX: float = 1.1


## Brightness for a light-map level 0–255: linear 0.55 → 1.1, clamped.
static func light_factor(level: float) -> float:
	var l: float = clampf(level, 0.0, 255.0)
	return clampf(LIGHT_MIN + (l / 255.0) * (LIGHT_MAX - LIGHT_MIN), LIGHT_MIN, LIGHT_MAX)


## A prop is drawn over the hero when its sort line is below his feet.
static func prop_over_hero(base_y: float, feet_y: float) -> bool:
	return base_y > feet_y


## Snaps a stick/keys vector to one of 8 directions (unit length), or ZERO inside the deadzone.
static func snap8(v: Vector2, deadzone: float = 0.3) -> Vector2:
	if v.length() < deadzone:
		return Vector2.ZERO
	var a: float = round(atan2(v.y, v.x) / (PI / 4.0)) * (PI / 4.0)
	var out := Vector2(cos(a), sin(a))
	return Vector2(snappedf(out.x, 0.000001), snappedf(out.y, 0.000001))


## One step against the mask; blocked moves slide along the wall.
static func move_with_collision(mask: WalkMask, pos: Vector2, d: Vector2) -> Vector2:
	if mask.is_walkable(pos.x + d.x, pos.y + d.y):
		return pos + d
	var n: Vector2 = wall_normal(mask, pos.x + d.x, pos.y + d.y)
	if n == Vector2.ZERO:
		return pos
	var into: float = d.dot(n)
	if into >= 0.0:
		return pos
	var s: Vector2 = d - into * n
	if s.length() < 0.25 * d.length():
		return pos
	for m: Vector2 in [s, Vector2(s.x, 0), Vector2(0, s.y)]:
		if m != Vector2.ZERO and mask.is_walkable(pos.x + m.x, pos.y + m.y):
			return pos + m
	return pos


## Points away from the blocked area around (x, y): the mean offset of walkable pixels.
static func wall_normal(mask: WalkMask, x: float, y: float, radius: int = 2) -> Vector2:
	var cx: int = int(floor(x))
	var cy: int = int(floor(y))
	var n := Vector2.ZERO
	for oy: int in range(-radius, radius + 1):
		for ox: int in range(-radius, radius + 1):
			if mask.is_walkable(cx + ox, cy + oy):
				n += Vector2(ox, oy)
	return Vector2.ZERO if n.length() < 1e-9 else n.normalized()


## Advances along a path by `distance`. Returns {pos, path (rest), heading}.
static func follow_path(pos: Vector2, path: PackedVector2Array, distance: float) -> Dictionary:
	var p: Vector2 = pos
	var rest: PackedVector2Array = path.duplicate()
	var heading := Vector2.ZERO
	var left: float = distance
	while not rest.is_empty() and left > 0.0:
		var t: Vector2 = rest[0]
		var d: float = p.distance_to(t)
		if d > 1e-9:
			heading = (t - p) / d
		if d <= left:
			p = t
			left -= d
			rest.remove_at(0)
		else:
			p += (t - p) / d * left
			left = 0.0
	return {"pos": p, "path": rest, "heading": heading}


static func to_polygon(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Variant in points:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


static func point_in_polygon(p: Vector2, poly: PackedVector2Array) -> bool:
	return Geometry2D.is_point_in_polygon(p, poly)


static func polygon_bounds(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for p: Vector2 in poly:
		r = r.expand(p)
	return r


static func distance_to_polygon_edge(p: Vector2, poly: PackedVector2Array) -> float:
	var best: float = INF
	for i: int in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## Examine box: centred above the anchor's top edge, kept fully inside `screen` with a margin.
static func place_box(anchor: Rect2, box: Vector2, screen: Rect2, margin: float, gap: float) -> Vector2:
	var x: float = round(anchor.position.x + anchor.size.x / 2.0 - box.x / 2.0)
	var y: float = round(anchor.position.y - gap - box.y)
	var lo: Vector2 = screen.position + Vector2(margin, margin)
	var hi: Vector2 = screen.end - Vector2(margin, margin) - box
	x = lo.x if hi.x < lo.x else clampf(x, lo.x, hi.x)
	y = lo.y if hi.y < lo.y else clampf(y, lo.y, hi.y)
	return Vector2(x, y)
