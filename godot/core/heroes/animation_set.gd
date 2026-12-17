class_name AnimationSet
extends RefCounted
## Frames per (state, direction). A hero with an "animations" block in heroes.json gets
## idle and walk frames per direction (aliases fill the diagonals); every other sprite
## has its single front-facing frame, which every lookup falls back to.

const DIRECTIONS: Array[String] = ["s", "se", "e", "ne", "n", "nw", "w", "sw"]

var fallback: Texture2D
## state -> direction -> Array[Texture2D]
var frames: Dictionary = {}
var fps: float = 8.0

static var _by_sprite: Dictionary = {}


static func single(path: String) -> AnimationSet:
	var a := AnimationSet.new()
	if ResourceLoader.exists(path):
		a.fallback = load(path) as Texture2D
	return a


## The animation block of heroes.json: {fps, idle: {dir: [paths]}, walk: {...}, alias: {dir: dir}}.
static func from_dict(d: Dictionary, fallback_path: String) -> AnimationSet:
	var a := AnimationSet.single(fallback_path)
	a.fps = float(d.get("fps", 8.0))
	var alias: Dictionary = d.get("alias", {})
	for state: String in ["idle", "walk"]:
		var by_dir: Dictionary = d.get(state, {})
		for dir: String in by_dir:
			var list: Array[Texture2D] = []
			for p: Variant in by_dir[dir]:
				list.append(load(str(p)) as Texture2D)
			a.add(state, dir, list)
		for dir: String in alias:
			if not by_dir.has(dir) and by_dir.has(str(alias[dir])):
				a.add(state, dir, a.frames[state][str(alias[dir])])
	return a


## The set for a sprite file: a hero's animations when heroes.json has them for that
## file, else the single frame. Cached per path.
static func for_sprite(path: String) -> AnimationSet:
	if _by_sprite.has(path):
		return _by_sprite[path]
	var a: AnimationSet = null
	for h: Dictionary in Data.heroes():
		if str(h.get("file", "")) == path and h.get("animations") is Dictionary:
			a = from_dict(h["animations"], path)
	if a == null:
		a = single(path)
	_by_sprite[path] = a
	return a


func add(state: String, direction: String, textures: Array[Texture2D]) -> void:
	if not frames.has(state):
		frames[state] = {}
	frames[state][direction] = textures


func has_walk() -> bool:
	return frames.has("walk")


func frame(state: String, direction: String, t: float) -> Texture2D:
	var by_dir: Dictionary = frames.get(state, frames.get("idle", {}))
	var list: Array = by_dir.get(direction, by_dir.get("s", []))
	if list.is_empty():
		return fallback
	return list[int(floor(t * fps)) % list.size()]


## The 8-way direction name of a screen-space vector (y down).
static func direction_of(v: Vector2) -> String:
	if v.length_squared() < 0.0001:
		return "s"
	var a: float = fposmod(atan2(v.y, v.x), TAU)  # 0 = east, clockwise (y down)
	var idx: int = int(round(a / (TAU / 8.0))) % 8
	return ["e", "se", "s", "sw", "w", "nw", "n", "ne"][idx]
