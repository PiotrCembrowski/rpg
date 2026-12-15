class_name Timeline
extends RefCounted
## An action timeline (5_battle.md §5): steps at a time in ms with a duration. A step's
## callable gets its progress 0..1 on every frame it is running, and exactly once at 1.0.
## Steps with a duration of 0 run once. Driven by advance(); seek() plays it frame by frame
## to a time (capture mode pauses Oath Strike at 360 ms this way).

const FRAME_MS: float = 1000.0 / 60.0

var t_ms: float = 0.0
var length_ms: float = 0.0
var _steps: Array[Dictionary] = []


## fn(p: float) for each frame of [at, at + dur].
func add(at_ms: float, dur_ms: float, fn: Callable) -> Timeline:
	_steps.append({"at": at_ms, "dur": dur_ms, "fn": fn, "done": false})
	length_ms = maxf(length_ms, at_ms + dur_ms)
	return self


## fn() once at a time.
func at(at_ms: float, fn: Callable) -> Timeline:
	return add(at_ms, 0.0, func(_p: float) -> void: fn.call())


## Makes the timeline at least this long (a hold at the end).
func hold_until(ms: float) -> Timeline:
	length_ms = maxf(length_ms, ms)
	return self


func advance(dt_ms: float) -> void:
	t_ms += dt_ms
	# Steps may add steps (a death after a hit), so walk by index.
	var i: int = 0
	while i < _steps.size():
		var s: Dictionary = _steps[i]
		i += 1
		if s["done"] or t_ms < float(s["at"]):
			continue
		var dur: float = float(s["dur"])
		var p: float = 1.0 if dur <= 0.0 else clampf((t_ms - float(s["at"])) / dur, 0.0, 1.0)
		if p >= 1.0:
			s["done"] = true
		(s["fn"] as Callable).call(p)


func finished() -> bool:
	if t_ms < length_ms:
		return false
	for s: Dictionary in _steps:
		if not s["done"]:
			return false
	return true


func seek(ms: float) -> void:
	while t_ms < ms - 0.001:
		advance(minf(FRAME_MS, ms - t_ms))


static func ease_in_quad(p: float) -> float:
	return p * p


static func ease_out_quad(p: float) -> float:
	return 1.0 - (1.0 - p) * (1.0 - p)
