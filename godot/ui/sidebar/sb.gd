class_name Sb
extends RefCounted
## Shared look of the in-game sidebar: the theme (ui/theme/sidebar_theme.tres), its colours
## (type "Sidebar"), the fonts (Pixelify Sans for text, Jacquard 24 for titles; the design's
## Inter body text is not in the project, so Pixelify at the same size stands in) and the
## sidebar art. Icons are 24×24 drawn at 3× (72 px) and glyphs at 3 px per pixel, nearest,
## whole-number scales only.

const THEME_PATH: String = "res://ui/theme/sidebar_theme.tres"
const ART: String = "res://assets/ui/sidebar/"
const ICON_SCALE: int = 3
const GLYPH_SCALE: int = 3

static var _theme: Theme = null


static func theme() -> Theme:
	if _theme == null:
		_theme = load(THEME_PATH) as Theme
	return _theme


static func c(key: String) -> Color:
	var t: Theme = theme()
	if t.has_color(key, "Sidebar"):
		return t.get_color(key, "Sidebar")
	push_error("Sb: no colour '%s'" % key)
	return Color.MAGENTA


## Textures are kept here: one drawn with draw_texture_rect() and held by nothing else would
## be freed after _draw() (the resource cache keeps no strong reference) and draw white.
static var _tex: Dictionary[String, Texture2D] = {}


static func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex[path]


static func icon(id: String) -> Texture2D:
	return tex(ART + "icons/icon_%s.png" % id)


static func glyph(id: String) -> Texture2D:
	return tex(ART + "glyphs/%s.png" % id)


static func frame(id: String) -> Texture2D:
	return tex(ART + "frames/%s.png" % id)


## A StyleBox of the theme by its panel type (SbPanel, SbCard, SbTooltip ...).
static func box(type_name: String) -> StyleBox:
	return theme().get_stylebox("panel", type_name)


## A plain label in the sidebar's fonts. `kind`: "text" (Pixelify), "bold", "title" (Jacquard).
static func label(text: String, size: int, color: Color, kind: String = "text", spacing: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font(kind, spacing))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static var _spaced: Dictionary[String, Font] = {}


## The font for a kind, with extra letter spacing for the small spaced capitals.
static func font(kind: String = "text", spacing: int = 0) -> Font:
	var base: Font = Palette.display() if kind == "title" else (Palette.bold() if kind == "bold" else Palette.regular())
	if spacing == 0:
		return base
	var key: String = "%s:%d" % [kind, spacing]
	if not _spaced.has(key):
		var v := FontVariation.new()
		v.base_font = base
		v.spacing_glyph = spacing
		_spaced[key] = v
	return _spaced[key]


## A label of small spaced capitals (section heads, sub-lines like "CHARACTER · STATS").
static func caps(text: String, size: int = 14, color: Color = Color(0, 0, 0, 0), spacing: int = 3) -> Label:
	return label(tr_text(text).to_upper(), size, c("muted") if color.a == 0.0 else color, "text", spacing)


## A text.json string, passed through tr() so a later translation can replace it.
static func t(key: String, fallback: String = "") -> String:
	return TranslationServer.translate(Data.text(key, fallback))


static func tr_text(s: String) -> String:
	return TranslationServer.translate(s)


## A TextureRect drawing `tex` at a whole-number scale, nearest.
static func pixel_rect(tex: Texture2D, scale: int, logical := Vector2.ZERO) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		if logical != Vector2.ZERO:
			r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		r.size = (logical if logical != Vector2.ZERO else tex.get_size()) * scale
		r.custom_minimum_size = r.size
	return r


## A Panel with a theme box (for fixed-size frames drawn behind children).
static func panel(type_name: String, rect: Rect2) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", box(type_name))
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## A flat box (fill and optional border), for bars, pips, badges and pins.
static func flat(fill: Color, border: Color = Color(0, 0, 0, 0), width: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.anti_aliasing = false
	if width > 0:
		s.border_color = border
		s.set_border_width_all(width)
	return s


## The gold glow under a selected button (rgba(201,169,97,0.45), size 10).
static func glow() -> StyleBox:
	return box("SbGlow")


## Draws text left-aligned with its top at `top_left` (CanvasItem draw helpers).
static func draw_text(ci: CanvasItem, top_left: Vector2, text: String, size: int, color: Color, kind: String = "text") -> void:
	var f: Font = font(kind)
	ci.draw_string(f, top_left + Vector2(0, f.get_ascent(size)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func text_width(text: String, size: int, kind: String = "text", spacing: int = 0) -> float:
	return font(kind, spacing).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
