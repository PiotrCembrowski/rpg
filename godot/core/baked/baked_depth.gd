class_name BakedDepth
extends RefCounted
## A baked scene's per-pixel depth (section 10.2): depth.bin is uint16 little-endian,
## row-major, width × height; depth = x + y + z of the visible surface, 0 = nothing.
## Kept as one PackedByteArray; crops for actors are copied row by row.

var width: int = 0
var height: int = 0
var bytes: PackedByteArray = PackedByteArray()
var _zeros: PackedByteArray = PackedByteArray()


static func from_file(path: String, w: int, h: int) -> BakedDepth:
	var d := BakedDepth.new()
	d.width = w
	d.height = h
	d.bytes = FileAccess.get_file_as_bytes(path)
	if d.bytes.size() != w * h * 2:
		push_error("%s: %d bytes, expected %d" % [path, d.bytes.size(), w * h * 2])
	return d


## From rows of numbers (tests).
static func from_values(rows: Array) -> BakedDepth:
	var d := BakedDepth.new()
	d.height = rows.size()
	d.width = (rows[0] as Array).size()
	d.bytes.resize(d.width * d.height * 2)
	for y: int in d.height:
		for x: int in d.width:
			d.bytes.encode_u16((y * d.width + x) * 2, int(rows[y][x]))
	return d


func at(px: int, py: int) -> int:
	if px < 0 or py < 0 or px >= width or py >= height:
		return 0
	return bytes.decode_u16((py * width + px) * 2)


## The w×h block at (left, top) as RG8 bytes in file order (R = low byte, G = high byte;
## the shader reads it with depth_lo_hi). Outside the image is 0 (nothing).
func crop_bytes(left: int, top: int, w: int, h: int) -> PackedByteArray:
	if _zeros.size() < w * 2:
		_zeros.resize(w * 2)
	var out := PackedByteArray()
	var x0: int = clampi(left, 0, width)
	var x1: int = clampi(left + w, 0, width)
	for j: int in h:
		var py: int = top + j
		if py < 0 or py >= height or x1 <= x0:
			out.append_array(_zeros.slice(0, w * 2))
			continue
		if x0 > left:
			out.append_array(_zeros.slice(0, (x0 - left) * 2))
		var row: int = (py * width) * 2
		out.append_array(bytes.slice(row + x0 * 2, row + x1 * 2))
		if left + w > x1:
			out.append_array(_zeros.slice(0, (left + w - x1) * 2))
	return out


func crop_image(left: int, top: int, w: int, h: int) -> Image:
	return Image.create_from_data(w, h, false, Image.FORMAT_RG8, crop_bytes(left, top, w, h))
