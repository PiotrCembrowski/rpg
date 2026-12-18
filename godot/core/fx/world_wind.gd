class_name WorldWind
extends RefCounted
## The wind over a map (living-water prompt §3): `dir` blows mostly west → east and drifts
## ±driftDeg over minutes; `strength` idles between the low end of its range and gusts up to
## the top every gustEveryS seconds for gustLengthS. It feeds the background shader and the
## pixel particles. Deterministic for a seed; advance() is the only thing that moves it.
## Config (world2.json fx.wind): driftDeg, driftPeriodS, strength [min, max],
## gustEveryS [min, max], gustLengthS [min, max].

var cfg: Dictionary
var time: float = 0.0
var dir: Vector2 = Vector2.RIGHT
var strength: float = 0.3
var rng := RandomNumberGenerator.new()
var _gust_at: float = 0.0
var _gust_len: float = 3.0
var _gust_peak: float = 1.0


func _init(p_cfg: Dictionary, seed_value: int = 11) -> void:
	cfg = p_cfg
	rng.seed = seed_value
	_plan_gust(0.0)
	advance(0.0)


func advance(dt: float) -> void:
	time += dt
	var drift: float = deg_to_rad(float(cfg.get("driftDeg", 25.0)))
	var period: float = float(cfg.get("driftPeriodS", 240.0))
	# Two slow sines, so the drift never repeats exactly; together they stay within ±drift.
	var a: float = drift * (0.7 * sin(TAU * time / period) + 0.3 * sin(TAU * time / (period * 0.37) + 1.3))
	dir = Vector2(cos(a), sin(a))
	var rng_s: Array = cfg.get("strength", [0.3, 1.0])
	var lo: float = float(rng_s[0])
	var hi: float = float(rng_s[1])
	var idle: float = lo + (hi - lo) * 0.25 * (0.5 + 0.5 * sin(TAU * time / 53.0))
	strength = idle
	var u: float = (time - _gust_at) / _gust_len
	if u >= 0.0 and u <= 1.0:
		strength = lerpf(idle, _gust_peak, sin(PI * u))
	elif u > 1.0:
		_plan_gust(time)
	strength = clampf(strength, lo, hi)


## True while a gust is blowing.
func gusting() -> bool:
	var u: float = (time - _gust_at) / _gust_len
	return u >= 0.0 and u <= 1.0


func _plan_gust(now: float) -> void:
	var every: Array = cfg.get("gustEveryS", [8, 20])
	var length: Array = cfg.get("gustLengthS", [2, 4])
	_gust_at = now + rng.randf_range(float(every[0]), float(every[1]))
	_gust_len = rng.randf_range(float(length[0]), float(length[1]))
	var s: Array = cfg.get("strength", [0.3, 1.0])
	_gust_peak = rng.randf_range(lerpf(float(s[0]), float(s[1]), 0.6), float(s[1]))
