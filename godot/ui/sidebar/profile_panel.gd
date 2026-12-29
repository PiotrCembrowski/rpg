class_name ProfilePanel
extends SidebarPanel
## Profile: hero tabs (Q / E, LB / RB; a chevron on a tab with an unseen level-up), then
## three columns, 440 | flexible | 440, 40 apart. Left: the battle sprite at 3× on a dark
## ellipse with "LEVEL n", the title, role and tagline with the Faith anchor (sidebar.json).
## Middle: VITALS (Level / EXP, HP, the class resource, Faith, Corruption) and STATS (Attack,
## Defense, Speed, Faith), the badge and the weak point. Right: SKILLS in battle-menu order
## and PASSIVE, scrolling. Every number is the battle's own (BattleState.for_party).

const COL_W: float = 440.0
const GAP: float = 40.0
const MID_W: float = SidebarPanel.BODY_W - COL_W * 2.0 - GAP * 2.0
const SPRITE_SCALE: int = 3
const PIPS: int = 10

var heroes: Array[String] = []
var index: int = 0
var tabs: Array[Button] = []
var left: Control
var mid: Control
var scroll: ScrollContainer
var right: VBoxContainer


func _init() -> void:
	super._init()
	left = Control.new()
	left.size = Vector2(COL_W, body.size.y)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(left)
	mid = Control.new()
	mid.position = Vector2(COL_W + GAP, 0)
	mid.size = Vector2(MID_W, body.size.y)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(mid)
	scroll = ScrollContainer.new()
	scroll.position = Vector2(COL_W + GAP + MID_W + GAP, 0)
	scroll.size = Vector2(COL_W + 14, body.size.y - 70)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = false
	_style_scrollbar(scroll)
	body.add_child(scroll)
	right = VBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	right.custom_minimum_size = Vector2(COL_W, 0)
	scroll.add_child(right)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 22)
	footer.add_child(SbKeyCap.hint(["Q", "E"], Sb.t("sidebar.profile.change")))
	footer.add_child(SbKeyCap.hint(["X"], Sb.t("sidebar.back")))
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(footer)
	footer.position = Vector2(SidebarPanel.PAD_X + SidebarPanel.BODY_W - 300, SidebarPanel.RECT.size.y - 60)
	footer.set_meta("right_edge", SidebarPanel.PAD_X + SidebarPanel.BODY_W)
	footer.resized.connect(func() -> void: footer.position.x = float(footer.get_meta("right_edge")) - footer.size.x)


static func _style_scrollbar(s: ScrollContainer) -> void:
	var bar: VScrollBar = s.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", Sb.flat(Sb.c("bar_bg")))
	bar.add_theme_stylebox_override("grabber", Sb.flat(Sb.c("gold")))
	bar.add_theme_stylebox_override("grabber_highlight", Sb.flat(Sb.c("gold_light")))
	bar.add_theme_stylebox_override("grabber_pressed", Sb.flat(Sb.c("gold_light")))
	bar.custom_minimum_size = Vector2(6, 0)


func nav_sub() -> String:
	return Sb.t("sidebar.sub.profile")


func refresh() -> void:
	heroes = SidebarLogic.hero_ids()
	if heroes.is_empty():
		return
	index = clampi(index, 0, heroes.size() - 1)
	set_header(Sb.t("sidebar.profile.title"), Sb.t("sidebar.profile.sub"))
	show_hero(heroes[index])


func current_hero() -> String:
	return heroes[index] if index < heroes.size() else ""


func tab(dir: int) -> void:
	if heroes.is_empty():
		return
	index = posmod(index + dir, heroes.size())
	show_hero(heroes[index])


func select_hero(id: String) -> void:
	var i: int = heroes.find(id)
	if i >= 0:
		index = i
		show_hero(id)


## Builds the page of one hero and marks their level-up seen.
func show_hero(id: String) -> void:
	SidebarLogic.mark_hero_seen(id)
	var m: Dictionary = model(id)
	_build_tabs()
	_build_left(m)
	_build_mid(m)
	_build_right(m)
	if sidebar != null:
		sidebar.refresh_nav()
	scroll.scroll_vertical = 0


func handle(event: InputEvent) -> bool:
	var d: Vector2i = SidebarPanel.dir_of(event)
	if d.x != 0:
		tab(d.x)
		return true
	if d.y != 0:
		scroll.scroll_vertical += d.y * 60
		return true
	if event is InputEventKey and event.pressed:
		match (event as InputEventKey).keycode:
			KEY_PAGEUP:
				scroll.scroll_vertical -= int(scroll.size.y * 0.8)
				return true
			KEY_PAGEDOWN:
				scroll.scroll_vertical += int(scroll.size.y * 0.8)
				return true
	if event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5 \
			and (event as InputEventJoypadMotion).axis == JOY_AXIS_RIGHT_Y:
		scroll.scroll_vertical += int(signf((event as InputEventJoypadMotion).axis_value) * 60)
		return true
	return false


# --- the model ---------------------------------------------------------------------------

## Everything the page shows, from the battle's derivation (the same BattleState a fight
## builds from the party) and sidebar.json's sheet. Tests compare it with a battle.
static func model(id: String) -> Dictionary:
	var s: BattleState = BattleState.for_party(GameState.party)
	var c: Combatant = s.get_c(id)
	var prog: Progression = s.progression
	var e: Dictionary = GameState.party[id]
	var ratings: Dictionary = Data.hero(id).get("stats", {})
	var res: Dictionary = s.rules.resource_def(id)
	var corr_max: float = float(Data.faith().get("corruption", {}).get("max", 100))
	var at_max: bool = c.level >= prog.max_level()
	var m: Dictionary = {
		"id": id, "name": str(Data.hero(id).get("name", id)), "level": c.level, "at_max": at_max,
		"xp": int(e.get("xp", 0)), "next": prog.xp_to_next(c.level),
		"hp": c.hp, "max_hp": c.max_hp, "attack": c.attack, "defense": c.defense, "speed": int(c.speed),
		"faith": s.current_faith(c), "corruption": c.corruption,
		"corruption_pips": clampi(int(round(c.corruption * PIPS / maxf(1.0, corr_max))), 0, PIPS),
		"resource": {"id": str(res.get("id", c.res_id)), "max": c.res_max, "value": c.res,
			"color": Color(str(res.get("color", "#C9A961")))},
		"strength": int(ratings.get("strength", 0)), "defense_rating": int(ratings.get("defense", 0)),
		"speed_rating": int(ratings.get("speed", 0)), "speed_rank": speed_rank(s, c),
		"sheet": SidebarData.hero(id), "skills": skill_cards(s, c),
	}
	return m


## "slowest" / "fastest" among the party, or "".
static func speed_rank(s: BattleState, c: Combatant) -> String:
	var lo: bool = true
	var hi: bool = true
	for h: String in SidebarLogic.hero_ids():
		var o: Combatant = s.get_c(h)
		if o == c or o == null:
			continue
		if o.speed <= c.speed:
			lo = false
		if o.speed >= c.speed:
			hi = false
	return "slowest" if lo else ("fastest" if hi else "")


## One card per battle command in menu order (locked skills are not in the menu): name,
## tag (cost on gold, else damage type or SELF) and skills.json desc.
static func skill_cards(s: BattleState, c: Combatant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sk: Dictionary in c.skills:
		var locked: String = str(sk.get("lockedUntil", ""))
		if not locked.is_empty() and not s.unlocked.has(locked):
			continue
		var tag: String = ""
		var kind: String = SbSkillCard.TAG_PLAIN
		var cost: Dictionary = sk.get("cost", {})
		if not cost.is_empty():
			var k: String = str(cost.keys()[0])
			var res: String = "devotion" if k == "devotionPerTurn" else k
			tag = "%d %s" % [int(cost[k]), Data.text("battle.res." + res)]
			if k == "devotionPerTurn":
				tag += Sb.t("sidebar.profile.per_turn")
			kind = SbSkillCard.TAG_COST
		elif sk.has("type"):
			tag = str(sk["type"])
		elif str(sk.get("target", "")) == "self":
			tag = Sb.t("sidebar.profile.self")
		out.append({"id": str(sk.get("id", "")), "name": str(sk.get("name", "")), "tag": tag, "kind": kind,
			"desc": str(sk.get("desc", ""))})
	return out


# --- building ----------------------------------------------------------------------------

func _build_tabs() -> void:
	clear(header_right)
	tabs.clear()
	header_right.add_child(_cap("Q"))
	for i: int in heroes.size():
		var id: String = heroes[i]
		var b := Button.new()
		b.theme_type_variation = &"SbSelectedButton" if i == index else &"SbButton"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 64)
		b.pressed.connect(func() -> void: select_hero(id))
		var pt: Texture2D = SideNav.portrait(id)
		if pt != null:
			var p := Sb.pixel_rect(pt, 2, Vector2(24,24))
			p.position = Vector2(10, 8)
			b.add_child(p)
		var n := Sb.label(str(Data.hero(id).get("name", id)).replace("Father ", ""), 18,
			Sb.c("ink") if i == index else Sb.c("secondary"))
		n.position = Vector2(66, 20)
		b.add_child(n)
		if SidebarLogic.hero_unseen(id):
			var chev := SbBadge.new("levelup")
			chev.position = Vector2(150 - 34, 19)
			b.add_child(chev)
		header_right.add_child(b)
		tabs.append(b)
	header_right.add_child(_cap("E"))
	_layout_header()


func _build_left(m: Dictionary) -> void:
	clear(left)
	var card := Sb.panel("SbCard", Rect2(0, 0, COL_W, 520))
	left.add_child(card)
	var art := SpriteCard.new()
	art.hero = str(m["id"])
	art.size = card.size
	card.add_child(art)
	var lv := Sb.caps(Sb.t("sidebar.profile.level_n") % int(m["level"]), 14, Sb.c("label"), 3)
	lv.position = Vector2(16, 14)
	card.add_child(lv)
	var sheet: Dictionary = m["sheet"]
	var t := Sb.label(str(sheet.get("title", m["name"])), 34, Sb.c("ink"), "bold")
	t.position = Vector2(0, 538)
	left.add_child(t)
	var role := Sb.caps(str(sheet.get("role", "")), 17, Sb.c("gold"), 3)
	role.position = Vector2(0, 586)
	left.add_child(role)
	var tag := Sb.label("%s %s" % [str(sheet.get("tagline", "")), Sb.t("sidebar.profile.anchor") % str(sheet.get("faithAnchor", ""))],
		17, Sb.c("secondary"))
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.position = Vector2(0, 620)
	tag.size = Vector2(COL_W, 0)
	tag.add_theme_constant_override("line_spacing", 8)  # line height 1.5 at 17 px
	left.add_child(tag)


func _build_mid(m: Dictionary) -> void:
	clear(mid)
	mid.add_child(_at(Sb.caps(Sb.t("sidebar.profile.vitals"), 14), Vector2(0, 0)))
	var y: float = 34.0
	var bar_w: float = MID_W - 120.0 - 84.0 - 16.0
	# LEVEL
	var lvbar := SbValueBar.new(Sb.c("gold"), Vector2(bar_w, 16), 0)
	lvbar.set_fraction(1.0 if m["at_max"] else float(m["xp"]) / float(maxi(1, int(m["next"]))))
	_vital_row(y, Sb.t("sidebar.profile.level"), lvbar, str(m["level"]))
	var xp_line: String = Sb.t("sidebar.profile.max_level") if m["at_max"] \
		else Sb.t("sidebar.profile.exp") % [int(m["xp"]), int(m["next"]), int(m["level"]) + 1]
	mid.add_child(_at(Sb.label(xp_line, 14, Sb.c("muted")), Vector2(134, y + 26)))
	y += 72.0
	# HP
	var hp := SbValueBar.new(Sb.c("hp"), Vector2(bar_w, 16), 0)
	hp.set_fraction(float(m["hp"]) / float(maxi(1, int(m["max_hp"]))))
	_vital_row(y, Sb.t("sidebar.profile.hp"), hp, "%d/%d" % [int(m["hp"]), int(m["max_hp"])])
	y += 48.0
	# The class resource (its start value outside a battle).
	var r: Dictionary = m["resource"]
	var rp := SbPipBar.new(int(r["max"]), r["color"])
	rp.pip = Vector2(22, 10) if int(r["max"]) <= PIPS else Vector2(14, 10)
	rp.set_value(int(r["value"]))
	_vital_row(y, Data.text("battle.res." + str(r["id"]), str(r["id"])), rp, "%d/%d" % [int(r["value"]), int(r["max"])])
	y += 48.0
	var fp := SbPipBar.new(PIPS, Sb.c("faith"))
	fp.set_value(mini(int(m["faith"]), PIPS))
	_vital_row(y, Sb.t("sidebar.profile.faith"), fp, str(m["faith"]))
	y += 48.0
	var cp := SbPipBar.new(PIPS, Sb.c("corruption"))
	cp.set_value(int(m["corruption_pips"]))
	_vital_row(y, Sb.t("sidebar.profile.corruption"), cp, str(m["corruption"]))
	y += 58.0
	mid.add_child(_at(Sb.caps(Sb.t("sidebar.profile.stats"), 14), Vector2(0, y)))
	y += 34.0
	var tw: float = floor((MID_W - 12.0) / 2.0)
	var tiles: Array = [
		["attack", str(m["attack"]), Sb.t("sidebar.profile.strength_n") % int(m["strength"])],
		["defense", str(m["defense"]), Sb.t("sidebar.profile.defense_n") % int(m["defense_rating"])],
		["speed", str(m["speed"]), _speed_sub(m)],
		["faith", str(m["faith"]), Sb.t("sidebar.profile.resists")],
	]
	for i: int in tiles.size():
		var tile := SbStatTile.new(Sb.t("sidebar.profile." + str(tiles[i][0])), Vector2(tw, 112))
		tile.set_values(str(tiles[i][1]), str(tiles[i][2]))
		tile.position = Vector2((i % 2) * (tw + 12.0), y + (i / 2) * 124.0)
		mid.add_child(tile)
	y += 248.0 + 8.0
	var sheet: Dictionary = m["sheet"]
	var badge := SbSkillCard._tag(str(sheet.get("badge", "")), SbSkillCard.TAG_COST)
	badge.position = Vector2(0, y)
	mid.add_child(badge)
	y += 40.0
	var weak := WeakBox.new(Sb.t("sidebar.profile.weak"), str(sheet.get("weakPoint", "")), MID_W)
	weak.position = Vector2(0, y)
	mid.add_child(weak)


func _speed_sub(m: Dictionary) -> String:
	match str(m["speed_rank"]):
		"slowest":
			return Sb.t("sidebar.profile.slowest")
		"fastest":
			return Sb.t("sidebar.profile.fastest")
	return Sb.t("sidebar.profile.speed_n") % int(m["speed_rating"])


## label 120 | bar or pips | value 84 right-aligned.
func _vital_row(y: float, label: String, ctl: Control, value: String) -> void:
	mid.add_child(_at(Sb.caps(label, 15, Sb.c("secondary"), 3), Vector2(0, y - 2)))
	ctl.position = Vector2(134, y + 2)
	mid.add_child(ctl)
	var v := Sb.label(value, 20, Sb.c("ink"), "bold")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.position = Vector2(MID_W - 84, y - 6)
	v.size = Vector2(84, 24)
	mid.add_child(v)


func _build_right(m: Dictionary) -> void:
	clear(right)
	right.add_child(Sb.caps(Sb.t("sidebar.profile.skills"), 14))
	for sk: Dictionary in m["skills"]:
		right.add_child(SbSkillCard.new(str(sk["name"]), str(sk["tag"]), str(sk["kind"]), str(sk["desc"]), COL_W))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	right.add_child(gap)
	right.add_child(Sb.caps(Sb.t("sidebar.profile.passive"), 14))
	for p: Dictionary in m["sheet"].get("passives", []):
		right.add_child(SbSkillCard.new(str(p["name"]), str(p["tag"]), SbSkillCard.TAG_PASSIVE, str(p["text"]), COL_W))


static func _cap(k: String) -> SbKeyCap:
	var c := SbKeyCap.new(k)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


static func _at(c: Control, p: Vector2) -> Control:
	c.position = p
	return c


## The battle sprite at 3× (128 → 384), nearest, on a dark ellipse, in the 440×520 card.
class SpriteCard:
	extends Control
	var hero: String = ""
	var _foot: Vector2 = Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		var sp: Dictionary = Data.battle_sprites().get("sprites", {}).get(hero, {})
		var f: String = str(sp.get("file", ""))
		if f.is_empty() or not ResourceLoader.exists(f):
			return
		var r := Sb.pixel_rect(Paint.figure(hero,load(f)), ProfilePanel.SPRITE_SCALE, Vector2(128,128))
		r.position = Vector2(round((size.x - r.size.x) / 2.0), round(size.y - r.size.y - 40.0))
		add_child(r)
		var b: Array = sp.get("bounds", [0, 0, 128, 128])
		_foot = Vector2(size.x / 2.0, r.position.y + float(b[3]) * ProfilePanel.SPRITE_SCALE - 6.0)
		queue_redraw()

	func _draw() -> void:
		if _foot == Vector2.ZERO:
			return
		var pts := PackedVector2Array()
		for i: int in 48:
			var a: float = TAU * i / 48.0
			pts.append((_foot + Vector2(cos(a) * 150.0, sin(a) * 24.0)).round())
		draw_colored_polygon(pts, Color(0.02, 0.02, 0.03, 0.85))


## The weak point: a dashed gold-dark box with "Weak point · text".
class WeakBox:
	extends Control
	var label: Label

	func _init(head: String, text: String, w: float) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		label = Sb.label("%s · %s" % [head, text], 16, Sb.c("secondary"))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.position = Vector2(18, 14)
		label.custom_minimum_size = Vector2(w - 36, 0)
		label.size = Vector2(w - 36, 0)
		add_child(label)
		size = Vector2(w, 52)

	func _ready() -> void:
		label.reset_size()
		size.y = maxf(52.0, label.size.y + 28.0)
		queue_redraw()

	func _draw() -> void:
		var c: Color = Sb.c("gold_dark")
		var r := Rect2(Vector2.ZERO, size)
		var x: float = 0.0
		while x < r.size.x:
			draw_rect(Rect2(x, 0, minf(8, r.size.x - x), 2), c)
			draw_rect(Rect2(x, r.size.y - 2, minf(8, r.size.x - x), 2), c)
			x += 14.0
		var y: float = 0.0
		while y < r.size.y:
			draw_rect(Rect2(0, y, 2, minf(8, r.size.y - y)), c)
			draw_rect(Rect2(r.size.x - 2, y, 2, minf(8, r.size.y - y)), c)
			y += 14.0
