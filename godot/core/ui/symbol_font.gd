class_name SymbolFont
extends RefCounted
## Pixelify Sans and Jacquard 24 have no arrows, triangles, squares or ticks, which the UI uses
## (↑ ↓ ← → ▶ ▼ ▸ ■ □ ✓). Desktop builds fell back to whatever system font had them, and web
## builds have no system fonts at all (they drew boxes). This builds a small pixel bitmap
## font for those symbols in code and installs it as the fallback of the three UI fonts.
## It also turns off the `liga` ligatures: Pixelify's "fi" ligature reads as "A".

const CELL: int = 10      # the bitmap font's fixed size; it scales with the requested size
const ASCENT: int = 8
const DESCENT: int = 2

## Each symbol: rows of '#' and '.', and how far its bottom sits above the baseline.
const GLYPHS: Dictionary[String, Array] = {
	"↑": [0, ["..#..", ".###.", "#.#.#", "..#..", "..#..", "..#..", "..#.."]],
	"↓": [0, ["..#..", "..#..", "..#..", "..#..", "#.#.#", ".###.", "..#.."]],
	"←": [1, ["..#....", ".#.....", "#######", ".#.....", "..#...."]],
	"→": [1, ["....#..", ".....#.", "#######", ".....#.", "....#.."]],
	"▶": [0, ["#...", "##..", "###.", "####", "###.", "##..", "#..."]],
	"▼": [1, ["#######", ".#####.", "..###..", "...#..."]],
	"▸": [1, ["#..", "##.", "###", "##.", "#.."]],
	"■": [0, ["######", "######", "######", "######", "######", "######"]],
	"□": [0, ["######", "#....#", "#....#", "#....#", "#....#", "######"]],
	"✓": [0, ["......#", ".....#.", "#...#..", ".#.#...", "..#...."]],
}

static var _font: FontFile = null


## The symbol font (built once).
static func font() -> FontFile:
	if _font != null:
		return _font
	var size := Vector2i(CELL, 0)
	var keys: Array[String] = []
	keys.assign(GLYPHS.keys())
	var w_total: int = 0
	for k: String in keys:
		w_total += (GLYPHS[k][1][0] as String).length() + 1
	var img := Image.create(w_total, CELL, false, Image.FORMAT_LA8)
	var f := FontFile.new()
	f.fixed_size = CELL
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.set_cache_ascent(0, CELL, ASCENT)
	f.set_cache_descent(0, CELL, DESCENT)
	var x: int = 0
	for k: String in keys:
		var lift: int = int(GLYPHS[k][0])
		var rows: Array = GLYPHS[k][1]
		var w: int = (rows[0] as String).length()
		var h: int = rows.size()
		for y: int in h:
			for i: int in w:
				if (rows[y] as String)[i] == "#":
					img.set_pixel(x + i, y, Color(1, 1, 1, 1))
		var g: int = k.unicode_at(0)
		f.set_glyph_texture_idx(0, size, g, 0)
		f.set_glyph_uv_rect(0, size, g, Rect2(x, 0, w, h))
		f.set_glyph_size(0, size, g, Vector2(w, h))
		f.set_glyph_offset(0, size, g, Vector2(1, -h - lift))
		f.set_glyph_advance(0, CELL, g, Vector2(w + 2, 0))
		x += w + 1
	f.set_texture_image(0, size, 0, img)
	_font = f
	return _font


## Adds the symbols as a fallback to the UI fonts and turns off `liga`. Idempotent.
static func install() -> void:
	var sym: FontFile = font()
	var liga: int = TextServerManager.get_primary_interface().name_to_tag("liga")
	for path: String in ["res://ui/theme/pixelify_regular.tres", "res://ui/theme/pixelify_bold.tres", "res://ui/theme/jacquard.tres"]:
		var fv: FontVariation = load(path) as FontVariation
		if fv == null:
			push_error("SymbolFont: %s is not a FontVariation" % path)
			continue
		if not fv.fallbacks.has(sym):
			var fb: Array[Font] = fv.fallbacks.duplicate()
			fb.append(sym)
			fv.fallbacks = fb
		var feats: Dictionary = fv.opentype_features.duplicate()
		feats[liga] = 0
		fv.opentype_features = feats


## True when `font_res` (or one of its fallbacks) can draw every character of `text`.
static func covers(font_res: Font, text: String) -> bool:
	for i: int in text.length():
		var c: int = text.unicode_at(i)
		if c <= 32:
			continue
		var ok: bool = font_res.has_char(c)
		if not ok:
			for fb: Font in font_res.fallbacks:
				if fb.has_char(c):
					ok = true
		if not ok:
			return false
	return true
