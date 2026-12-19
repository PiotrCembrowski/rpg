class_name StatusIcons
extends RefCounted
## Pixel icons for the Drowned's statuses (drowned prompt §5): a pale hand (grasped), a net
## (ensnared) and a curse mark (dirge); the Thief's: an arrow out (fleeing), a lantern burst (dazzled);
## the bandits' and hooligans': a shout (shaken), a drop (bleeding), a raised blow (winding: a
## wind-up), a red crosshair (aimed: an Aimed Shot's target) and a tankard (another_round: +30%
## on the next hit). 9×9 patterns, one colour each plus a dark outline,
## built once into textures; the UI draws them at whole-number scales.

const PATTERNS: Dictionary[String, Array] = {
	"grasped": [
		"..#.#.#..",
		"..#.#.#.#",
		"..#.#.#.#",
		"#.#####.#",
		"#.#######",
		".########",
		"..######.",
		"...####..",
		"...####..",
	],
	"ensnared": [
		"#...#...#",
		".#.#.#.#.",
		"..#...#..",
		".#.#.#.#.",
		"#...#...#",
		".#.#.#.#.",
		"..#...#..",
		".#.#.#.#.",
		"#...#...#",
	],
	"dirge": [
		"...###...",
		"..#...#..",
		"..#...#..",
		"...###...",
		"....#....",
		"..#####..",
		"....#....",
		"...#.#...",
		"..#...#..",
	],
	# The Thief: a running figure's arrow out (fleeing), a burst of lantern light (dazzled).
	"fleeing": [
		"....#....",
		".....#...",
		"......#..",
		"#########",
		"......#..",
		".....#...",
		"....#....",
		".........",
		"#.#.#.#.#",
	],
	"dazzled": [
		"....#....",
		".#..#..#.",
		"..#.#.#..",
		"...###...",
		"#########",
		"...###...",
		"..#.#.#..",
		".#..#..#.",
		"....#....",
	],
	# Bandits and hooligans.
	"shaken": [
		"#...#...#",
		".#..#..#.",
		".........",
		"..#####..",
		".#.....#.",
		".#.###.#.",
		".#.....#.",
		"..#####..",
		".........",
	],
	"bleeding": [
		"....#....",
		"....#....",
		"...###...",
		"...###...",
		"..#####..",
		"..#####..",
		"..#####..",
		"...###...",
		".........",
	],
	"winding": [
		"..####...",
		".#....#..",
		"#......#.",
		"#.....###",
		"#......#.",
		".#.......",
		"..#......",
		"...##....",
		".........",
	],
	"aimed": [
		"....#....",
		"..#####..",
		".#..#..#.",
		".#.....#.",
		"###.#.###",
		".#.....#.",
		".#..#..#.",
		"..#####..",
		"....#....",
	],
	"another_round": [
		".######..",
		".#....#..",
		".#....###",
		".#....#.#",
		".#....#.#",
		".#....###",
		".#....#..",
		".######..",
		".........",
	],
}
const COLORS: Dictionary[String, Color] = {
	"grasped": Color("#B8BCAE"), "ensnared": Color("#B09A6A"), "dirge": Color("#A88AC0"),
	"fleeing": Color("#C8C0B0"), "dazzled": Color("#F2B65A"),
	"shaken": Color("#D8C8A0"), "bleeding": Color("#B5473A"), "winding": Color("#E0A050"),
	"aimed": Color("#E04A3A"), "another_round": Color("#C8A060"),
}
const OUTLINE := Color("#0E0C10")

static var _cache: Dictionary[String, Texture2D] = {}


static func has(status: String) -> bool:
	return PATTERNS.has(status)


## The icon (11×11 with its outline), or null for a status without one.
static func icon(status: String) -> Texture2D:
	if not PATTERNS.has(status):
		return null
	if _cache.has(status):
		return _cache[status]
	var rows: Array = PATTERNS[status]
	var img := Image.create_empty(11, 11, false, Image.FORMAT_RGBA8)
	for y: int in 9:
		for x: int in 9:
			if str(rows[y])[x] != "#":
				continue
			for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var q := Vector2i(x + 1, y + 1) + d
				if img.get_pixelv(q).a == 0.0:
					img.set_pixelv(q, OUTLINE)
	for y: int in 9:
		for x: int in 9:
			if str(rows[y])[x] == "#":
				img.set_pixel(x + 1, y + 1, COLORS[status])
	var tex := ImageTexture.create_from_image(img)
	_cache[status] = tex
	return tex
