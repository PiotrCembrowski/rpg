class_name SideNav
extends Control
## The open sidebar's left column (320 wide, #0D0C11, a 6 px gold right edge and a 6 px
## dark line; padding 32 / 24 / 28): the brand, MENU with the three nav buttons, PARTY
## with portrait, name, HP and bar per hero, the LOCATION box and the key hints.

signal chosen(panel_id: String)

const WIDTH: float = 320.0
const PAD_TOP: float = 32.0
const PAD_X: float = 24.0
const PAD_BOTTOM: float = 28.0
const KEYS: Dictionary[String, String] = {"profile": "1", "map": "2", "settings": "3"}

var buttons: Dictionary[String, SbNavButton] = {}
var selected: String = "profile"
## True while focus is on the nav (the cursor shows beside the selected button).
var focused: bool = true
var chapter_label: Label
var party_box: VBoxContainer
var loc_name: Label
var loc_sub: Label
var _cursor: TextureRect


func _init() -> void:
	size = Vector2(WIDTH, 1080)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Sb.c("panel")
	bg.size = Vector2(WIDTH - 12, 1080)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var gold := ColorRect.new()
	gold.color = Sb.c("gold")
	gold.position = Vector2(WIDTH - 12, 0)
	gold.size = Vector2(6, 1080)
	gold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gold)
	var dark := ColorRect.new()
	dark.color = Sb.c("outline")
	dark.position = Vector2(WIDTH - 6, 0)
	dark.size = Vector2(6, 1080)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	_build_brand()
	var menu := Sb.caps(Sb.t("sidebar.nav.heading"), 14)
	menu.position = Vector2(PAD_X, 124)
	add_child(menu)
	var y: float = 154.0
	for id: String in SidebarLogic.PANELS:
		var b := SbNavButton.new(id, Sb.t("sidebar.nav." + id), KEYS[id])
		b.position = Vector2(PAD_X, y)
		b.pressed.connect(func() -> void: chosen.emit(id))
		add_child(b)
		buttons[id] = b
		y += SbNavButton.SIZE.y + 12.0
	_cursor = Sb.pixel_rect(Sb.glyph("cursor_right"), Sb.GLYPH_SCALE)
	_cursor.modulate = Sb.c("gold")
	add_child(_cursor)
	var party := Sb.caps(Sb.t("sidebar.nav.party"), 14)
	party.position = Vector2(PAD_X, 494)
	add_child(party)
	party_box = VBoxContainer.new()
	party_box.add_theme_constant_override("separation", 12)
	party_box.position = Vector2(PAD_X, 524)
	party_box.size = Vector2(WIDTH - 12 - PAD_X * 2, 260)
	party_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(party_box)
	_build_location()
	var hints := HBoxContainer.new()
	hints.add_theme_constant_override("separation", 16)
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints.add_child(SbKeyCap.hint(["Z"], Sb.t("sidebar.hint.open")))
	hints.add_child(SbKeyCap.hint(["X"], Sb.t("sidebar.hint.close")))
	hints.position = Vector2(PAD_X, 1080 - PAD_BOTTOM - 26)
	add_child(hints)


func _build_brand() -> void:
	var em := Sb.pixel_rect(Sb.icon("emblem"), 2)
	em.position = Vector2(PAD_X + 4, PAD_TOP + 4)
	add_child(em)
	var t := Sb.label(Sb.t("sidebar.brand"), 25, Sb.c("ink"), "title")
	t.position = Vector2(PAD_X + 70, PAD_TOP - 2)
	add_child(t)
	chapter_label = Sb.caps("", 14, Sb.c("muted"), 3)
	chapter_label.position = Vector2(PAD_X + 70, PAD_TOP + 38)
	add_child(chapter_label)


func _build_location() -> void:
	var box := Sb.panel("SbCard", Rect2(PAD_X, 1080 - PAD_BOTTOM - 26 - 26 - 94, WIDTH - 12 - PAD_X * 2, 94))
	add_child(box)
	var l := Sb.caps(Sb.t("sidebar.nav.location"), 12, Sb.c("label"), 3)
	l.position = Vector2(16, 14)
	box.add_child(l)
	loc_name = Sb.label("", 22, Sb.c("ink"), "bold")
	loc_name.position = Vector2(16, 34)
	loc_name.size = Vector2(box.size.x - 32, 28)
	loc_name.clip_text = true
	loc_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(loc_name)
	loc_sub = Sb.label("", 15, Sb.c("muted"))
	loc_sub.position = Vector2(16, 64)
	loc_sub.size = Vector2(box.size.x - 32, 20)
	loc_sub.clip_text = true
	loc_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(loc_sub)


## Fills the brand line, the party rows and the location box from the game state.
func refresh(sub_lines: Dictionary, location: String, sub_location: String) -> void:
	chapter_label.text = chapter_line()
	for id: String in buttons:
		buttons[id].set_sub(str(sub_lines.get(id, "")))
	loc_name.text = location
	loc_sub.text = sub_location
	clear_cache()
	for n: Node in party_box.get_children():
		party_box.remove_child(n)
		n.queue_free()
	for id: String in SidebarLogic.hero_ids():
		party_box.add_child(_party_row(id))


## "CHAPTER I · NIGHT": the chapter from GameState (flag "chapter", a Roman numeral or a
## number) and the time of day; with no chapter only the time of day.
# TODO(design): the game has no chapters yet; a "chapter" flag shows "CHAPTER N · NIGHT", else the
# line is only the time of day.
static func chapter_line() -> String:
	var tod: String = Sb.t("time." + GameState.time_of_day())
	var ch: Variant = GameState.flags.get("chapter")
	if ch == null or str(ch).is_empty():
		return tod.to_upper()
	var s: String = str(ch)
	if s.is_valid_int():
		s = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"][clampi(int(s), 0, 10)]
	return (Sb.t("sidebar.chapter") % s + " · " + tod).to_upper()


func _party_row(id: String) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(266, 48)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", Sb.flat(Color(0, 0, 0, 0), Sb.c("gold_dark"), 3))
	frame.size = Vector2(48, 48)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(frame)
	var pt: Texture2D = portrait(id)
	if pt != null:
		# The 24 px portrait at 2× (48), clipped to the inside of the 3 px border.
		var holder := Control.new()
		holder.position = Vector2(3, 3)
		holder.size = Vector2(42, 42)
		holder.clip_contents = true
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var img := Sb.pixel_rect(pt, 2, Vector2(24,24))
		img.position = Vector2(-3, -3)
		holder.add_child(img)
		row.add_child(holder)
	var c: Combatant = _state().get_c(id)
	var name := Sb.label(c.name, 18, Sb.c("ink"), "bold")
	name.position = Vector2(60, 2)
	row.add_child(name)
	var hp: int = c.hp
	var mx: int = maxi(1, c.max_hp)
	var v := Sb.label("%d/%d" % [hp, mx], 14, Sb.c("muted"))
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.position = Vector2(150, 4)
	v.size = Vector2(116, 18)
	row.add_child(v)
	var bar := SbValueBar.new(Sb.c("hp"), Vector2(206, 10))
	bar.position = Vector2(60, 32)
	bar.set_fraction(float(hp) / float(mx))
	row.add_child(bar)
	return row


static var _state_cache: BattleState = null


## The party as a battle derives it (level, equipment, current HP), once per refresh.
static func _state() -> BattleState:
	if _state_cache == null:
		_state_cache = BattleState.for_party(GameState.party)
	return _state_cache


static func clear_cache() -> void:
	_state_cache = null


static func portrait(id: String) -> Texture2D:
	var sp: Dictionary = Data.battle_sprites().get("sprites", {}).get(id, {})
	var pf: String = str(sp.get("portrait", {}).get("file", "res://assets/battle/portraits/%s.png" % id))
	return Paint.portrait(id,load(pf) as Texture2D if ResourceLoader.exists(pf) else null)


## Marks a panel selected; the cursor shows beside it while the nav has focus.
func select(id: String) -> void:
	selected = id
	for k: String in buttons:
		buttons[k].set_selected(k == id)
	_place_cursor()


func set_focused(on: bool) -> void:
	focused = on
	_place_cursor()


func _place_cursor() -> void:
	var b: SbNavButton = buttons.get(selected)
	_cursor.visible = b != null  # the reference keeps it beside the selected item while a panel has focus
	if b != null:
		_cursor.position = Vector2(b.position.x - 22, round(b.position.y + (b.size.y - _cursor.size.y) / 2.0))


func set_badges(profile: bool, map: bool) -> void:
	buttons["profile"].set_badge("levelup" if profile else "")
	buttons["map"].set_badge("quest" if map else "")
