class_name AnimationSet
extends RefCounted
## Frames per (state, direction). Only one front-facing frame exists per context today;
## every lookup falls back to it, so new frames can be dropped in as data later.

const DIRECTIONS: Array[String] = ["s", "se", "e", "ne", "n", "nw", "w", "sw"]

var fallback: Texture2D
## state -> direction -> Array[Texture2D]
var frames: Dictionary = {}
var fps: float = 8.0


static func single(path: String) -> AnimationSet:
	var a := AnimationSet.new()
	if ResourceLoader.exists(path):
		a.fallback = load(path) as Texture2D
	return a


func add(state: String, direction: String, textures: Array[Texture2D]) -> void:
	if not frames.has(state):
		frames[state] = {}
	frames[state][direction] = textures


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
