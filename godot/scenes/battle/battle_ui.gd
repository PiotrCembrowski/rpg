class_name BattleUI
extends Control
## The battle interface at 1920×1080 design units (5_battle.md §6): turn-order bar, log
## line, command menu beside the active hero, target brackets, party cards, damage numbers
## and the skill banner. Text stays crisp because it is drawn in the UI layer, not the stage.

signal command_chosen(cmd: Dictionary)
signal confirmed

const PANEL_TOP := Color("#1a2123ee")
const PANEL_BOTTOM := Color("#0b0e11f6")
const BORDER := Color("#796441")
const GOLD := Color("#C9A961")
const LIGHT_GOLD := Color("#E8D49A")
const DARK_GOLD := Color("#8E6F34")
const ENEMY_RED := Color("#B5473A")
const IVORY := Color("#ECE4D3")
const TEXT := Color("#C8BFAE")
const DIM := Color("#8C8780")
const LABEL := Color("#A89F8E")
const HP_GREEN := Color("#79b29b")
const HP_RED := Color("#C8463A")
const NUM_WEAK := Color("#F0A050")
const NUM_RESIST := Color("#8C8780")
const OUTLINE := Color("#08080F")
const RES_COLORS: Dictionary[String, Color] = {
	"resolve": Color("#C9A961"), "focus": Color("#7AB06A"), "devotion": Color("#E8D9AE"), "guard": Color("#9AA6B8"),
}

## Timed statuses, shown as chips over the party cards (Holy Water: battle-long, no count).
const TIMED_STATUSES: Array[String] = ["holy_water", "divine_protection", "burning", "poison", "dominated", "grasped", "ensnared", "dirge", "dazzled", "shaken", "bleeding", "aimed"]
const STATUS_COLORS: Dictionary[String, Color] = {
	"holy_water": Color("#A8D0FF"), "divine_protection": Color("#E8D9AE"), "burning": Color("#F0A050"),
	"poison": Color("#7AB06A"), "dominated": Color("#B5473A"),
	"grasped": Color("#6A8A88"), "ensnared": Color("#8A7A5A"), "dirge": Color("#7A5A8A"), "dazzled": Color("#F2B65A"),
	"shaken": Color("#B8A878"), "bleeding": Color("#B5473A"), "aimed": Color("#E04A3A"),
}
## Icons in the corner of a turn-bar portrait (holds, curses, wind-ups, marks).
const PORTRAIT_STATUSES: Array[String] = ["grasped", "ensnared", "dirge", "fleeing", "dazzled", "winding", "aimed",
	"shaken", "bleeding", "another_round"]
var battle: Node          # BattlePlace
var state: BattleState
var stage: PixelStage
var turn_bar: TurnBar
var log_line: RichTextLabel
var menu: CommandMenu
var cursor: TargetCursor
var cards: Array[PartyCard] = []
var banner: SkillBanner
var portraits: Dictionary[String, Texture2D] = {}
var mercy_box: MercyBox = null
## The HP each combatant shows (changes at the impact, not when the rules resolve).
var shown_hp: Dictionary[String, int] = {}
var shown_res: Dictionary[String, int] = {}

# Command flow
var _hero: Combatant = null
var _mode: String = ""          # "", "menu", "sub", "target", "wait"
var _rows: Array[Dictionary] = []
var _sub_rows: Array[Dictionary] = []
var _pending: Dictionary = {}
var _targets: Array[Combatant] = []
var _target_i: int = 0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func font_r() -> Font:
	return Palette.regular()


static func font_b() -> Font:
	return Palette.bold()


static func spaced(base: Font, spacing: float) -> Font:
	var f := FontVariation.new()
	f.base_font = base
	f.spacing_glyph = int(round(spacing))
	return f


static func panel(ci: CanvasItem, r: Rect2, border: Color = BORDER, width: float = 2.0) -> void:
	# A vertical gradient as two triangles of colour.
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	ci.draw_polygon(pts, PackedColorArray([PANEL_TOP, PANEL_TOP, PANEL_BOTTOM, PANEL_BOTTOM]))
	ci.draw_rect(r.grow(-width / 2.0), border, false, width)


func build(b: Node, s: BattleState, ps: PixelStage) -> void:
	battle = b
	state = s
	stage = ps
	for c: Combatant in s.combatants:
		shown_hp[c.id] = c.hp
		shown_res[c.id] = c.res
		var sp: Dictionary = Data.battle_sprites().get("sprites", {}).get(c.def_id, {})
		var pf: String = str(sp.get("portrait", {}).get("file", ""))
		if not pf.is_empty():
			portraits[c.id] = Paint.portrait(c.def_id, load(pf))
	turn_bar = TurnBar.new()
	turn_bar.ui = self
	add_child(turn_bar)
	log_line = RichTextLabel.new()
	log_line.bbcode_enabled = true
	log_line.fit_content = true
	log_line.scroll_active = false
	log_line.autowrap_mode = TextServer.AUTOWRAP_OFF
	log_line.position = Vector2(40, 142)
	log_line.size = Vector2(1400, 34)
	log_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_line.add_theme_font_override("normal_font", font_r())
	log_line.add_theme_font_override("bold_font", font_b())
	log_line.add_theme_font_size_override("normal_font_size", 20)
	log_line.add_theme_font_size_override("bold_font_size", 20)
	log_line.add_theme_color_override("default_color", TEXT)
	log_line.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	log_line.add_theme_constant_override("shadow_offset_x", 2)
	log_line.add_theme_constant_override("shadow_offset_y", 2)
	add_child(log_line)
	var heroes: Array[Combatant] = s.heroes()
	var n: int = heroes.size()
	var w: float = (1920.0 - 72.0 - 18.0 * (n - 1)) / maxf(1.0, n)
	for i: int in n:
		var card := PartyCard.new()
		card.ui = self
		card.hero = heroes[i]
		card.position = Vector2(36.0 + i * (w + 18.0), 1080.0 - 26.0 - PartyCard.H)
		card.size = Vector2(w, PartyCard.H)
		card.base_y = card.position.y
		add_child(card)
		cards.append(card)
	cursor = TargetCursor.new()
	cursor.ui = self
	cursor.visible = false
	add_child(cursor)
	menu = CommandMenu.new()
	menu.ui = self
	menu.visible = false
	add_child(menu)
	banner = SkillBanner.new()
	banner.visible = false
	add_child(banner)


func _process(delta: float) -> void:
	for c: PartyCard in cards:
		c.tick(delta)
	if turn_bar != null:
		turn_bar.tick(delta)
	if cursor != null and cursor.visible:
		cursor.tick(delta)


func say(bbcode: String) -> void:
	log_line.text = bbcode


static func gold(t: String) -> String:
	return "[color=#E8D49A][b]%s[/b][/color]" % t


func set_active(c: Combatant) -> void:
	for card: PartyCard in cards:
		card.set_active(card.hero == c)


func show_turns(list: Array[Combatant], slide: bool) -> void:
	turn_bar.set_list(list, slide)


## Called when an event lands: HP, resources and numbers.
func on_hp(id: String, hp: int) -> void:
	shown_hp[id] = hp
	var c := state.get_c(id)
	if c and c.is_hero():
		var actor: BattleActor = battle.stage_node.actors[id]
		actor.reaction.wounded = hp>0 and hp*4<c.max_hp
	for card: PartyCard in cards:
		if card.hero.id == id:
			card.hp_to(hp)


func on_res(id: String, v: int) -> void:
	shown_res[id] = v
	for card: PartyCard in cards:
		if card.hero.id == id:
			card.queue_redraw()


func refresh_cards() -> void:
	for card: PartyCard in cards:
		card.queue_redraw()


# --- damage numbers ----------------------------------------------------------------------

## Anchor combat text above the target. Stagger active labels in screen space.
func number(box: Rect2, value: String, kind: String, tag: String = "") -> void:
	var at: Vector2 = stage.stage_to_ui(Vector2(box.position.x + box.size.x / 2.0, box.position.y))
	var n := DamageNumber.new()
	n.setup(value, kind, tag)
	# Reserve separate lanes for volleys and rapid second strikes.
	var lane := 0
	var anchor := at
	var bounds := n.bounds_at(at)
	for attempt in 9:
		var occupied := false
		for child in get_children():
			if child is DamageNumber and child.t<0.92 and bounds.intersects(child.bounds_at(child.origin)):
				occupied = true
				break
		if not occupied: break
		lane += 1
		at.y -= 116
		if at.y<192:
			at.y = anchor.y
			at.x += 204 if anchor.x<960 else -204
		bounds = n.bounds_at(at)
	n.position = at
	n.origin = at
	n.bend = 1 if lane%2==0 else -1
	add_child(n)


# --- command input -------------------------------------------------------------------------

## Opens the command menu for a hero; command_chosen fires with {skill, targets}.
func open_menu(h: Combatant) -> void:
	_hero = h
	_rows = _root_rows(h)
	_mode = "menu"
	menu.open(h, _rows, 0)
	_place_menu()
	menu.visible = true
	cursor.visible = false


func close_menu() -> void:
	_mode = ""
	menu.visible = false
	cursor.visible = false


func _place_menu() -> void:
	# Leave faces and the space between the two front ranks clear.
	menu.position = Vector2((1920.0 - CommandMenu.W) / 2.0, 98)


func _root_rows(h: Combatant) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var extra: Array[Dictionary] = []
	for sk: Dictionary in h.skills:
		var id: String = str(sk.get("id", ""))
		if id == "attack" or id == "guard":
			continue
		var locked: String = str(sk.get("lockedUntil", ""))
		if not locked.is_empty() and not state.unlocked.has(locked):
			continue
		if not state.skill_shown(sk):
			continue  # Lord's Command: only against townsfolk
		extra.append(sk)
	rows.append(_skill_row(h, state.hero_skill(h, "attack")))
	var cf: Dictionary = state.cut_free_skill(h)
	if not cf.is_empty():
		# Only while an ally is netted (ensnared).
		rows.append({"label": str(cf["name"]), "value": Data.text("battle.free") if cf["free"] else "", "on": true,
				"kind": "skill", "skill": cf, "desc": Data.text("battle.desc.cut_free_free" if cf["free"] else "battle.desc.cut_free")})
	if extra.size() <= 2:
		for sk: Dictionary in extra:
			rows.append(_skill_row(h, sk))
	else:
		rows.append({"label": Data.text("battle.rites"), "value": "", "on": true, "kind": "rites",
				"desc": Data.text("battle.desc.rites")})
	if not state.hero_skill(h, "guard").is_empty():
		rows.append(_skill_row(h, state.hero_skill(h, "guard")))
	var count: int = 0
	for it: Dictionary in state.usable_items():
		count += int(state.inventory.get(it["id"], 0))
	rows.append({"label": Data.text("battle.items"), "value": str(count), "on": count > 0, "kind": "items",
			"desc": Data.text("battle.desc.items")})
	rows.append({"label": Data.text("battle.flee"), "value": "", "on": state.can_flee(), "kind": "flee",
			"desc": Data.text("battle.desc.flee") % roundi(state.flee_chance() * 100.0) if state.can_flee() else Data.text("battle.desc.no_flee")})
	return rows


func _skill_row(h: Combatant, sk: Dictionary) -> Dictionary:
	var id: String = str(sk.get("id", ""))
	var cost: int = state.skill_cost(sk)
	var value: String = ""
	if cost > 0:
		value = "%d %s" % [cost, Data.text("battle.res." + h.res_id)]
	var desc: String = str(sk.get("desc", Data.text("battle.desc." + id, "")))
	var cu: Dictionary = state.can_use(h, sk)
	# Holy-only skills against the living (the Thief): say why, whether every foe is out of
	# reach (the row is off) or only some are (they are left out of the targets).
	var why: String = str(cu["reason"])
	if why != BattleState.REASON_LIVING and why != BattleState.REASON_NOT_POSSESSED:
		why = ""
		for e: Combatant in state.enemies(true):
			if BattleState.holy_reason(sk, e) == BattleState.REASON_LIVING:
				why = BattleState.REASON_LIVING
	if not why.is_empty():
		desc += " " + Data.text("battle.reason." + why)
	return {"label": str(sk.get("name", id)), "value": value, "on": cu["ok"], "kind": "skill",
			"skill": sk, "desc": desc}


func _rite_rows(h: Combatant) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for sk: Dictionary in h.skills:
		var id: String = str(sk.get("id", ""))
		if id == "attack" or id == "guard":
			continue
		var locked: String = str(sk.get("lockedUntil", ""))
		if not locked.is_empty() and not state.unlocked.has(locked):
			continue
		if not state.skill_shown(sk):
			continue  # Lord's Command: only against townsfolk
		rows.append(_skill_row(h, sk))
	return rows


## The pack: one row per battle-usable consumable held (icon, name, count, effect). An item
## nobody can use now (no one hurt, poisoned or corrupted) is shown greyed out.
func _item_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for it: Dictionary in state.usable_items():
		var sk: Dictionary = it.duplicate()
		sk["id"] = "item:" + str(it["id"])
		var ok: bool = not _targets_for(sk).is_empty()
		var desc: String = ItemBook.effect_text(it)
		if not ok:
			# Holy Water already on every standing hero (as strong or stronger): say so.
			desc += " " + Data.text("items.reason.holy_active" if ItemBook.is_holy(it) and not state.heroes(true).is_empty() else "items.reason.target")
		rows.append({"label": str(it.get("name", it["id"])), "value": str(int(state.inventory.get(it["id"], 0))),
				"on": ok, "kind": "item", "skill": sk, "desc": desc, "icon": Paint.icon(it.id,ItemBook.icon(it))})
	return rows


func _targets_for(sk: Dictionary) -> Array[Combatant]:
	var list: Array[Combatant] = state.valid_targets(_hero, sk)
	list.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		return _feet(a).x < _feet(b).x)
	return list


func _feet(c: Combatant) -> Vector2:
	var a: BattleActor = battle.stage_node.actors.get(c.id)
	return Vector2(a.feet) if a != null else Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if _mode.is_empty() or _mode == "wait":
		if _mode == "wait" and (event.is_action_pressed("confirm") or event.is_action_pressed("cancel")):
			_mode = ""
			get_viewport().set_input_as_handled()
			confirmed.emit()
		return
	var handled: bool = true
	if _mode == "menu" or _mode == "sub":
		if _mode == "menu" and event.is_action_pressed("quick_medicine"):
			_choose_row(menu.rows.find_custom(func(r: Dictionary) -> bool: return r.kind == "items"))
			if _mode == "sub":
				for i: int in menu.rows.size():
					var entry: Dictionary = menu.rows[i]
					if entry.on and entry.skill.id.trim_prefix("item:") in preload("res://shops/quick_belt.gd").DOSES:
						_choose_row(i)
						break
		elif event.is_action_pressed("move_up", true):
			menu.move(-1)
		elif event.is_action_pressed("move_down", true):
			menu.move(1)
		elif event.is_action_pressed("confirm"):
			_choose_row(menu.selected)
		elif event.is_action_pressed("cancel") and _mode == "sub":
			_mode = "menu"
			menu.open(_hero, _rows, menu.parent_index)
		else:
			handled = false
	elif _mode == "target":
		if event.is_action_pressed("move_left", true) or event.is_action_pressed("prev_target", true) or event.is_action_pressed("move_up", true):
			_step_target(-1)
		elif event.is_action_pressed("move_right", true) or event.is_action_pressed("next_target", true) or event.is_action_pressed("move_down", true):
			_step_target(1)
		elif event.is_action_pressed("confirm"):
			_confirm_target()
		elif event.is_action_pressed("cancel"):
			cursor.visible = false
			_mode = "sub" if menu.in_sub else "menu"
			menu.active = true
			menu.queue_redraw()
		else:
			handled = false
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _choose_row(i: int) -> void:
	var rows: Array[Dictionary] = menu.rows
	if i < 0 or i >= rows.size() or not rows[i]["on"]:
		return
	Audio.sfx("menu_confirm")
	var row: Dictionary = rows[i]
	match str(row["kind"]):
		"rites":
			_mode = "sub"
			menu.parent_index = i
			menu.open(_hero, _rite_rows(_hero), 0, true)
		"items":
			_mode = "sub"
			menu.parent_index = i
			menu.open(_hero, _item_rows(), 0, true)
		"flee":
			_emit({"skill": "flee", "targets": []})
		"mercy":
			_emit({"skill": "mercy", "spare": bool(row["spare"]), "targets": []})
		"skill", "item":
			var sk: Dictionary = row["skill"]
			var skill_id: String = str(sk.get("id", ""))
			match str(sk.get("target", "enemy")):
				"self":
					_emit({"skill": skill_id, "targets": [_hero.id]})
				_:
					_pending = {"skill": skill_id, "sk": sk}
					_targets = _targets_for(sk)
					if _targets.is_empty():
						return
					_target_i = 0
					_mode = "target"
					menu.active = false
					menu.queue_redraw()
					cursor.visible = true
					# "all_enemies", "all_unholy", "all_allies" — not "ally", which is one hero.
					var all: bool = str(sk.get("target", "")).begins_with("all_")
					cursor.set_targets(_targets, 0 if not all else -1)


func _step_target(d: int) -> void:
	if cursor.all_mode or _targets.is_empty():
		return
	_target_i = posmod(_target_i + d, _targets.size())
	Audio.sfx("menu_move")
	cursor.set_targets(_targets, _target_i)


func _confirm_target() -> void:
	var ids: Array = []
	if cursor.all_mode:
		for t: Combatant in _targets:
			ids.append(t.id)
	else:
		ids.append(_targets[_target_i].id)
	_emit({"skill": str(_pending["skill"]), "targets": ids})


func _emit(cmd: Dictionary) -> void:
	close_menu()
	command_chosen.emit(cmd)


## Mercy (the Thief begs): his line in a box over the field, and a two-row menu for the hero
## who decides (Aldric while he stands, else the first standing hero). True for "Spare him".
func choose_mercy(chooser: Combatant, foe: Combatant, line: String) -> bool:
	mercy_box = MercyBox.new()
	mercy_box.speaker = foe.name
	mercy_box.line = line
	mercy_box.footer = Data.text("battle.mercy.chooser") % chooser.name
	add_child(mercy_box)
	_hero = chooser
	_rows = [
		{"label": Data.text("battle.mercy.spare"), "value": "", "on": true, "kind": "mercy", "spare": true,
			"desc": Data.text("battle.mercy.spare_desc")},
		{"label": Data.text("battle.mercy.finish"), "value": "", "on": true, "kind": "mercy", "spare": false,
			"desc": Data.text("battle.mercy.finish_desc")},
	]
	_mode = "menu"
	menu.open(chooser, _rows, 0)
	_place_menu()
	menu.visible = true
	cursor.visible = false
	var cmd: Dictionary = await command_chosen
	mercy_box.queue_free()
	mercy_box = null
	return bool(cmd.get("spare", false))


## Waits for confirm or cancel (victory screen).
func wait_confirm() -> void:
	_mode = "wait"
	await confirmed


func selection_desc() -> String:
	if menu.selected < 0 or menu.selected >= menu.rows.size():
		return ""
	return str(menu.rows[menu.selected].get("desc", ""))


# --- widgets -------------------------------------------------------------------------------------

## Turn order: "TURN", the current actor (84×84, gold), a divider, then 56×56 upcoming turns.
class TurnBar:
	extends Control
	var ui: BattleUI
	var list: Array[Combatant] = []
	var slide: float = 0.0
	const X0: float = 36.0
	const Y0: float = 28.0
	const H: float = 104.0
	const CUR: float = 84.0
	const NEXT: float = 56.0
	const GAP: float = 8.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func set_list(l: Array[Combatant], animate: bool) -> void:
		list = l
		slide = 1.0 if animate else 0.0
		queue_redraw()

	func tick(delta: float) -> void:
		if slide > 0.0:
			slide = maxf(0.0, slide - delta / 0.2)
			queue_redraw()

	func _draw() -> void:
		var n_next: int = maxi(0, list.size() - 1)
		var x_cur: float = X0 + 84.0
		var x_next: float = x_cur + CUR + 12.0 + 2.0 + 12.0
		var w: float = x_next + n_next * (NEXT + GAP) - GAP + 14.0 - X0
		BattleUI.panel(self, Rect2(X0, Y0, w, H))
		var lf: Font = BattleUI.spaced(BattleUI.font_b(), 4.0)
		draw_string(lf, Vector2(X0 + 16, Y0 + H / 2.0 + 7), "TURN", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, BattleUI.LABEL)
		if list.is_empty():
			return
		var cy: float = Y0 + (H - CUR) / 2.0
		var r := Rect2(x_cur, cy, CUR, CUR)
		for i: int in 4:
			draw_rect(r.grow(4.0 + i * 3.0), Color(BattleUI.GOLD, 0.10 - i * 0.022), false, 3.0)
		_portrait(list[0], r, 3)
		draw_rect(r.grow(-1.5), BattleUI.GOLD, false, 3.0)
		draw_rect(Rect2(x_cur + CUR + 12.0, Y0 + 14.0, 2.0, H - 28.0), BattleUI.BORDER.lightened(0.2))
		var ny: float = Y0 + (H - NEXT) / 2.0
		var off: float = slide * (NEXT + GAP)
		for i: int in range(1, list.size()):
			var x: float = x_next + (i - 1) * (NEXT + GAP) + off
			var rr := Rect2(x, ny, NEXT, NEXT)
			_portrait(list[i], rr, 2)
			draw_rect(rr.grow(-1.0), BattleUI.DARK_GOLD if list[i].is_hero() else BattleUI.ENEMY_RED, false, 2.0)

	func _portrait(c: Combatant, r: Rect2, scale_i: int) -> void:
		draw_rect(r, Color("#14121A"))
		var tex: Texture2D = ui.portraits.get(c.id)
		if tex != null:
			var s: Vector2 = Vector2(24,24) * scale_i
			draw_texture_rect(tex, Rect2(r.position + (r.size - s) / 2.0, s), false)
		# Hold and curse icons (grasped, ensnared, dirge; the Thief's fleeing and dazzled) in the
		# portrait's lower right corner.
		var k: int = 0
		for st: String in BattleUI.PORTRAIT_STATUSES:
			if c.has_status(st):
				var isz: float = 11.0 * scale_i
				draw_texture_rect(StatusIcons.icon(st), Rect2(r.end.x - isz - 2.0 - k * (isz + 2.0), r.end.y - isz - 2.0, isz, isz), false)
				k += 1


## The command menu: a header (name, subtitle), rows, the highlighted row in a gold gradient
## with a ▶ marker, and a one-line description box under it.
class CommandMenu:
	extends Control
	var ui: BattleUI
	var hero: Combatant
	var rows: Array[Dictionary] = []
	var selected: int = 0
	var active: bool = true
	var in_sub: bool = false
	var parent_index: int = 0
	const W: float = 400.0
	const HEAD: float = 58.0
	const ROW: float = 46.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func open(h: Combatant, r: Array[Dictionary], start: int, sub: bool = false) -> void:
		hero = h
		rows = r
		in_sub = sub
		active = true
		selected = start
		if selected >= rows.size() or not rows[selected]["on"]:
			selected = _first_on()
		size = Vector2(W, HEAD + ROW * mini(11,rows.size()) + 16 + 70)
		queue_redraw()

	func _first_on() -> int:
		for i: int in rows.size():
			if rows[i]["on"]:
				return i
		return 0

	func move(d: int) -> void:
		var on: Array[bool] = []
		for r: Dictionary in rows:
			on.append(bool(r["on"]))
		var i: int = MenuNav.step(selected, d, on)
		if i >= 0 and i != selected:
			selected = i
			Audio.sfx("menu_move")
			queue_redraw()

	func _draw() -> void:
		var body := Rect2(0, 0, W, HEAD + ROW * mini(11,rows.size()) + 12)
		BattleUI.panel(self, body)
		var fb: Font = BattleUI.font_b()
		var fr: Font = BattleUI.font_r()
		draw_string(fb, Vector2(20, 38), hero.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, BattleUI.LIGHT_GOLD)
		var sub: String = Data.text("battle.subtitle." + hero.id, "")
		if in_sub:
			sub = Data.text("battle.back")
		draw_string(fr, Vector2(20, 38), sub, HORIZONTAL_ALIGNMENT_RIGHT, W - 40, 18, BattleUI.DIM)
		draw_rect(Rect2(14, HEAD - 6, W - 28, 1), BattleUI.BORDER.lightened(0.15))
		var first := clampi(selected-5,0,maxi(0,rows.size()-11))
		for i: int in range(first,mini(rows.size(),first+11)):
			var y: float = HEAD + (i-first) * ROW
			var r: Dictionary = rows[i]
			var on: bool = r["on"]
			var col: Color = BattleUI.IVORY if on else Color("#5E5A55")
			if i == selected:
				var rr := Rect2(8, y, W - 16, ROW - 4)
				var c0: Color = BattleUI.LIGHT_GOLD if active else BattleUI.LIGHT_GOLD.darkened(0.45)
				var c1: Color = BattleUI.GOLD if active else BattleUI.GOLD.darkened(0.45)
				draw_polygon(PackedVector2Array([rr.position, Vector2(rr.end.x, rr.position.y), rr.end, Vector2(rr.position.x, rr.end.y)]),
						PackedColorArray([c0, c1, c1, c0]))
				col = Color("#1A140C")
				draw_string(fb, Vector2(18, y + 30), "▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
			var lx: float = 44.0
			var tex: Texture2D = r.get("icon")
			if tex != null:
				draw_texture_rect(tex, Rect2(lx - 2, y + 5, 32, 32), false, Color.WHITE if on else Color(1, 1, 1, 0.4))
				lx += 36.0
			draw_string(fb if i == selected else fr, Vector2(lx, y + 30), str(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)
			if not str(r.get("value", "")).is_empty():
				draw_string(fr, Vector2(44, y + 30), str(r["value"]), HORIZONTAL_ALIGNMENT_RIGHT, W - 70, 18,
						col if i == selected else (BattleUI.DIM if on else Color("#5E5A55")))
		var desc: String = ui.selection_desc()
		if not desc.is_empty():
			var dr := Rect2(0, body.end.y + 10, W, 0)
			var lines: PackedStringArray = DialogueLayout.wrap(desc, fr, 18, W - 32)
			dr.size.y = 20 + 24 * lines.size()
			BattleUI.panel(self, dr)
			for li: int in lines.size():
				draw_string(fr, Vector2(16, dr.position.y + 30 + li * 24), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, BattleUI.TEXT)


## The begging Thief's words: a dialogue box over the field (speaker, line, who decides).
class MercyBox:
	extends Control
	var speaker: String = ""
	var line: String = ""
	var footer: String = ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Right of the turn bar, above the command menu (which opens at y 250).
		position = Vector2(660, 36)
		size = Vector2(1220, 150)

	func _draw() -> void:
		BattleUI.panel(self, Rect2(Vector2.ZERO, size), BattleUI.GOLD, 3.0)
		var fb: Font = BattleUI.font_b()
		var fr: Font = BattleUI.font_r()
		draw_string(fb, Vector2(28, 40), speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, BattleUI.LIGHT_GOLD)
		var lines: PackedStringArray = DialogueLayout.wrap(line, fr, 24, size.x - 56)
		for i: int in lines.size():
			draw_string(fr, Vector2(28, 78 + 30 * i), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, BattleUI.IVORY)
		draw_string(fr, Vector2(28, size.y - 18), footer, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 56, 18, BattleUI.DIM)


## Corner brackets (22×22, 5-unit strokes, 4 units of padding) around the target's
## targetBox, pulsing 2 units every 0.8 s, with its name, weakness chips and HP bar above.
class TargetCursor:
	extends Control
	var ui: BattleUI
	var targets: Array[Combatant] = []
	var index: int = 0
	var all_mode: bool = false
	var t: float = 0.0
	var _from: Rect2
	var _snap: float = 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func set_targets(list: Array[Combatant], i: int) -> void:
		var had: bool = not targets.is_empty() and not all_mode
		if had:
			_from = _rect_of(targets[index])
		targets = list
		all_mode = i < 0
		index = maxi(0, i)
		_snap = 0.0 if had else 1.0
		queue_redraw()

	func tick(delta: float) -> void:
		t += delta
		_snap = minf(1.0, _snap + delta / 0.1)
		queue_redraw()

	func _rect_of(c: Combatant) -> Rect2:
		var a: BattleActor = ui.battle.stage_node.actors.get(c.id)
		var box: Rect2 = a.target_box()
		var p0: Vector2 = ui.stage.stage_to_ui(box.position)
		var p1: Vector2 = ui.stage.stage_to_ui(box.end)
		return Rect2(p0, p1 - p0).grow(4.0)

	func _draw() -> void:
		var pulse: float = 2.0 if fposmod(t, 0.8) < 0.4 else 0.0
		var list: Array[Combatant] = []
		if all_mode:
			list = targets
		elif not targets.is_empty():
			list.append(targets[index])
		for c: Combatant in list:
			var r: Rect2 = _rect_of(c)
			if not all_mode and _snap < 1.0:
				r = Rect2(_from.position.lerp(r.position, _snap), _from.size.lerp(r.size, _snap))
			r = r.grow(-pulse)
			_brackets(r)
			_info(c, r)

	func _brackets(r: Rect2) -> void:
		var L: float = 22.0
		var s: float = 5.0
		var c: Color = BattleUI.LIGHT_GOLD
		for corner: Vector2 in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
			var sx: float = 1.0 if corner.x == r.position.x else -1.0
			var sy: float = 1.0 if corner.y == r.position.y else -1.0
			var o: Vector2 = corner
			draw_rect(Rect2(o.x if sx > 0 else o.x - L, o.y if sy > 0 else o.y - s, L, s), c)
			draw_rect(Rect2(o.x if sx > 0 else o.x - s, o.y if sy > 0 else o.y - L, s, L), c)

	func _info(c: Combatant, r: Rect2) -> void:
		var fb: Font = BattleUI.font_b()
		var cx: float = r.position.x + r.size.x / 2.0
		var y: float = r.position.y - 18.0
		# HP bar 180×10
		var bar := Rect2(cx - 90.0, y - 10.0, 180.0, 10.0)
		draw_rect(bar.grow(2.0), BattleUI.OUTLINE)
		draw_rect(bar, Color("#2A1414"))
		var hp: int = int(ui.shown_hp.get(c.id, c.hp))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(float(hp) / c.max_hp, 0.0, 1.0), bar.size.y)),
				BattleUI.HP_RED if not c.is_hero() else BattleUI.HP_GREEN)
		y = bar.position.y - 10.0
		# Chips: WEAK · HOLY, RESIST · PIERCE
		var chips: Array[Array] = []
		if not c.is_hero():
			for w: Variant in c.weak:
				chips.append(["WEAK · " + str(w).to_upper(), BattleUI.DARK_GOLD, Color("#1A140C")])
			for w: Variant in c.resist:
				chips.append(["RESIST · " + str(w).to_upper(), Color("#3A3640"), BattleUI.TEXT])
		if not chips.is_empty():
			var cf: Font = BattleUI.spaced(fb, 1.0)
			var widths: Array[float] = []
			var total: float = 0.0
			for ch: Array in chips:
				var cw: float = cf.get_string_size(ch[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16.0
				widths.append(cw)
				total += cw + 6.0
			var x: float = cx - (total - 6.0) / 2.0
			for i: int in chips.size():
				var cr := Rect2(x, y - 24.0, widths[i], 22.0)
				draw_rect(cr, chips[i][1])
				draw_string(cf, Vector2(x + 8.0, y - 8.0), chips[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, chips[i][2])
				x += widths[i] + 6.0
			y -= 30.0
		var nw: float = fb.get_string_size(c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		for d: Vector2 in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
			draw_string(fb, Vector2(cx - nw / 2.0, y - 4.0) + d, c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, BattleUI.OUTLINE)
		draw_string(fb, Vector2(cx - nw / 2.0, y - 4.0), c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, BattleUI.IVORY)


## A party card: 78×78 portrait, name and "Faith N", HP bar with a draining "lost"
## segment, and the resource pips. The active hero's card lifts 14 units.
class PartyCard:
	extends Control
	const H: float = 118.0
	var ui: BattleUI
	var hero: Combatant
	var base_y: float = 0.0
	var active: bool = false
	var lift: float = 0.0
	var hp_shown: float = -1.0
	var hp_from: float = 0.0
	var hp_to_v: float = 0.0
	var hp_t: float = 1.0
	var lost: float = 0.0
	var lost_delay: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_active(on: bool) -> void:
		active = on
		queue_redraw()

	func hp_to(v: int) -> void:
		if hp_shown < 0.0:
			hp_shown = v
		lost = maxf(lost, hp_shown) if v < hp_shown else 0.0
		hp_from = hp_shown
		hp_to_v = v
		hp_t = 0.0
		lost_delay = 0.3
		queue_redraw()

	func tick(delta: float) -> void:
		var want: float = 14.0 if active else 0.0
		if lift != want:
			lift = move_toward(lift, want, delta * 14.0 / 0.15)
			position.y = base_y - lift
			queue_redraw()
		if hp_t < 1.0:
			hp_t = minf(1.0, hp_t + delta / 0.4)
			hp_shown = lerpf(hp_from, hp_to_v, Timeline.ease_out_quad(hp_t))
			queue_redraw()
		if lost > 0.0:
			if lost_delay > 0.0:
				lost_delay -= delta
			else:
				lost = move_toward(lost, hp_shown, delta * hero.max_hp * 1.2)
				if lost <= hp_shown + 0.01:
					lost = 0.0
			queue_redraw()

	func _draw() -> void:
		if hp_shown < 0.0:
			hp_shown = ui.shown_hp.get(hero.id, hero.hp)
		var r := Rect2(Vector2.ZERO, size)
		if active:
			for i: int in 3:
				draw_rect(r.grow(3.0 + i * 3.0), Color(BattleUI.GOLD, 0.12 - i * 0.035), false, 3.0)
		BattleUI.panel(self, r, BattleUI.GOLD if active else BattleUI.BORDER, 3.0 if active else 2.0)
		_effect_chips()
		var pr := Rect2(18, (H - 78.0) / 2.0, 78, 78)
		draw_rect(pr, Color("#14121A"))
		var tex: Texture2D = ui.portraits.get(hero.id)
		if tex != null:
			var s: Vector2 = Vector2(24,24) * 3
			var col := Color(1, 1, 1, 1) if hero.alive() or ui.shown_hp.get(hero.id, 1) > 0 else Color(0.45, 0.4, 0.4, 1)
			draw_texture_rect(tex, Rect2(pr.position + (pr.size - s) / 2.0, s), false, col)
		draw_rect(pr.grow(-1.0), BattleUI.GOLD if active else BattleUI.DARK_GOLD, false, 2.0)
		var fb: Font = BattleUI.font_b()
		var fr: Font = BattleUI.font_r()
		var x0: float = 112.0
		var right: float = size.x - 18.0
		draw_string(fb, Vector2(x0, 34), hero.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, BattleUI.LIGHT_GOLD)
		var faith: int = ui.state.current_faith(hero)
		draw_string(fr, Vector2(x0, 34), "%s %d" % [Data.text("battle.faith"), faith], HORIZONTAL_ALIGNMENT_RIGHT, right - x0, 18, BattleUI.LABEL)
		# HP
		var bar := Rect2(x0 + 34, 48, right - x0 - 34 - 92, 12)
		draw_string(fb, Vector2(x0, 60), "HP", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, BattleUI.LABEL)
		draw_rect(bar.grow(2.0), BattleUI.OUTLINE)
		draw_rect(bar, Color("#16201A"))
		if lost > hp_shown:
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(lost / hero.max_hp, 0.0, 1.0), bar.size.y)), Color("#F4F0E6"))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(hp_shown / hero.max_hp, 0.0, 1.0), bar.size.y)), BattleUI.HP_GREEN)
		draw_string(fr, Vector2(bar.end.x + 10, 60), "%d/%d" % [roundi(hp_shown), hero.max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, BattleUI.TEXT)
		# Resource pips
		var rid: String = hero.res_id
		if rid.is_empty():
			return
		var rc: Color = BattleUI.RES_COLORS.get(rid, BattleUI.GOLD)
		draw_string(fb, Vector2(x0, 92), Data.text("battle.res." + rid), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, rc)
		var v: int = int(ui.shown_res.get(hero.id, hero.res))
		var px: float = x0 + 98.0
		var narrow: bool = hero.res_max > 6
		var pw: float = 10.0 if narrow else 22.0
		for i: int in hero.res_max:
			var pr2 := Rect2(px + i * (pw + 6.0), 80, pw, 14)
			draw_rect(pr2.grow(1.0), BattleUI.OUTLINE)
			draw_rect(pr2, rc if i < v else Color(rc, 0.16))

	## Timed effects above the card, left to right: an icon (Holy Water) or the status
	## name, then the turns left (the holder's own turns). Holy Water lasts the battle: no count.
	func _effect_chips() -> void:
		var fb: Font = BattleUI.font_b()
		var x: float = 0.0
		for s: String in BattleUI.TIMED_STATUSES:
			if not hero.has_status(s):
				continue
			var st: Dictionary = hero.statuses[s]
			var tex: Texture2D = null
			var label: String = Data.text("status." + s, s.capitalize())
			if s == ItemBook.HOLY_STATUS:
				var d: Dictionary = ui.state.item_def(str(st.get("item", "")))
				tex = Paint.icon(d.get("id",""),ItemBook.icon(d))
				label = str(d.get("name", label))
			elif StatusIcons.has(s):
				tex = StatusIcons.icon(s)
			# Battle-long effects and holds that end after the next turn show no count.
			var turns: String = "" if st.get("battle", false) or not st.has("turns") else str(int(st.get("turns", 0)))
			var tw: float = fb.get_string_size(turns, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			var lw: float = 32.0 if tex != null else fb.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var chip := Rect2(x, -44.0, 12.0 + lw + (8.0 + tw if not turns.is_empty() else 0.0) + 12.0, 38.0)
			BattleUI.panel(self, chip, BattleUI.STATUS_COLORS.get(s, BattleUI.BORDER), 2.0)
			if tex != null:
				draw_texture_rect(tex, Rect2(chip.position.x + 10, chip.position.y + 3, 32, 32), false)
			else:
				draw_string(fb, Vector2(chip.position.x + 12, chip.position.y + 25), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, BattleUI.TEXT)
			draw_string(fb, Vector2(chip.position.x + 12 + lw + 8, chip.position.y + 26), turns, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, BattleUI.IVORY)
			x = chip.end.x + 8.0


## Heavy Cinzel numerals with a smaller, tracked affinity or critical caption.
class DamageNumber:
	extends Control
	var origin: Vector2
	var bend := 1
	var label: Label
	var tag: Label
	var t: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func setup(value: String, kind: String, tag_text: String) -> void:
		var col := Color("#fff3da")
		match kind:
			"received","blood": col = Color("#ff5466")
			"blocked": col = Color("#c4d2de")
			"poison": col = Color("#acdf61")
			"dark": col = Color("#c098ff")
			"fire": col = Color("#ff9138")
			"ice","water": col = Color("#8dddff")
			"lightning": col = Color("#ded2ff")
			"weak":
				col = BattleUI.NUM_WEAK
			"resist":
				col = BattleUI.NUM_RESIST
			"heal":
				col = Color("#58e6a1")
			"faith":
				col = Color("#9FD0F4")
			"holy":
				col = Color("#ffdf77")
			"critical":
				col = Color("#ffcf72")
		label = _make(value, 56 if kind=="critical" else 44, col, 0.0)
		add_child(label)
		if not tag_text.is_empty():
			tag = _make(tag_text, 28, col, 0.12 * 28.0)
			tag.rotation = deg_to_rad(-4.0)
			add_child(tag)
		_layout(1.4, 0.0)

	func _make(text: String, size_px: int, col: Color, spacing: float) -> Label:
		var l := Label.new()
		var ls := LabelSettings.new()
		var face := FontVariation.new()
		face.base_font = preload("res://assets/fonts/Cinzel.ttf")
		face.variation_opentype = {2003265652:800}
		face.spacing_glyph = roundi(spacing)
		ls.font = face
		ls.shadow_size = 5
		ls.shadow_color = Color("#000000c0")
		ls.shadow_offset = Vector2(0,3)
		ls.font_size = size_px
		ls.font_color = col
		ls.outline_size = 6
		ls.outline_color = BattleUI.OUTLINE
		l.label_settings = ls
		l.text = text
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return l

	func bounds_at(at: Vector2) -> Rect2:
		var width := maxf(label.get_minimum_size().x*1.4,tag.get_minimum_size().x if tag else 0)+36
		return Rect2(at-Vector2(width/2,112),Vector2(width,112))


	func _layout(s: float, rise: float) -> void:
		var ls: Vector2 = label.get_minimum_size()
		label.pivot_offset = ls / 2.0
		label.scale = Vector2(s, s)
		label.position = Vector2(-ls.x / 2.0, -ls.y - rise)
		if tag != null:
			var ts: Vector2 = tag.get_minimum_size()
			tag.pivot_offset = ts / 2.0
			tag.position = Vector2(-ts.x / 2.0, -ls.y - ts.y + 4.0 - rise)

	func _process(delta: float) -> void:
		t += delta
		var s: float = lerpf(1.4, 1.0, clampf(t / 0.12, 0.0, 1.0))
		position.x = origin.x+bend*18*sin(PI*minf(1,t/1.1))*Settings.motion_level
		var rise: float = 58.0 * Timeline.ease_out_quad(clampf(t / 0.93, 0.0, 1.0))
		_layout(s, rise)
		modulate.a = 1.0 if t < 0.7 else clampf(1.0 - (t - 0.7) / 0.35, 0.0, 1.0)
		if t > 1.1:
			queue_free()


## The skill banner: top-centre, Jacquard 24 in #F0DCA0 on a dark band with 3-unit gold
## rules, fading in over 120 ms.
class SkillBanner:
	extends Control
	var label: Label
	const W: float = 640.0
	const BH: float = 76.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		position = Vector2((1920.0 - W) / 2.0, 36.0)
		size = Vector2(W, BH)
		label = Label.new()
		var ls := LabelSettings.new()
		ls.font = Palette.display()
		ls.font_size = 42
		ls.font_color = Color("#F0DCA0")
		label.label_settings = ls
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = Vector2(0, -2)
		label.size = Vector2(W, BH)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)

	func show_text(t: String) -> void:
		label.text = t
		var display := label.label_settings
		var length := display.font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,42).x
		display.font_size = clampi(int((W-32)*42/maxf(length,1)),20,42)
		visible = true
		modulate.a = 0.0
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(0, 0, W, BH), Color(8 / 255.0, 7 / 255.0, 10 / 255.0, 0.86))
		draw_rect(Rect2(0, 0, W, 3), BattleUI.GOLD)
		draw_rect(Rect2(0, BH - 3, W, 3), BattleUI.GOLD)
