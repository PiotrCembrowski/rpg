class_name ItemsScreen
extends Modal
## Pause → Items: the consumables in the pack, grouped (Healing, Protection, Purification),
## each with its icon, name, count and rarity; the selected one's description, effect and
## where it can be used on the right. Confirm on an item usable outside battle picks a hero
## (only heroes it would help can be picked) and uses it with the battle rules' own effects
## (GameState.use_item). Battle-only items (Holy Water, Smelling Salts) say so instead.
## ↑ ↓ choose, Enter / A use, Esc / Backspace / B (or a right click) back.

const RECT := Rect2(60, 30, 1800, 1020)
const LEFT: float = 48.0
const LIST_W: float = 820.0
const LIST_TOP: float = 150.0
const ROW_H: float = 76.0
const HEAD_H: float = 46.0
const RIGHT: float = 940.0
const RIGHT_W: float = 812.0
const HERO_TOP: float = 650.0
const HERO_H: float = 58.0
const RARITY_COLORS: Dictionary[String, Color] = {
	"common": Color("#A89F8E"), "uncommon": Color("#7AB06A"), "rare": Color("#8AA8E0"),
}

var groups: Array[Dictionary] = []
var entries: Array[Dictionary] = []
var selected: int = 0
var mode: String = "list"          # "list" | "hero"
var heroes: Array[Dictionary] = []
var hero_index: int = 0
var message: String = ""
var sheet: Sheet


func _init() -> void:
	super._init(RECT, 0.6, Data.text("items.title"))
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel.fill.a = 0.98
	sheet = Sheet.new()
	sheet.screen = self
	sheet.size = RECT.size
	panel.add_child(sheet)
	refresh()


func _ready() -> void:
	GameState.changed.connect(refresh)


func _exit_tree() -> void:
	if GameState.changed.is_connected(refresh):
		GameState.changed.disconnect(refresh)


## The selected item's id, or "".
func current() -> String:
	return str(entries[selected]["id"]) if selected >= 0 and selected < entries.size() else ""


## Rebuilds the list from the pack, keeping the selected item if it is still there.
func refresh() -> void:
	var keep: String = current()
	groups = ItemsModel.groups(GameState.inventory)
	entries = ItemsModel.flat(groups)
	selected = 0
	for i: int in entries.size():
		if str(entries[i]["id"]) == keep:
			selected = i
	if mode == "hero":
		if current() != keep or current().is_empty():
			mode = "list"
		else:
			_load_heroes()
			if _first_hero() < 0:
				mode = "list"
	sheet.queue_redraw()


func select(i: int) -> void:
	if entries.is_empty():
		return
	selected = clampi(i, 0, entries.size() - 1)
	mode = "list"
	message = ""
	sheet.queue_redraw()


## Confirm on the selected item: open the hero picker, or say why it cannot be used here.
func choose() -> void:
	var id: String = current()
	if id.is_empty():
		return
	var why: String = ItemsModel.blocked_reason(id, GameState.party, GameState.inventory)
	if not why.is_empty():
		message = why
		sheet.queue_redraw()
		return
	Audio.sfx("menu_confirm")
	_load_heroes()
	mode = "hero"
	hero_index = _first_hero()
	message = ""
	sheet.queue_redraw()


## Uses the selected item on hero row i.
func use_on(i: int) -> void:
	if mode != "hero" or i < 0 or i >= heroes.size() or not heroes[i]["on"]:
		return
	var id: String = current()
	var who: String = str(heroes[i]["name"])
	var r: Dictionary = GameState.use_item(id, str(heroes[i]["id"]))
	if r["ok"]:
		Audio.sfx("menu_confirm")
		if r.events.any(func(e: Dictionary) -> bool: return e.t == "heal" and e.amount > 0):
			preload("res://shops/heal_burst.gd").play(sheet,hero_rect(i).get_center(),id)
		message = ItemsModel.result_text(who, r["events"])
	else:
		message = Data.text("items.reason." + str(r["reason"]), Data.text("items.reason.target"))
	refresh()
	if mode == "hero":
		hero_index = hero_index if hero_index < heroes.size() and heroes[hero_index]["on"] else _first_hero()
	sheet.queue_redraw()


func back() -> void:
	if mode == "hero":
		mode = "list"
		sheet.queue_redraw()
	else:
		close()


func _load_heroes() -> void:
	heroes = ItemsModel.hero_rows(current(), GameState.party, GameState.inventory)


func _first_hero() -> int:
	for i: int in heroes.size():
		if heroes[i]["on"]:
			return i
	return -1


func _move(d: int) -> void:
	if mode == "hero":
		var on: Array[bool] = []
		for h: Dictionary in heroes:
			on.append(bool(h["on"]))
		var i: int = MenuNav.step(hero_index, d, on)
		if i >= 0 and i != hero_index:
			hero_index = i
			Audio.sfx("menu_move")
	elif not entries.is_empty():
		var j: int = posmod(selected + d, entries.size())
		if j != selected:
			selected = j
			message = ""
			Audio.sfx("menu_move")
	sheet.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var handled: bool = true
	if event.is_action_pressed("cancel") or event.is_action_pressed("menu"):
		back()
	elif event.is_action_pressed("move_up", true):
		_move(-1)
	elif event.is_action_pressed("move_down", true):
		_move(1)
	elif mode == "hero" and (event.is_action_pressed("move_left", true) or event.is_action_pressed("prev_target", true)):
		_move(-1)
	elif mode == "hero" and (event.is_action_pressed("move_right", true) or event.is_action_pressed("next_target", true)):
		_move(1)
	elif event.is_action_pressed("confirm"):
		if mode == "hero":
			use_on(hero_index)
		else:
			choose()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


# --- layout (panel coordinates) -------------------------------------------------------

## The list rows' rects, in entries order.
func row_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if entries.size() > 8:
		var first := clampi(selected-4,0,entries.size()-8)
		for index: int in entries.size():
			out.append(Rect2(LEFT,LIST_TOP+HEAD_H+(index-first)*ROW_H,LIST_W,ROW_H-8) if index >= first and index < first+8 else Rect2())
		return out
	var y: float = LIST_TOP
	for g: Dictionary in groups:
		y += HEAD_H
		for _e: Dictionary in g["items"]:
			out.append(Rect2(LEFT, y, LIST_W, ROW_H - 8))
			y += ROW_H
		y += 10.0
	return out


func hero_rect(i: int) -> Rect2:
	return Rect2(RIGHT, HERO_TOP + 44 + i * HERO_H, RIGHT_W, HERO_H - 6)


func footer_rect() -> Rect2:
	return Rect2(RECT.size.x / 2 - 300, RECT.size.y - 62, 600, 50)


## A click: a list row selects (a second click uses), a hero row uses, the footer or a
## right click goes back.
func click(p: Vector2, right: bool = false) -> void:
	if right or footer_rect().has_point(p):
		back()
		return
	if mode == "hero":
		for i: int in heroes.size():
			if hero_rect(i).has_point(p):
				use_on(i)
				return
	var rects: Array[Rect2] = row_rects()
	for i: int in rects.size():
		if rects[i].has_point(p):
			if i == selected and mode == "list":
				choose()
			else:
				select(i)
			return


# --- drawing -------------------------------------------------------------------------

class Sheet:
	extends Control
	var screen: ItemsScreen

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			var b := event as InputEventMouseButton
			if b.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				screen._move(-1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
				accept_event()
			if b.button_index == MOUSE_BUTTON_LEFT or b.button_index == MOUSE_BUTTON_RIGHT:
				accept_event()
				screen.click(b.position, b.button_index == MOUSE_BUTTON_RIGHT)

	func _draw() -> void:
		screen.draw_sheet(self)


func draw_sheet(ci: CanvasItem) -> void:
	var fr: Font = Palette.regular()
	if entries.is_empty():
		ci.draw_string(fr, Vector2(LEFT, LIST_TOP + 40), Data.text("items.empty"), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Palette.c("dim"))
	else:
		_draw_list(ci)
		_draw_detail(ci, entries[selected])
	if not message.is_empty():
		ci.draw_string(fr, Vector2(RIGHT, RECT.size.y - 96), message, HORIZONTAL_ALIGNMENT_LEFT, RIGHT_W, 26, Palette.c("light_gold"))
	var hint: String = Data.text("items.hint_hero" if mode == "hero" else "items.hint")
	var w: float = fr.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	ci.draw_string(fr, Vector2((RECT.size.x - w) / 2.0, RECT.size.y - 28), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.c("footer"))


func _heading(ci: CanvasItem, x: float, y: float, text: String) -> void:
	ci.draw_string(Palette.bold(), Vector2(x, y), text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.c("gold"))


func _icon(ci: CanvasItem, path: String, r: Rect2, dim: bool = false) -> void:
	var tex := Paint.icon(path, ItemBook.icon(ItemBook.from_data().def(path)))
	if tex != null:
		ci.draw_texture_rect(tex, r, false, Color(1, 1, 1, 0.45) if dim else Color.WHITE)


func _draw_list(ci: CanvasItem) -> void:
	var fr: Font = Palette.regular()
	var rects: Array[Rect2] = row_rects()
	var y: float = LIST_TOP
	var i: int = 0
	for g: Dictionary in groups:
		if entries.size() > 8 and i == 0:
			_heading(ci,LEFT,y+30,"Medicines   ·   %d / %d   ·   Scroll to browse" % [selected+1,entries.size()])
		elif entries.size() <= 8:
			_heading(ci, LEFT, y + 30, str(g["label"]))
		if entries.size() <= 8:
			ci.draw_rect(Rect2(LEFT, y + 38, LIST_W, 1), Palette.c("panel_border"))
		y += HEAD_H
		for e: Dictionary in g["items"]:
			var r: Rect2 = rects[i]
			if not r.has_area():
				i += 1
				continue
			var on: bool = i == selected
			if on:
				ci.draw_rect(r, Color(0.2, 0.16, 0.08, 0.6) if mode == "list" else Color(0.12, 0.1, 0.06, 0.5))
				ci.draw_rect(r.grow(-1.5), Palette.c("gold") if mode == "list" else Palette.c("dark_gold"), false, 3.0)
			# 16×16 at 3×
			_icon(ci, str(e["id"]), Rect2(r.position + Vector2(10, (r.size.y - 48) / 2), Vector2(48, 48)))
			ci.draw_string(fr, r.position + Vector2(76, 32), str(e["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 28,
					Palette.c("ivory") if on else Palette.c("text"))
			ci.draw_string(fr, r.position + Vector2(76, 58), str(e["rarity_label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
					RARITY_COLORS.get(str(e["rarity"]), Palette.c("dim")))
			ci.draw_string(fr, r.position + Vector2(0, 42), Data.text("items.count") % int(e["count"]),
					HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 20, 28, Palette.c("light_gold"))
			y += ROW_H
			i += 1
		y += 10.0


func _draw_detail(ci: CanvasItem, e: Dictionary) -> void:
	var fr: Font = Palette.regular()
	var frame := Rect2(RIGHT, LIST_TOP + 4, 112, 112)
	ci.draw_rect(frame, Palette.c("dark_gold"))
	ci.draw_rect(frame.grow(-3), Color("#0A0908"))
	_icon(ci, str(e["id"]), Rect2(frame.position + Vector2(8, 8), Vector2(96, 96)))  # 6×
	var title_font := Palette.display()
	var title_size := 48
	while title_size > 26 and title_font.get_string_size(e.name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > RIGHT_W - 136:
		title_size -= 2
	ci.draw_string(title_font, Vector2(RIGHT + 136, LIST_TOP + 58), e.name, HORIZONTAL_ALIGNMENT_LEFT,
			RIGHT_W - 136, title_size, Palette.c("ivory"))
	var sub: String = "%s · %s" % [e["rarity_label"], Data.text("item.category." + str(e["category"]))]
	ci.draw_string(fr, Vector2(RIGHT + 138, LIST_TOP + 100), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
			RARITY_COLORS.get(str(e["rarity"]), Palette.c("dim")))
	var y: float = LIST_TOP + 166
	for line: String in DialogueLayout.wrap(str(e["description"]), fr, 26, RIGHT_W):
		ci.draw_string(fr, Vector2(RIGHT, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.c("text"))
		y += 34.0
	y += 20.0
	_heading(ci, RIGHT, y, Data.text("items.effect"))
	y += 38.0
	for line: String in DialogueLayout.wrap(str(e["effect"]), fr, 26, RIGHT_W):
		ci.draw_string(fr, Vector2(RIGHT, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.c("light_gold"))
		y += 34.0
	y += 8.0
	var where: String = Data.text("items.where.anywhere" if e["outside"] and e["in_combat"] else
			("items.where.combat" if e["in_combat"] else "items.where.outside"))
	ci.draw_string(fr, Vector2(RIGHT, y), where, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.c("dim"))
	y += 34.0
	ci.draw_string(fr, Vector2(RIGHT, y), Data.text("items.in_pack") % [int(e["count"]), int(e["max"])],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.c("dim"))
	if mode == "hero":
		_draw_heroes(ci)


func _draw_heroes(ci: CanvasItem) -> void:
	var fr: Font = Palette.regular()
	_heading(ci, RIGHT, HERO_TOP + 26, Data.text("items.use_on"))
	var show_corruption: bool = ItemBook.from_data().def(current()).has("corruptionReduction")
	for i: int in heroes.size():
		var h: Dictionary = heroes[i]
		var r: Rect2 = hero_rect(i)
		var on: bool = h["on"]
		if i == hero_index and on:
			ci.draw_rect(r, Color(0.2, 0.16, 0.08, 0.6))
			ci.draw_rect(r.grow(-1.5), Palette.c("gold"), false, 3.0)
		var col: Color = Palette.c("ivory") if on else Palette.c("disabled")
		ci.draw_string(fr, r.position + Vector2(18, 37), str(h["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, col)
		var stat: String = Data.text("items.hero_hp") % [int(h["hp"]), int(h["max_hp"])]
		if show_corruption:
			stat = Data.text("items.hero_corruption") % int(h["corruption"])
		ci.draw_string(fr, r.position + Vector2(0, 37), stat, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 18, 24,
				Palette.c("light_gold") if on else Palette.c("disabled"))
