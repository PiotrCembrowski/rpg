class_name WorldUI
extends Control
## The world map's UI layer (section 11.1), laid out like reference/world/world_map_board.html:
## parchment banners and small labels at map points (placed with stage_to_ui), location
## icons, "YOU ARE HERE", and the fixed corners: compass, current objective, title
## cartouche, legend (Q), flavour scroll, scale bar and controls bar. Also the info panel.

const INK := Color("#2A1C10")
const INK_SUB := Color("#5A4428")
const PAPER_TOP := Color("#E9DCBC")
const PAPER_BOTTOM := Color("#CDB98E")
const PAPER_EDGE := Color("#3A2A18")
const PAPER_INSET := Color("#B89A5E")
const TEXT := Color("#ECE4D3")
const GOLD := Color("#F2C24E")
const DARK_BG := Color(12 / 255.0, 10 / 255.0, 9 / 255.0, 0.86)
const DARK_EDGE := Color("#3A3530")
const ICON_GAP: float = 6.0

var map: Node  # WorldMap
var stage: PixelStage
## Things pinned to a stage point: {node: Control, at: Vector2 (stage), anchor: Vector2 (0..1 of its size)}
var pinned: Array[Dictionary] = []
var icon_layer: IconLayer
var you_are_here: Label
var objective: RichTextLabel
var objective_panel: PanelContainer
var legend: PanelContainer
var info: PanelContainer
var info_text: RichTextLabel
var actions: ChoiceList
var _fonts: Dictionary[String, Font] = {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func font(kind: String, spacing: float = 0.0) -> Font:
	var key: String = "%s_%s" % [kind, spacing]
	if _fonts.has(key):
		return _fonts[key]
	var base: Font = Palette.display() if kind == "display" else (Palette.bold() if kind == "bold" else Palette.regular())
	var f := FontVariation.new()
	f.base_font = base
	f.spacing_glyph = int(round(spacing))
	_fonts[key] = f
	return f


func build(world: Dictionary, graph: WorldGraph) -> void:
	icon_layer = IconLayer.new()
	icon_layer.ui = self
	add_child(icon_layer)
	for id: String in graph.order:
		var n: Dictionary = graph.node(id)
		if n.get("banner") is Array:
			var large: bool = str(n.get("bannerSize", "")) == "large"
			var b := Parchment.new()
			b.ui = self
			b.lines = [[str(n.get("name", id)), font("display"), 38 if large else 28, INK]]
			if n.has("subtitle"):
				b.lines.append([str(n["subtitle"]), font("regular", 0.9), 15, INK_SUB])
			b.padding = Vector4(20, 6, 20, 7)
			add_child(b)
			b.fit()
			pin(b, Vector2(float(n["banner"][0]), float(n["banner"][1])), Vector2(0.5, 0.5))
			b.set_meta("node", id)
		elif n.get("label") is Array:
			var l := _outlined(str(n.get("name", id)), 15)
			add_child(l)
			pin(l, Vector2(float(n["label"][0]), float(n["label"][1])), Vector2(0.5, 0.0))
			l.set_meta("node", id)
	you_are_here = _outlined(Data.text("world.you_are_here"), 15, GOLD, font("bold", 1.8))
	add_child(you_are_here)
	_build_corners(world.get("ui", {}))
	_build_info()


## Keeps `c` at stage point `at`, `anchor` being the point of c that sits there.
func pin(c: Control, at: Vector2, anchor: Vector2) -> void:
	pinned.append({"node": c, "at": at, "anchor": anchor})


func _process(_delta: float) -> void:
	for p: Dictionary in pinned:
		var c: Control = p["node"]
		c.position = (stage.stage_to_ui(p["at"]) - c.size * Vector2(p["anchor"])).round()
	icon_layer.queue_redraw()


func _outlined(text: String, px: int, col: Color = TEXT, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f if f != null else font("regular"))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = l.get_minimum_size()
	l.ready.connect(func() -> void: l.size = l.get_minimum_size())
	return l


static func dark_box(edge: Color = DARK_EDGE, bg: Color = DARK_BG) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(3)
	return s


func _panel(style: StyleBox, pad: Vector4) -> PanelContainer:
	var p := PanelContainer.new()
	var s: StyleBox = style.duplicate()
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(text: String, f: Font, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_corners(u: Dictionary) -> void:
	var compass := Compass.new()
	compass.ui = self
	compass.position = Vector2(34, 26)
	compass.size = Vector2(132, 132)
	add_child(compass)
	# current objective
	objective_panel = _panel(dark_box(), Vector4(18, 12, 18, 14))
	objective_panel.position = Vector2(188, 30)
	objective_panel.custom_minimum_size = Vector2(440, 0)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 6)
	ov.add_child(_label(Data.text("world.objective"), font("regular", 2.8), 14, Color("#A89F8E")))
	objective = RichTextLabel.new()
	objective.bbcode_enabled = true
	objective.fit_content = true
	objective.scroll_active = false
	objective.custom_minimum_size = Vector2(398, 0)
	objective.add_theme_font_override("normal_font", font("regular"))
	objective.add_theme_font_size_override("normal_font_size", 19)
	objective.add_theme_color_override("default_color", TEXT)
	objective.add_theme_constant_override("line_separation", 3)
	objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(objective)
	objective_panel.add_child(ov)
	add_child(objective_panel)
	# title cartouche
	var title: Array = u.get("title", ["", ""])
	var cart := _panel(_cartouche_box(), Vector4(18, 14, 28, 16))
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 16)
	var cross := Cross.new()
	cross.custom_minimum_size = Vector2(44, 64)
	ch.add_child(cross)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	var tl := _label(str(title[0]), font("display"), 56, TEXT)
	tl.add_theme_constant_override("line_spacing", -6)
	cv.add_child(tl)
	cv.add_child(_label(str(title[1]), font("regular", 1.8), 18, Color("#C9A961")))
	ch.add_child(cv)
	cart.add_child(ch)
	add_child(cart)
	cart.size = cart.get_combined_minimum_size()
	cart.position = Vector2(1920 - 30 - 5 - cart.size.x, 26 + 5)
	_rings(cart, [[5.0, Color("#C9A961"), true], [2.0, Color("#1A1208"), true]], true)
	# legend
	legend = _panel(_legend_box(), Vector4(16, 16, 20, 16))
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	for row: Array in u.get("legend", []):
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var ic := IconRect.new()
		ic.kind = str(row[0])
		ic.custom_minimum_size = Vector2(24, 24)
		h.add_child(ic)
		h.add_child(_label(str(row[1]), font("regular"), 17, TEXT))
		lv.add_child(h)
	legend.add_child(lv)
	add_child(legend)
	legend.size = legend.get_combined_minimum_size()
	legend.position = Vector2(1920 - 30 - legend.size.x, 1080 - 108 - legend.size.y)
	_rings(legend, [[-3.0, Color("#6E5A2E"), false]], false)
	# flavour scroll
	var fl := Parchment.new()
	fl.ui = self
	fl.padding = Vector4(26, 18, 26, 20)
	fl.shadow = 5.0
	for line: Variant in u.get("flavour", []):
		fl.lines.append([str(line), font("display"), 30, INK])
	fl.line_height = 1.12
	fl.min_width = 430
	fl.align_left = true
	add_child(fl)
	fl.fit()
	fl.position = Vector2(30, 1080 - 30 - fl.size.y)
	# scale bar
	var sb := ScaleBar.new()
	sb.ui = self
	add_child(sb)
	sb.size = Vector2(304 + 36 + 6, 10 + 4 + 4 + 18 + 22 + 6)
	sb.position = Vector2(1920 - 30 - sb.size.x, 1080 - 30 - sb.size.y)
	# controls
	var cb := _panel(dark_box(), Vector4(22, 9, 22, 9))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 26)
	for pair: Array in u.get("controls", []):
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.autowrap_mode = TextServer.AUTOWRAP_OFF
		r.scroll_active = false
		r.add_theme_font_override("normal_font", font("regular"))
		r.add_theme_font_override("bold_font", font("bold"))
		r.add_theme_font_size_override("normal_font_size", 17)
		r.add_theme_font_size_override("bold_font_size", 17)
		r.add_theme_color_override("default_color", Color("#C8BFAE"))
		r.text = "[b][color=#F2C24E]%s[/color][/b] %s" % [pair[0], pair[1]]
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(r)
	cb.add_child(hb)
	add_child(cb)
	await get_tree().process_frame
	for r: Node in hb.get_children():
		(r as RichTextLabel).custom_minimum_size = Vector2((r as RichTextLabel).get_content_width(), 22)
	cb.size = cb.get_combined_minimum_size()
	cb.position = Vector2(round((1920 - cb.size.x) / 2.0), 1080 - 30 - cb.size.y)


## Box-shadow rings around (grow > 0, filled behind) or inside (grow < 0, a 2 px line) a panel.
func _rings(c: Control, rings: Array, behind: bool) -> void:
	var r := Rings.new()
	r.rings = rings
	r.position = c.position
	r.size = c.size
	add_child(r)
	if behind:
		move_child(r, c.get_index())
	if c == legend:
		legend.visibility_changed.connect(func() -> void: r.visible = legend.visible)


func _cartouche_box() -> StyleBoxFlat:
	var s := dark_box(Color("#6E5A2E"), Color(16 / 255.0, 13 / 255.0, 11 / 255.0, 0.94))
	s.expand_margin_left = 0
	s.shadow_size = 0
	return s


func _legend_box() -> StyleBoxFlat:
	return dark_box()


func _build_info() -> void:
	info = _panel(dark_box(Color("#6E5A2E")), Vector4(20, 14, 20, 16))
	info.custom_minimum_size = Vector2(420, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	info_text = RichTextLabel.new()
	info_text.bbcode_enabled = true
	info_text.fit_content = true
	info_text.scroll_active = false
	info_text.custom_minimum_size = Vector2(380, 0)
	info_text.add_theme_font_override("normal_font", font("regular"))
	info_text.add_theme_font_override("bold_font", font("display"))
	info_text.add_theme_font_size_override("normal_font_size", 18)
	info_text.add_theme_font_size_override("bold_font_size", 34)
	info_text.add_theme_color_override("default_color", TEXT)
	info_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(info_text)
	actions = ChoiceList.new()
	actions.font_size = 22
	actions.spacing = 34.0
	actions.unit = 2.0
	actions.visible = false
	v.add_child(actions)
	info.add_child(v)
	info.visible = false
	add_child(info)


func set_objective(text: String, highlight: String) -> void:
	var t: String = text.replace("[", "(")
	if not highlight.is_empty() and t.contains(highlight):
		t = t.replace(highlight, "[color=#F2C24E]%s[/color]" % highlight)
	objective.text = t


## The info panel beside a node: name, subtitle, examine text, travel time, danger, status.
## A line "{skulls:n}" draws the danger as n red skulls out of 3.
func show_info(n: Dictionary, lines: PackedStringArray, at_stage: Vector2, choices: Array[String] = []) -> void:
	info_text.clear()
	info_text.append_text("[font_size=34][b]%s[/b][/font_size]" % str(n.get("name", "")))
	if n.has("subtitle"):
		info_text.append_text("\n[color=#C9A961]%s[/color]" % str(n["subtitle"]))
	for l: String in lines:
		var m: RegExMatch = _skull_re.search(l)
		if m == null:
			info_text.append_text("\n" + l)
			continue
		info_text.append_text("\n" + l.substr(0, m.get_start()))
		var k: int = int(m.get_string(1))
		for i: int in 3:
			info_text.add_image(skull(i < k), 21, 21)
			info_text.append_text(" ")
	actions.visible = not choices.is_empty()
	if actions.visible:
		actions.set_items(choices)
		actions.size.x = 360
	info.visible = true
	info.reset_size()
	await get_tree().process_frame
	info.size = info.get_combined_minimum_size()
	# TODO(design): the spec gives no place for the info panel; it sits 56 px right of the node (left when it
	# would leave the screen), vertically centred and clamped, so the token and the node stay visible.
	var p: Vector2 = stage.stage_to_ui(at_stage) + Vector2(56, -info.size.y / 2.0)
	if p.x + info.size.x > 1890:
		p.x = stage.stage_to_ui(at_stage).x - 56 - info.size.x
	p.y = clampf(p.y, 180, 1080 - 110 - info.size.y)
	info.position = p.round()


var _skull_re: RegEx = RegEx.create_from_string("\\{skulls:(\\d)\\}")
var _skulls: Dictionary[bool, ImageTexture] = {}

const SKULL: Array[String] = [
	".xxxxx.",
	"xxxxxxx",
	"x..x..x",
	"xxxxxxx",
	".xx.xx.",
	".x.x.x.",
	".......",
]


## A 7×7 pixel skull (red when lit, grey when not).
func skull(lit: bool) -> ImageTexture:
	if _skulls.has(lit):
		return _skulls[lit]
	var img := Image.create_empty(7, 7, false, Image.FORMAT_RGBA8)
	for y: int in 7:
		for x: int in 7:
			if SKULL[y][x] == "x":
				img.set_pixel(x, y, Color("#D9694F") if lit else Color("#5E5A55"))
	_skulls[lit] = ImageTexture.create_from_image(img)
	return _skulls[lit]


func hide_info() -> void:
	info.visible = false
	actions.visible = false


func toggle_legend() -> void:
	legend.visible = not legend.visible


func place_you_are_here(token_rect_stage: Rect2) -> void:
	var bottom: Vector2 = stage.stage_to_ui(Vector2(token_rect_stage.get_center().x, token_rect_stage.end.y))
	you_are_here.position = (bottom + Vector2(-you_are_here.size.x / 2.0, 4)).round()


## Icons beside banners and labels: drawn in one pass.
class IconLayer:
	extends Control
	var ui: WorldUI
	## [{kinds: [..], at: Vector2 (stage, top-left of the row), size: float}]
	var rows: Array[Dictionary] = []

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for r: Dictionary in rows:
			var x: Vector2 = ui.stage.stage_to_ui(r["at"])
			var k: float = ui.stage.stage_to_ui(Vector2(1, 0)).x - ui.stage.stage_to_ui(Vector2.ZERO).x
			for kind: String in r["kinds"]:
				var s: float = (40.0 if kind == "main_quest" else float(r["size"])) * k
				MapIcons.draw(self, kind, x.round(), s)
				x.x += s + WorldUI.ICON_GAP * k


class Rings:
	extends Control
	var rings: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for r: Array in rings:
			var g: float = r[0]
			if g > 0.0:
				draw_rect(Rect2(Vector2.ZERO, size).grow(g), r[1])
			else:
				draw_rect(Rect2(Vector2.ZERO, size).grow(g - 1.0), r[1], false, 2.0)


class IconRect:
	extends Control
	var kind: String = ""

	func _draw() -> void:
		MapIcons.draw(self, kind, Vector2.ZERO, size.x, false)


## The parchment of banners and the flavour scroll: a vertical gradient, a 3 px dark edge,
## a 2 px inset rim and a drop shadow.
class Parchment:
	extends Control
	var ui: WorldUI
	var lines: Array = []  # [text, font, px, colour]
	var padding := Vector4(20, 6, 20, 7)
	var shadow: float = 4.0
	var line_height: float = 1.0
	var min_width: float = 0.0
	var align_left: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _line_h(l: Array) -> float:
		return float(l[2]) * (line_height if l[1] == lines[0][1] else 1.1)

	func fit() -> void:
		var w: float = 0.0
		var h: float = 0.0
		for i: int in lines.size():
			var l: Array = lines[i]
			w = maxf(w, (l[1] as Font).get_string_size(str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(l[2])).x)
			h += _line_h(l) + (2.0 if i > 0 and l[1] != lines[0][1] else 0.0)
		size = Vector2(maxf(min_width, w + padding.x + padding.z + 6), h + padding.y + padding.w + 6).round()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(Rect2(Vector2(0, shadow), size), Color(0, 0, 0, 0.45))
		draw_rect(r, WorldUI.PAPER_EDGE)
		var inner: Rect2 = r.grow(-3)
		draw_polygon(PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]),
			PackedColorArray([WorldUI.PAPER_TOP, WorldUI.PAPER_TOP, WorldUI.PAPER_BOTTOM, WorldUI.PAPER_BOTTOM]))
		draw_rect(inner.grow(-1), WorldUI.PAPER_INSET, false, 2.0)
		var y: float = 3 + padding.y
		for i: int in lines.size():
			var l: Array = lines[i]
			var f: Font = l[1]
			var px: int = int(l[2])
			if i > 0 and f != lines[0][1]:
				y += 2.0
			var lh: float = _line_h(l)
			var w: float = f.get_string_size(str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var x: float = 3 + padding.x if align_left else (size.x - w) / 2.0
			var base: float = y + (lh - (f.get_ascent(px) + f.get_descent(px))) / 2.0 + f.get_ascent(px)
			draw_string(f, Vector2(round(x), round(base)), str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, l[3])
			y += lh


class Compass:
	extends Control
	var ui: WorldUI

	func _draw() -> void:
		var k: float = size.x / 66.0
		var c := Vector2(33, 33) * k
		draw_arc(c, 22 * k, 0, TAU, 64, Color("#C9A961"), 2 * k)
		draw_arc(c, 17 * k, 0, TAU, 64, Color("#6E5A2E"), 1 * k)
		var tri := func(pts: Array, col: Color) -> void:
			var p := PackedVector2Array()
			for q: Vector2 in pts:
				p.append(q * k)
			draw_colored_polygon(p, col)
		tri.call([Vector2(33, 6), Vector2(37, 29), Vector2(33, 33), Vector2(29, 29)], Color("#E8D49A"))
		tri.call([Vector2(33, 60), Vector2(37, 37), Vector2(33, 33), Vector2(29, 37)], Color("#8E6F34"))
		tri.call([Vector2(6, 33), Vector2(29, 29), Vector2(33, 33), Vector2(29, 37)], Color("#8E6F34"))
		tri.call([Vector2(60, 33), Vector2(37, 29), Vector2(33, 33), Vector2(37, 37)], Color("#E8D49A"))
		tri.call([Vector2(33, 12), Vector2(35, 31), Vector2(33, 33), Vector2(31, 31)], Color("#F7EBC4"))
		draw_rect(Rect2(Vector2(31, 31) * k, Vector2(4, 4) * k), Color("#2A1C10"))
		var f: Font = ui.font("regular")
		var px: int = int(7 * k)
		for l: Array in [["N", Vector2(33, 5), true], ["S", Vector2(33, 66), true], ["W", Vector2(2, 35.5), false], ["E", Vector2(60, 35.5), false]]:
			var w: float = f.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var at: Vector2 = l[1] * k - (Vector2(w / 2.0, 0) if l[2] else Vector2.ZERO)
			draw_string(f, at, l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, WorldUI.TEXT)


class Cross:
	extends Control

	func _draw() -> void:
		var k: float = size.x / 11.0
		for r: Array in [[Rect2(4, 0, 3, 16), "#C9A961"], [Rect2(0, 4, 11, 3), "#C9A961"], [Rect2(5, 1, 1, 14), "#F2DFA0"],
				[Rect2(1, 5, 9, 1), "#F2DFA0"], [Rect2(4, 4, 3, 3), "#D9694F"]]:
			var rr: Rect2 = r[0]
			draw_rect(Rect2(rr.position * k, rr.size * k), Color(r[1]))


class ScaleBar:
	extends Control
	var ui: WorldUI

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, WorldUI.DARK_BG)
		draw_rect(r.grow(-1.5), WorldUI.DARK_EDGE, false, 3.0)
		var bar := Rect2(3 + 18, 3 + 12, 304, 14)
		draw_rect(bar, WorldUI.TEXT, false, 2.0)
		for i: int in 4:
			if i % 2 == 0:
				draw_rect(Rect2(bar.position + Vector2(2 + i * 75, 2), Vector2(75, 10)), WorldUI.TEXT)
		var f: Font = ui.font("regular")
		var labels: Array[String] = ["0", "1", "2", "3", Data.text("world.scale")]
		var y: float = bar.end.y + 4 + f.get_ascent(14)
		var widths: Array[float] = []
		var total: float = 0.0
		for l: String in labels:
			widths.append(f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
			total += widths[-1]
		var gap: float = (304.0 - total) / (labels.size() - 1)  # CSS space-between
		var x: float = bar.position.x
		for i: int in labels.size():
			draw_string(f, Vector2(round(x), round(y)), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, WorldUI.TEXT)
			x += widths[i] + gap
