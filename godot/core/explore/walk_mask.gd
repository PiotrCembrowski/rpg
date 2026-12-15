class_name WalkMask
extends RefCounted
## A 1-bit walk mask: white = walkable feet position.

var width: int
var height: int
var bits: PackedByteArray  # 1 = walkable, row-major


static func from_image(img: Image) -> WalkMask:
	var m := WalkMask.new()
	m.width = img.get_width()
	m.height = img.get_height()
	m.bits.resize(m.width * m.height)
	var im: Image = img
	if im.is_compressed():
		im = img.duplicate()
		im.decompress()
	for y: int in m.height:
		for x: int in m.width:
			var c: Color = im.get_pixel(x, y)
			m.bits[y * m.width + x] = 1 if (c.r > 0.5 and c.a > 0.5) else 0
	return m


## For tests: rows of "." (blocked) and "#" (walkable).
static func from_rows(rows: Array[String]) -> WalkMask:
	var m := WalkMask.new()
	m.height = rows.size()
	m.width = rows[0].length()
	m.bits.resize(m.width * m.height)
	for y: int in m.height:
		for x: int in m.width:
			m.bits[y * m.width + x] = 1 if rows[y][x] == "#" else 0
	return m


func is_walkable(x: float, y: float) -> bool:
	var ix: int = int(floor(x))
	var iy: int = int(floor(y))
	if ix < 0 or iy < 0 or ix >= width or iy >= height:
		return false
	return bits[iy * width + ix] == 1
