class_name Cursors
extends RefCounted
## Pixel-art mouse cursors drawn in code at 3× scale: default pointer, examine eye, travel.

const S: int = 3
static var _cache: Dictionary[String, ImageTexture] = {}
static var _current: String = ""

const POINTER: Array[String] = [
	"X.......", "XX......", "XGX.....", "XGGX....", "XGGGX...", "XGGGGX..", "XGGGGGX.",
	"XGGGXXXX", "XGXGX...", "XX.XGX..", "X..XGX..", "....XX..",
]
const EYE: Array[String] = [
	"...ggggg...", ".gg.....gg.", "g...ddd...g", "g..ddwdd..g", "g...ddd...g", ".gg.....gg.", "...ggggg...",
]
const TRAVEL: Array[String] = [
	"....X....", "...XGX...", "..XGGGX..", ".XGGGGGX.", "XXXXGXXXX", "...XGX...", "...XGX...", "...XXX...",
]


static func _make(rows: Array[String]) -> ImageTexture:
	var h: int = rows.size()
	var w: int = rows[0].length()
	var img := Image.create((w + 2) * S, (h + 2) * S, false, Image.FORMAT_RGBA8)
	var cols: Dictionary = {"X": Color("#0A0908"), "G": Color("#C9A961"), "I": Color("#F2C24E"),
		"g": Color("#C9A961"), "d": Color("#786439"), "w": Color("#DDD5C4")}
	for y: int in h:  # a dark outline under every coloured pixel
		for x: int in w:
			if cols.has(rows[y][x]):
				img.fill_rect(Rect2i(x * S, y * S, 3 * S, 3 * S), Color("#0A0908"))
	for y: int in h:
		for x: int in w:
			var ch: String = rows[y][x]
			if cols.has(ch):
				img.fill_rect(Rect2i((x + 1) * S, (y + 1) * S, S, S), cols[ch])
	return ImageTexture.create_from_image(img)


static func use(kind: String) -> void:
	if kind == _current or DisplayServer.get_name() == "headless":
		return
	_current = kind
	if not _cache.has(kind):
		match kind:
			"examine":
				_cache[kind] = _make(EYE)
			"travel":
				_cache[kind] = _make(TRAVEL)
			_:
				_cache[kind] = _make(POINTER)
	var hotspot := Vector2(1, 1) * S
	if kind == "examine":
		hotspot = Vector2(6, 4) * S
	elif kind == "travel":
		hotspot = Vector2(5, 1) * S
	Input.set_custom_mouse_cursor(_cache[kind], Input.CURSOR_ARROW, hotspot)
