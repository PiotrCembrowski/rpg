class_name World2Rules
extends RefCounted
## Pure rules of the explorable world map (world2.json): projection, the walk grid with
## terrain and step rules, facing rows, click-to-floor, the dead-zone camera, regions,
## triggers and the encounter clock. Shares BakedRules (projection, WalkGrid, tint).

## sx = x − y + 1920 ; sy = (x + y) / 2 − z − 944 (world2.json projection).
const PROJ: Dictionary = {"ox": 1920.0, "oy": -944.0}
const TERRAIN_CODES: Array[String] = ["blocked", "road", "open", "forest", "marsh", "bridge", "paved", "mountain"]
## Codes that count as paved for the step rule.
const PAVED: Array[String] = ["road", "bridge", "paved", "mountain"]
const FLOOR_ITERATIONS: int = 3
## Facing rows of the walker sheet, as screen directions.
const ROWS: Array[String] = ["down", "left", "right", "up"]


static func project(p: Vector3) -> Vector2:
	return BakedRules.project(PROJ, p)


static func unproject(s: Vector2, z: float) -> Vector3:
	return BakedRules.unproject(PROJ, s, z)


static func code_of(name: String) -> int:
	return TERRAIN_CODES.find(name)


## The walk grid of world2.json with terrain speeds and the step rules.
static func make_grid(d: Dictionary, walk_img: Image, terrain_img: Image, floor_img: Image) -> BakedRules.WalkGrid:
	var w: Dictionary = d["walk"]
	var g: BakedRules.WalkGrid = BakedRules.WalkGrid.from_images(walk_img, floor_img, float(w["cell"]))
	var speeds := PackedFloat32Array()
	speeds.resize(TERRAIN_CODES.size())
	for i: int in TERRAIN_CODES.size():
		speeds[i] = float(d["terrain"].get(TERRAIN_CODES[i], {}).get("speed", 0.0))
	var paved := PackedByteArray()
	for n: String in PAVED:
		paved.append(code_of(n))
	g.set_terrain(terrain_img, speeds, paved, code_of("marsh"), float(w["stepUp"]), float(w["stepUpPaved"]))
	# Keep the climb limits of the original paved paths on the high passes.
	for i: int in g.terrain.size():
		if g.terrain[i] == 1 and g.floor_z[i] >= 82:
			var x := (i % g.cols - i / g.cols) * g.cell + 1920
			if x < 2220:
				g.terrain[i] = 7
	return g


## The collision radius: player.radius, at most half a cell.
## TODO(design): world2.json asks for radius 3, but the marsh and the Undercroft stairs are
## joined to the rest by passages one cell (4 units) wide, which a radius-3 circle cannot
## pass. Half a cell (2) fits every walkable cell; the shadow and sprite are unchanged.
static func body_radius(d: Dictionary) -> float:
	return minf(float(d["player"]["radius"]), float(d["walk"]["cell"]) / 2.0)


static func terrain_name(code: int) -> String:
	return TERRAIN_CODES[code] if code >= 0 and code < TERRAIN_CODES.size() else "blocked"


static func terrain_def(d: Dictionary, code: int) -> Dictionary:
	return d["terrain"].get(terrain_name(code), {})


## The walker row for a world-plane step: the screen direction's nearer axis.
## On screen down = +x +y, up = −x −y, left = −x +y, right = +x −y.
static func facing_row(world_step: Vector2, current: String = "down") -> String:
	var s := Vector2(world_step.x - world_step.y, (world_step.x + world_step.y) / 2.0)
	if s.length_squared() < 1e-8:
		return current
	if absf(s.x) > absf(s.y):
		return "right" if s.x > 0.0 else "left"
	return "down" if s.y > 0.0 else "up"


## A map pixel → the world point on the floor under it: start at z0, read the floor of
## the cell found, and repeat (FLOOR_ITERATIONS in all).
static func click_to_floor(grid: BakedRules.WalkGrid, s: Vector2, z0: float, iterations: int = FLOOR_ITERATIONS) -> Vector3:
	var w: Vector3 = unproject(s, z0)
	for i: int in iterations:
		w = unproject(s, grid.floor_at(w.x, w.y))
	return w


## The camera centre after following `target` (the player's screen point): the centre moves
## only by what the target overshoots the dead-zone rectangle around it.
static func deadzone_centre(centre: Vector2, target: Vector2, deadzone: Vector2) -> Vector2:
	var out: Vector2 = centre
	for axis: int in 2:
		var d: float = target[axis] - centre[axis]
		if d > deadzone[axis]:
			out[axis] = target[axis] - deadzone[axis]
		elif d < -deadzone[axis]:
			out[axis] = target[axis] + deadzone[axis]
	return out


## The region a world point is in: the first polygon that holds it, else the last (the fallback).
static func region_at(regions: Array, x: float, y: float) -> Dictionary:
	if regions.is_empty():
		return {}
	var p := Vector2(x, y)
	for r: Dictionary in regions:
		if Geometry2D.is_point_in_polygon(p, polygon(r)):
			return r
	return regions[regions.size() - 1]


static func polygon(r: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in r.get("poly", []):
		out.append(Vector2(float(q[0]), float(q[1])))
	return out


## The location whose trigger holds the feet (ground distance ≤ radius), nearest centre first.
static func trigger_at(locations: Array, x: float, y: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	for l: Dictionary in locations:
		var c: Array = l["trigger"]["center"]
		var d: float = Vector2(x, y).distance_to(Vector2(float(c[0]), float(c[1])))
		if d <= float(l["trigger"]["radius"]) and d < best_d:
			best_d = d
			best = l
	return best


static func location(d: Dictionary, id: String) -> Dictionary:
	for l: Dictionary in d.get("locations", []):
		if str(l["id"]) == id:
			return l
	return {}


static func spawn(d: Dictionary, id: String) -> Vector3:
	var s: Array = d["spawns"][id]
	return Vector3(float(s[0]), float(s[1]), float(s[2]))


## The Ashford town gate nearest to p: {"world": spawn id, "town": town spawn id}.
static func nearest_gate(d: Dictionary, p: Vector3) -> Dictionary:
	var best: String = ""
	var best_d: float = INF
	for g: String in ["church", "east", "south"]:
		var id: String = "ashford_gate_" + g
		if not d["spawns"].has(id):
			continue
		var dist: float = Vector2(p.x, p.y).distance_to(Vector2(spawn(d, id).x, spawn(d, id).y))
		if dist < best_d:
			best_d = dist
			best = g
	return {"world": "ashford_gate_" + best, "town": "gate_" + best}


## ambient.lights ({pos, color, radius}) in the town light format ({x, y, z, color, radius}).
static func lights(d: Dictionary) -> Array:
	var out: Array = []
	for l: Dictionary in d.get("ambient", {}).get("lights", []):
		out.append({"x": float(l["pos"][0]), "y": float(l["pos"][1]), "z": float(l["pos"][2]),
			"color": l["color"], "radius": float(l["radius"])})
	return out


## True when `hour` is inside [from, to) of `hours` (wrapping past midnight), default
## world2.json time.nightHours.
static func is_night(d: Dictionary, hour: float, hours: Array = []) -> bool:
	var h: Array = hours if not hours.is_empty() else d.get("time", {}).get("nightHours", [20, 6])
	var a: float = float(h[0])
	var b: float = float(h[1])
	var x: float = fposmod(hour, 24.0)
	return (x >= a and x < b) if a <= b else (x >= a or x < b)


## Encounter chance per roll: base × danger × terrain.encounter (0 in danger 0).
static func encounter_chance(d: Dictionary, danger: int, terrain_code: int, rate: float = 1.0) -> float:
	if danger <= int(d["encounters"].get("noneWhenDanger", 0)):
		return 0.0
	return clampf(float(d["encounters"]["base"]) * danger * float(terrain_def(d, terrain_code).get("encounter", 0.0)) * rate, 0.0, 1.0)


## Battle slots for a formation of enemy ids: an enemy with prefersRow "back" (enemies.json:
## the wraith, the crossbowman, the brawler) takes a back slot while one is free, the rest the
## front first; then whatever slot is left. `enemies` defaults to Data.enemies().
# TODO(design): slot placement of world2 pool formations is not specified; this fills the
# front first and keeps the back-row enemies behind, like encounters.json.
static func formation_slots(ids: Array, enemies: Dictionary = {}) -> Dictionary:
	if enemies.is_empty() and Engine.get_main_loop() != null:
		enemies = Data.enemies()
	var front: Array[String] = ["E_front_1", "E_front_2"]
	var back: Array[String] = ["E_back_1", "E_back_2"]
	var out: Dictionary = {}
	for e: Variant in ids:
		var id: String = str(e)
		var behind: bool = str(enemies.get(id, {}).get("prefersRow", "")) == "back"
		var pref: Array[String] = back if behind else front
		var other: Array[String] = front if behind else back
		var slot: String = ""
		for s: String in pref + other:
			if not out.has(s):
				slot = s
				break
		if slot.is_empty():
			break
		out[slot] = id
	return out


## Counts distance walked and rolls once every `every` units. A roll is skipped (no chance)
## when the caller says rolls are not allowed there and then.
class EncounterClock:
	var every: float = 48.0
	var walked: float = 0.0

	func _init(every_units: float = 48.0) -> void:
		every = every_units

	## Adds `dist`; true when a roll happened and hit. `chance` is the chance at this spot.
	func advance(dist: float, allowed: bool, chance: float, rng: RandomNumberGenerator) -> bool:
		walked += dist
		var hit: bool = false
		while walked >= every:
			walked -= every
			if allowed and chance > 0.0 and rng.randf() < chance:
				hit = true
		return hit


# --- water (drowned prompt §3) --------------------------------------------------------

## The water at world point (x, y): {near (cells to the nearest water, 255 = far), kind
## ("lake", "river", "marsh" or "")}. Both maps share the walk grid (cell = `cell` units).
static func water_at(d: Dictionary, near_img: Image, kind_img: Image, x: float, y: float, cell: float) -> Dictionary:
	var cx: int = floori(x / cell)
	var cy: int = floori(y / cell)
	if near_img == null or cx < 0 or cy < 0 or cx >= near_img.get_width() or cy >= near_img.get_height():
		return {"near": 255, "kind": ""}
	var k: int = kind_img.get_pixel(cx, cy).r8 if kind_img != null else 0
	var kinds: Array = d["encounters"]["water"]["kinds"]
	return {"near": near_img.get_pixel(cx, cy).r8, "kind": str(kinds[k]) if k >= 0 and k < kinds.size() else ""}


static func in_water_zone(d: Dictionary, near: int) -> bool:
	return near <= int(d["encounters"]["water"]["nearWaterCells"])


## The danger the roll uses: a danger-0 region near water counts as minDangerNearWaterAtNight
## after dark (the meadows by the lake are not safe at night).
static func water_danger(d: Dictionary, danger: int, in_zone: bool, night: bool) -> int:
	if in_zone and night:
		return maxi(danger, int(d["encounters"]["water"]["minDangerNearWaterAtNight"]))
	return danger


## The encounter chance per roll: the region's chance (encounter_chance), × chanceMult in the
## water zone, × nightMult as well there at night. Never above 1.
static func water_chance(d: Dictionary, danger: int, terrain_code: int, in_zone: bool, night: bool, rate: float = 1.0) -> float:
	var dg: int = water_danger(d, danger, in_zone, night)
	var c: float = encounter_chance(d, dg, terrain_code, rate)
	if in_zone:
		var w: Dictionary = d["encounters"]["water"]
		c *= float(w["chanceMult"])
		if night:
			c *= float(w["nightMult"])
	return clampf(c, 0.0, 1.0)


## A fight in the zone: "water" (a drowned group) with probability drownedShare[kind], else
## "region" (the usual pool).
static func water_pool_choice(d: Dictionary, kind: String, roll: float) -> String:
	var share: float = float(d["encounters"]["water"]["drownedShare"].get(kind, 0.0))
	return "water" if roll < share else "region"


## The formation for a fight: from encounters.water.pools or encounters.pools at the danger
## clamped to 1–3.
static func pick_formation(d: Dictionary, water: bool, danger: int, rng: RandomNumberGenerator) -> Array:
	var pools: Dictionary = d["encounters"]["water"]["pools"] if water else d["encounters"]["pools"]
	var forms: Array = pools.get(str(clampi(danger, 1, 3)), [])
	return forms[rng.randi_range(0, forms.size() - 1)] if not forms.is_empty() else []


## Bridge ambush: one roll the first time Aldric is on bridge cells in a crossing (5% by day,
## 12% at night); stepping off the bridge ends the crossing.
class BridgeWatch:
	var crossing: bool = false

	## True when this step starts a crossing and its roll hits.
	func step(d: Dictionary, on_bridge: bool, night: bool, allowed: bool, rng: RandomNumberGenerator) -> bool:
		if not on_bridge:
			crossing = false
			return false
		if crossing:
			return false
		crossing = true
		var p: Dictionary = d["encounters"]["water"]["bridgeAmbush"]["perCrossing"]
		return allowed and rng.randf() < float(p["night" if night else "day"])
