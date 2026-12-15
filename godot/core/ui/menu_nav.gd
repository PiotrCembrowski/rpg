class_name MenuNav
extends RefCounted
## Menu navigation: wraps at both ends and skips disabled items.


## The next enabled index from `index` in direction `dir` (+1/−1), wrapping.
## Returns `index` when no other item is enabled, −1 when none is.
static func step(index: int, dir: int, enabled: Array[bool]) -> int:
	var n: int = enabled.size()
	if n == 0:
		return -1
	for k: int in range(1, n + 1):
		var i: int = posmod(index + dir * k, n)
		if enabled[i]:
			return i
	return -1


## The first enabled index at or after `index` (for initial selection).
static func first(enabled: Array[bool], index: int = 0) -> int:
	var n: int = enabled.size()
	for k: int in n:
		var i: int = posmod(index + k, n)
		if enabled[i]:
			return i
	return -1
