class_name PixelGlyphs
extends RefCounted
## Small pixel bitmaps drawn into a stage: selection ring, move marker, examine eye.

const RING_36x13: Array[String] = [
	"............OOOOOOOOOOOOO............",
	".......OOOOOiiiiiiiiiiiiiOOOOO.......",
	"....OOOiiiii.............iiiiiOOO....",
	"...Oiii.......................iiiO...",
	".OOi.............................iOO.",
	"O.i...............................i.O",
	"Oi.................................iO",
	"Oi.................................iO",
	"O.i...............................i.O",
	".OOi.............................iOO.",
	"...Oiii.......................iiiO...",
	"....OOOiiiii.............iiiiiOOO....",
	".......OOOOOiiiiiiiiiiiiiOOOOO.......",
	"............OOOOOOOOOOOOO............",
]
const RING_ORIGIN := Vector2i(18, 5)

const MOVE_MARKER: Array[String] = [
	".........TTTTTTTTTTT.........",
	"...........TTTTTTT...........",
	".........rrrrrrrrrrr.........",
	"......rrr.....T.....rrr......",
	"....rr.................rr....",
	"..rr.....................rr..",
	".r.....T.............T.....r.",
	".r...TTT.............TTT...r.",
	"r...TTTT.............TTTT...r",
	"r.TTTTTT.............TTTTTT.r",
	"r...TTTT.............TTTT...r",
	".r...TTT.............TTT...r.",
	".r.....T.............T.....r.",
	"..rr.....................rr..",
	"....rr.................rr....",
	"......rrr.....T.....rrr......",
	".........rrrrrrrrrrr.........",
	"...........TTTTTTT...........",
	".........TTTTTTTTTTT.........",
]
const MARKER_ORIGIN := Vector2i(14, 9)


## Draws a bitmap with its origin at `at` (rounded); palette maps characters to colours.
static func draw(ci: CanvasItem, rows: Array[String], origin: Vector2i, at: Vector2, palette: Dictionary) -> void:
	var x0: int = int(round(at.x)) - origin.x
	var y0: int = int(round(at.y)) - origin.y
	for y: int in rows.size():
		var row: String = rows[y]
		for x: int in row.length():
			var ch: String = row[x]
			if palette.has(ch):
				ci.draw_rect(Rect2(x0 + x, y0 + y, 1, 1), palette[ch])


## A w×h ellipse ring (outer 'O', inner 'i') for sizes other than 36×13.
static func raster_ring(w: int, h: int) -> Array[String]:
	if w == 36 and h == 13:
		return RING_36x13
	var W: int = w + 1
	var H: int = h + 1
	var rows: Array[String] = []
	for y: int in H:
		var r: String = ""
		for x: int in W:
			r += "O" if _edge(x, y, 0, W, H) else ("i" if _edge(x, y, 1, W, H) else ".")
		rows.append(r)
	return rows


static func _inside(x: int, y: int, inset: int, W: int, H: int) -> bool:
	var rx: float = W / 2.0 - inset
	var ry: float = H / 2.0 - inset
	if rx <= 0.0 or ry <= 0.0:
		return false
	return pow((x + 0.5 - W / 2.0) / rx, 2.0) + pow((y + 0.5 - H / 2.0) / ry, 2.0) <= 1.0


static func _edge(x: int, y: int, inset: int, W: int, H: int) -> bool:
	return _inside(x, y, inset, W, H) and not (_inside(x + 1, y, inset, W, H) and _inside(x - 1, y, inset, W, H) and _inside(x, y + 1, inset, W, H) and _inside(x, y - 1, inset, W, H))
