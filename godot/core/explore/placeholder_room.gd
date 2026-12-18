class_name PlaceholderRoom
extends RefCounted
## Generates a stand-in FlatScene for a Morlaine House node that has no art yet: a dark
## iso room of flat floor tiles in the room type's colour, one exit per connection spread
## around the floor edge, the description as the only hotspot (with the key items found
## there), and a flat light map. Self-contained so it can be deleted room by room.
##
## build() returns scene data in the scene.json shape plus "_images" (background,
## walkMask, lightMap) and per exit "labelAt" (stage point for the exit's name).

const SIZE := Vector2i(640, 360)
const TILES: int = 12
const ORIGIN := Vector2(320, 96)  # the floor's top corner
const WALL_H: int = 72
const LIGHT_LEVEL: int = 150
const BACKDROP := Color("#0B0A0D")
## Floor colours by node kind / floor (placeholder art only, replaced with real rooms).
const FLOOR_COLOURS: Dictionary[String, Color] = {
	"outdoor": Color("#26301F"), "corridor": Color("#3A3640"),
	"ground": Color("#4A4652"), "upper": Color("#4A3426"), "basement": Color("#34302C"),
}
const PLINTH := Vector2(320, 150)  # feet point of the description plinth


static func floor_colour(n: Dictionary) -> Color:
	var kind: String = str(n.get("kind", "room"))
	if FLOOR_COLOURS.has(kind) and kind != "room":
		return FLOOR_COLOURS[kind]
	return FLOOR_COLOURS.get(str(n.get("floor", "ground")), FLOOR_COLOURS["ground"])


## Floor diamond corners: top, right, bottom, left.
static func corners() -> PackedVector2Array:
	var t: float = TILES
	return PackedVector2Array([iso(0, 0), iso(t, 0), iso(t, t), iso(0, t)])


static func iso(gx: float, gy: float) -> Vector2:
	return ORIGIN + Vector2((gx - gy) * 16.0, (gx + gy) * 8.0)


static func build(node_id: String, g: LocationGraph) -> Dictionary:
	var n: Dictionary = g.node(node_id)
	var outdoor: bool = str(n.get("kind", "")) == "outdoor"
	var exits: Array = exits_for(node_id, g)
	var plinth: bool = n.has("description")
	var bg := _background(floor_colour(n), not outdoor, exits, plinth)
	var walk := _walk_mask(plinth)
	var light := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_L8)
	light.fill(Color8(LIGHT_LEVEL, LIGHT_LEVEL, LIGHT_LEVEL))
	var text: String = str(n.get("description", n.get("name", node_id)))
	var hotspots: Array = []
	if n.has("description"):
		var pl := PLINTH
		hotspots.append({"id": "description", "examine": text, "interactPoint": [pl.x + 28, pl.y + 14],
			"polygon": [[pl.x - 9, pl.y - 22], [pl.x + 9, pl.y - 22], [pl.x + 9, pl.y + 2], [pl.x - 9, pl.y + 2]],
			"take": g.key_items_in(node_id)})
	var c := corners()
	return {
		"id": "placeholder_" + node_id, "name": str(n.get("name", node_id)),
		"subtitle": Data.text("manor.floor." + str(n.get("floor", "ground"))),
		"logicalSize": [SIZE.x, SIZE.y], "placeholder": true,
		"layers": {"background": "", "walkMask": "", "lightMap": ""},
		"_images": {"background": bg, "walkMask": walk, "lightMap": light},
		"props": [], "hotspots": hotspots, "exits": exits,
		"player": {"start": {"x": (c[0].x + c[2].x) / 2.0, "y": (c[0].y + c[2].y) / 2.0 + 40.0}},
	}


## One exit per connection, spread evenly along the four floor edges (back walls first).
static func exits_for(node_id: String, g: LocationGraph) -> Array:
	var list: Array = g.connections(node_id)
	var c := corners()
	# edges: back-left (left→top), back-right (top→right), front-right, front-left
	var edges: Array[PackedVector2Array] = [
		PackedVector2Array([c[3], c[0]]), PackedVector2Array([c[0], c[1]]),
		PackedVector2Array([c[1], c[2]]), PackedVector2Array([c[2], c[3]])]
	var per_edge: Array[int] = [0, 0, 0, 0]
	for i: int in list.size():
		per_edge[[1, 0, 2, 3][i % 4]] += 1
	var out: Array = []
	var k: int = 0
	var centre: Vector2 = (c[0] + c[2]) / 2.0
	for e: int in [1, 0, 2, 3]:
		var a: Vector2 = edges[e][0]
		var b: Vector2 = edges[e][1]
		var u: Vector2 = (b - a).normalized()
		for j: int in per_edge[e]:
			var conn: Dictionary = list[k]
			k += 1
			var p: Vector2 = a.lerp(b, 0.14 + 0.72 * (j + 0.5) / per_edge[e]).round()
			var inward: Vector2 = (centre - p).normalized()
			var half: Vector2 = u * 12.0
			var depth: Vector2 = Vector2(0, 7) if e < 2 else Vector2(0, -7)
			var q: Vector2 = p + Vector2(0, 3) if e < 2 else p - Vector2(0, 3)
			var poly: Array = []
			for v: Vector2 in [q - half, q + half, q + half + depth, q - half + depth]:
				poly.append([roundf(v.x), roundf(v.y)])
			var spawn: Vector2 = (p + inward * 26.0).round()
			var to: String = str(conn["to"])
			var ex: Dictionary = {"id": "to_" + to + ("_" + str(conn["via"]) if str(conn["via"]) != "" else ""),
				"to": to, "polygon": poly, "spawnPoint": [spawn.x, spawn.y],
				"label": str(conn["label"]) if str(conn["label"]) != "" else g.name_of(to),
				"locked": conn["locked"], "chevron": true, "kind": str(conn["kind"]),
				"labelAt": [p.x, p.y - 40.0 if e < 2 else p.y + 14.0], "edge": e}
			if to.begins_with(LocationGraph.WORLD_PREFIX):
				ex["to"] = "world"
				ex["worldSpawn"] = PlaceTargets.return_spawn(to.substr(LocationGraph.WORLD_PREFIX.length()))
				ex["backFrom"] = to
			out.append(ex)
	return out


static func _background(floor_c: Color, walls: bool, exits: Array, plinth: bool) -> Image:
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	img.fill(BACKDROP)
	var dark: Color = floor_c.darkened(0.18)
	var wall_c: Color = floor_c.darkened(0.55)
	var centre: Vector2 = (corners()[0] + corners()[2]) / 2.0
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var d: Vector2 = Vector2(x, y) - ORIGIN
			var gx: float = (d.x / 16.0 + d.y / 8.0) / 2.0
			var gy: float = (d.y / 8.0 - d.x / 16.0) / 2.0
			if gx >= 0.0 and gy >= 0.0 and gx < TILES and gy < TILES:
				var col: Color = floor_c if (int(gx) + int(gy)) % 2 == 0 else dark
				# light falls off from the middle in three dithered bands
				var r: float = Vector2(x - centre.x, (y - centre.y) * 2.0).length() / 200.0
				var v: float = clampf(r, 0.0, 1.0) * 3.0
				var band: int = int(v) + (1 if Fx.dither(x, y, v - floorf(v)) else 0)
				img.set_pixel(x, y, col.darkened(0.12 * band))
			elif walls:
				var wc: Variant = _wall_at(x, y)
				if wc != null:
					img.set_pixel(x, y, wall_c.darkened(0.15) if wc == 0 else wall_c)
	for ex: Dictionary in exits:
		_mark_exit(img, ex, walls)
	if plinth:
		_plinth(img, floor_c)
	return img


## 0 = back-left wall (plane gx = 0), 1 = back-right wall (plane gy = 0), null = none.
static func _wall_at(x: int, y: int) -> Variant:
	var gy: float = (ORIGIN.x - x) / 16.0
	if gy >= 0.0 and gy <= TILES:
		var fy: float = ORIGIN.y + gy * 8.0
		if y < fy and y >= fy - WALL_H:
			return 0
	var gx: float = (x - ORIGIN.x) / 16.0
	if gx >= 0.0 and gx <= TILES:
		var fy2: float = ORIGIN.y + gx * 8.0
		if y < fy2 and y >= fy2 - WALL_H:
			return 1
	return null


## A dark doorway on a back wall, or a dark threshold on a front edge.
static func _mark_exit(img: Image, ex: Dictionary, walls: bool) -> void:
	var p: Vector2 = Vector2(float(ex["labelAt"][0]), float(ex["labelAt"][1]))
	var e: int = int(ex["edge"])
	var door := Color("#050405")
	if e < 2 and walls:
		var base: Vector2 = p + Vector2(0, 40)
		var slope: float = 0.5 if e == 1 else -0.5
		for dx: int in range(-8, 9):
			var top: int = int(base.y + dx * slope) - 30
			for y: int in range(top, int(base.y + dx * slope)):
				if y >= 0 and y < SIZE.y:
					img.set_pixel(int(base.x) + dx, y, door)
	else:
		for v: Array in [ex["polygon"]]:
			var poly: PackedVector2Array = FlatRules.to_polygon(v)
			var r: Rect2 = FlatRules.polygon_bounds(poly)
			for y: int in range(int(r.position.y), int(r.end.y) + 1):
				for x: int in range(int(r.position.x), int(r.end.x) + 1):
					if FlatRules.point_in_polygon(Vector2(x, y), poly) and x >= 0 and y >= 0 and x < SIZE.x and y < SIZE.y:
						img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.5))


## A pale stone plinth that carries the room's description.
static func _plinth(img: Image, floor_c: Color) -> void:
	var top := Color("#8C8578")
	var side := Color("#5E584F")
	for y: int in range(int(PLINTH.y) - 20, int(PLINTH.y) + 1):
		for x: int in range(int(PLINTH.x) - 7, int(PLINTH.x) + 8):
			img.set_pixel(x, y, top if y < PLINTH.y - 16 else side)
	for x: int in range(int(PLINTH.x) - 7, int(PLINTH.x) + 8):
		img.set_pixel(x, int(PLINTH.y) + 1, floor_c.darkened(0.6))


## White = walkable: the floor diamond inset by 2 px, minus the plinth footprint (if any).
static func _walk_mask(plinth: bool) -> Image:
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_L8)
	img.fill(Color.BLACK)
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var d: Vector2 = Vector2(x, y) - ORIGIN
			var gx: float = (d.x / 16.0 + d.y / 8.0) / 2.0
			var gy: float = (d.y / 8.0 - d.x / 16.0) / 2.0
			if gx >= 0.25 and gy >= 0.25 and gx < TILES - 0.25 and gy < TILES - 0.25:
				if not plinth or absf(x - PLINTH.x) > 10.0 or absf(y - (PLINTH.y - 2.0)) > 5.0:
					img.set_pixel(x, y, Color.WHITE)
	return img
