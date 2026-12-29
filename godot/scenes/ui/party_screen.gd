class_name PartyScreen
extends Modal
## Pause → Party: one hero at a time. Header (battle portrait at 4×, name, class, level,
## EXP bar), attributes (rating 1–10 beside the battle value), the Faith block, abilities
## (passives, skills, milestones) and equipment. Everything comes from PartyModel, i.e.
## the battle's own derivation, and is rebuilt whenever GameState changes.
## ← → (keys, d-pad), the shoulder buttons or a click on a tab switch hero; Esc /
## Backspace / B, a right click or a click on the footer go back.

const RECT := Rect2(60, 30, 1800, 1020)
const TAB := Vector2(272, 78)
const TAB_X: float = 600.0
const LEFT: float = 48.0
const RIGHT: float = 900.0
const RIGHT_W: float = 852.0
const PIP: float = 14.0

var hero_ids: PackedStringArray = PackedStringArray()
var index: int = 0
var model: Dictionary = {}
var sheet: Sheet
var _portraits: Dictionary = {}


func _init(start_hero: String = "") -> void:
	super._init(RECT, 0.6, Data.text("party.title"))
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel.fill.a = 0.98  # opaque enough that the pause menu under it does not show through
	for id: String in GameState.party:
		hero_ids.append(id)
	index = maxi(0, hero_ids.find(start_hero))
	for id: String in hero_ids:
		var sp: Dictionary = Data.battle_sprites().get("sprites", {}).get(id, {})
		var pf: String = str(sp.get("portrait", {}).get("file", "res://assets/battle/portraits/%s.png" % id))
		_portraits[id] = Paint.portrait(id, load(pf) if ResourceLoader.exists(pf) else null)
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


func current() -> String:
	return hero_ids[index] if index < hero_ids.size() else ""


## Rebuilds the model of the shown hero (after a level-up, an equipment change, a load).
func refresh() -> void:
	if hero_ids.is_empty():
		return
	model = PartyModel.hero(current())
	sheet.queue_redraw()


func select(i: int) -> void:
	index = posmod(i, hero_ids.size())
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel") or event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("prev_target") or event.is_action_pressed("move_left") or _shoulder(event, JOY_BUTTON_LEFT_SHOULDER):
		get_viewport().set_input_as_handled()
		select(index - 1)
	elif event.is_action_pressed("next_target") or event.is_action_pressed("move_right") or _shoulder(event, JOY_BUTTON_RIGHT_SHOULDER):
		get_viewport().set_input_as_handled()
		select(index + 1)


static func _shoulder(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == button


func tab_rect(i: int) -> Rect2:
	return Rect2(Vector2(TAB_X + i * (TAB.x + 8), 26), TAB)


func footer_rect() -> Rect2:
	return Rect2(RECT.size.x / 2 - 260, RECT.size.y - 62, 520, 50)


## A click (panel coordinates): a tab selects its hero, the footer goes back.
func click(p: Vector2, right: bool = false) -> void:
	if right or footer_rect().has_point(p):
		close()
		return
	for i: int in hero_ids.size():
		if tab_rect(i).has_point(p):
			select(i)
			return


# --- drawing -------------------------------------------------------------------------

class Sheet:
	extends Control
	var screen: PartyScreen

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			var b := event as InputEventMouseButton
			if b.button_index == MOUSE_BUTTON_LEFT or b.button_index == MOUSE_BUTTON_RIGHT:
				accept_event()
				screen.click(b.position, b.button_index == MOUSE_BUTTON_RIGHT)

	func _draw() -> void:
		screen.draw_sheet(self)


func draw_sheet(ci: CanvasItem) -> void:
	if model.is_empty():
		return
	_draw_tabs(ci)
	_draw_header(ci)
	var y: float = _draw_attributes(ci, 372.0)
	_draw_faith(ci, y + 34.0)
	var ry: float = _draw_abilities(ci, 160.0)
	_draw_equipment(ci, ry + 22.0)
	var hint: String = Data.text("party.hint")
	var fr: Font = Palette.regular()
	var w: float = fr.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	ci.draw_string(fr, Vector2((RECT.size.x - w) / 2.0, RECT.size.y - 28), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.c("footer"))


func _draw_tabs(ci: CanvasItem) -> void:
	var fr: Font = Palette.regular()
	for i: int in hero_ids.size():
		var r: Rect2 = tab_rect(i)
		var on: bool = i == index
		ci.draw_rect(r, Color(0, 0, 0, 0.35) if not on else Color(0.2, 0.16, 0.08, 0.6))
		ci.draw_rect(r.grow(-1.5), Palette.c("gold") if on else Palette.c("panel_border"), false, 3.0)
		var tex: Texture2D = _portraits.get(hero_ids[i])
		if tex != null:
			ci.draw_texture_rect(tex, Rect2(r.position + Vector2(14, 15), Vector2(48, 48)), false, Color.WHITE if on else Color(0.6, 0.6, 0.6))
		var name: String = str(Data.hero(hero_ids[i]).get("name", hero_ids[i])).replace("Father ", "")
		ci.draw_string(fr, r.position + Vector2(76, 36), name, HORIZONTAL_ALIGNMENT_LEFT, TAB.x - 84, 26,
			Palette.c("ivory") if on else Palette.c("muted"))
		var lv: String = "Lv %d" % int(GameState.party[hero_ids[i]].get("level", 1))
		ci.draw_string(fr, r.position + Vector2(76, 64), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.c("dim"))


func _draw_header(ci: CanvasItem) -> void:
	var frame := Rect2(LEFT, 128, 108, 108)
	ci.draw_rect(frame, Palette.c("dark_gold"))
	ci.draw_rect(frame.grow(-3), Color("#0A0908"))
	var tex: Texture2D = _portraits.get(current())
	if tex != null:
		ci.draw_texture_rect(tex, Rect2(frame.position + Vector2(6, 6), Vector2(96, 96)), false)
	ci.draw_string(Palette.display(), Vector2(LEFT + 132, 182), str(model["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 60, Palette.c("ivory"))
	ci.draw_string(Palette.regular(), Vector2(LEFT + 134, 226), Data.text("party.class_level") % [model["class"], model["level"]],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Palette.c("light_gold"))
	var exp_text: String = Data.text("party.exp") % [model["xp"], model["next"]] if not model["at_max"] else Data.text("party.exp_max")
	ci.draw_string(Palette.regular(), Vector2(LEFT, 282), exp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.c("text"))
	var bar := Rect2(LEFT, 296, 772, 18)
	ci.draw_rect(bar, Color("#1A1612"))
	ci.draw_rect(Rect2(bar.position, Vector2(floorf(bar.size.x * float(model["xp_fraction"])), bar.size.y)), Palette.c("gold"))
	ci.draw_rect(bar.grow(1), Palette.c("panel_border"), false, 2.0)
	if model["at_max"]:
		var fb: Font = Palette.bold()
		var t: String = Data.text("party.max")
		var w: float = fb.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		ci.draw_string(fb, Vector2(bar.get_center().x - w / 2, bar.end.y - 2), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#1A1208"))


func _heading(ci: CanvasItem, x: float, y: float, text: String) -> void:
	ci.draw_string(Palette.bold(), Vector2(x, y), text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.c("gold"))


## The attributes table; returns the baseline of its last row.
func _draw_attributes(ci: CanvasItem, y: float) -> float:
	var fr: Font = Palette.regular()
	_heading(ci, LEFT, y, Data.text("party.attributes"))
	y += 38.0
	ci.draw_string(fr, Vector2(LEFT, y), Data.text("party.col.attribute"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.c("dim"))
	ci.draw_string(fr, Vector2(LEFT + 230, y), Data.text("party.col.rating"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.c("dim"))
	ci.draw_string(fr, Vector2(LEFT + 500, y), Data.text("party.col.value"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.c("dim"))
	for row: Dictionary in model["rows"]:
		y += 44.0
		ci.draw_string(fr, Vector2(LEFT, y), Data.text("party.attr." + str(row["attr"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Palette.c("text"))
		var rating: int = int(row["rating"])
		for i: int in 10:
			var pr := Rect2(LEFT + 230 + i * (PIP + 4), y - 18, PIP, PIP)
			ci.draw_rect(pr, Palette.c("gold") if i < rating else Color("#2A241C"))
		ci.draw_string(fr, Vector2(LEFT + 230 + 10 * (PIP + 4) + 10, y), str(rating), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.c("light_gold"))
		ci.draw_string(fr, Vector2(LEFT + 500, y), str(row["value"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Palette.c("ivory"))
	return y


func _draw_faith(ci: CanvasItem, y: float) -> void:
	var fr: Font = Palette.regular()
	var fb: Dictionary = model["faith_block"]
	_heading(ci, LEFT, y + 30, Data.text("party.faith"))
	y += 70.0
	ci.draw_string(fr, Vector2(LEFT, y), Data.text("party.faith.line") % [fb["base"], fb["effective"], fb["tier"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.c("ivory"))
	y += 34.0
	ci.draw_string(fr, Vector2(LEFT, y), Data.text("party.faith.resist") % String.num(snappedf(float(fb["magic_resist"]) * 100.0, 0.1)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.c("text"))
	for p: Dictionary in fb["parts"]:
		y += 30.0
		var n: int = int(p["amount"])
		ci.draw_string(fr, Vector2(LEFT + 12, y), "%+d" % n if p["source"] != "base" else str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
			Palette.c("light_gold") if n >= 0 else Palette.c("ember_red"))
		ci.draw_string(fr, Vector2(LEFT + 70, y), str(p["label"]), HORIZONTAL_ALIGNMENT_LEFT, 700, 24, Palette.c("muted"))
	y += 36.0
	var pen: String = "%+d" % int(fb["band_penalty"]) if int(fb["band_penalty"]) != 0 else "0"
	ci.draw_string(fr, Vector2(LEFT, y), Data.text("party.corruption") % [fb["corruption"], fb["band"], pen], HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
		Palette.c("text") if int(fb["corruption"]) < 25 else Palette.c("ember_red"))


## Wrapped text; returns the y below it.
func _para(ci: CanvasItem, x: float, y: float, w: float, text: String, size_px: int, col: Color) -> float:
	var fr: Font = Palette.regular()
	ci.draw_multiline_string(fr, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, w, size_px, -1, col)
	return y + fr.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, size_px).y


func _draw_abilities(ci: CanvasItem, y: float) -> float:
	var fr: Font = Palette.regular()
	_heading(ci, RIGHT, y, Data.text("party.abilities"))
	y += 40.0
	ci.draw_string(fr, Vector2(RIGHT, y), Data.text("party.passives"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.c("dim"))
	y += 8.0
	for p: Dictionary in model["passives"]:
		var line: String = ("%s — %s" % [p["name"], p["text"]]) if not str(p["name"]).is_empty() else str(p["text"])
		y = _para(ci, RIGHT, y + 22, RIGHT_W, line, 23, Palette.c("text")) - 14
	y += 34.0
	ci.draw_string(fr, Vector2(RIGHT, y), Data.text("party.skills"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.c("dim"))
	for sk: Dictionary in model["skills"]:
		y += 30.0
		var bits: Array[String] = []
		if not str(sk["cost"]).is_empty():
			bits.append(str(sk["cost"]))
		if float(sk["power"]) > 0.0:
			bits.append(Data.text("party.skill.power") % PartyModel._num(sk["power"]))
		if sk["locked"]:
			bits.append(Data.text("party.skill.locked"))
		var col: Color = Palette.c("disabled") if sk["locked"] else Palette.c("ivory")
		ci.draw_string(fr, Vector2(RIGHT, y), str(sk["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col)
		ci.draw_string(fr, Vector2(RIGHT + 330, y), "  ·  ".join(bits), HORIZONTAL_ALIGNMENT_LEFT, RIGHT_W - 330, 22, Palette.c("muted") if not sk["locked"] else col)
	y += 42.0
	ci.draw_string(fr, Vector2(RIGHT, y), Data.text("party.milestones"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.c("dim"))
	for ms: Dictionary in model["milestones"]:
		y += 30.0
		var got: bool = ms["granted"]
		var col: Color = Palette.c("light_gold") if got else Palette.c("muted")
		ci.draw_string(fr, Vector2(RIGHT, y), ("✓ " if got else "   ") + "Lv %d" % int(ms["level"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col)
		var what: String = ", ".join(ms["lines"]) if not ms["lines"].is_empty() else "%s — %s" % [Data.text("party.ms.todo"), ms["note"]]
		ci.draw_string(fr, Vector2(RIGHT + 110, y), "%s: %s" % [ms["kind"], what], HORIZONTAL_ALIGNMENT_LEFT, RIGHT_W - 110, 22,
			col if not ms["todo"] else Palette.c("dim"))
	return y


func _draw_equipment(ci: CanvasItem, y: float) -> void:
	var fr: Font = Palette.regular()
	var eq: Dictionary = model["equipment"]
	_heading(ci, RIGHT, y + 30, Data.text("party.equipment"))
	y += 66.0
	if eq["items"].is_empty():
		_para(ci, RIGHT, y, RIGHT_W, Data.text("party.eq.none"), 23, Palette.c("dim"))
		return
	for it: Dictionary in eq["items"]:
		ci.draw_string(fr, Vector2(RIGHT, y), "%s  (%s)" % [it["name"], it["group"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Palette.c("ivory"))
		y += 28.0
		ci.draw_string(fr, Vector2(RIGHT + 24, y), ", ".join(it["bonuses"]), HORIZONTAL_ALIGNMENT_LEFT, RIGHT_W - 24, 22, Palette.c("muted"))
		y += 34.0
	if not eq["changes"].is_empty():
		ci.draw_string(fr, Vector2(RIGHT, y), Data.text("party.eq.effect") % ", ".join(eq["changes"]), HORIZONTAL_ALIGNMENT_LEFT, RIGHT_W, 22, Palette.c("light_gold"))
