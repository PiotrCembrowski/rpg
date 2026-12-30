class_name LevelUpPanel
extends Control
## After the victory panel, only when someone levelled: one card per hero who did
## ("Lv 4 → 6", the HP / Attack / Defense gained over all those levels, milestone rewards,
## the EXP bar towards the next level), and one line for the others with their EXP.
## Confirm closes it (Battle waits on BattleUI.wait_confirm, as for the victory panel).

const RECT := Rect2(150, 170, 1620, 700)
const CARD_W: float = 366.0
const CARD_H: float = 380.0
const GAP: float = 24.0

var cards: Array[Dictionary] = []
var others: Array[Dictionary] = []
## 0 → 1 as the bars fill in.
var fill: float = 0.0
var restored := false


func _init(results: Array = [], prog: Progression = null) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = RECT.position
	size = RECT.size
	var d: Dictionary = PartyModel.level_up_cards(results, prog if prog != null else Progression.from_data())
	for result: Dictionary in results:
		if result.hero == "aldric" and result.get("restored", false):
			restored = true
	cards.assign(d["cards"])
	others.assign(d["others"])


func _ready() -> void:
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.25)
	tw.tween_method(func(v: float) -> void:
		fill = v
		queue_redraw(), 0.0, 1.0, 0.45)


func card_rect(i: int) -> Rect2:
	var total: float = cards.size() * CARD_W + (cards.size() - 1) * GAP
	return Rect2(Vector2((size.x - total) / 2.0 + i * (CARD_W + GAP), 132), Vector2(CARD_W, CARD_H))


func _draw() -> void:
	BattleUI.panel(self, Rect2(Vector2.ZERO, size), BattleUI.GOLD, 3.0)
	_centered(Palette.display(), Data.text("levelup.title"), 84, 72, Color("#F0DCA0"))
	var fr: Font = BattleUI.font_r()
	var fb: Font = BattleUI.font_b()
	for i: int in cards.size():
		var c: Dictionary = cards[i]
		var r: Rect2 = card_rect(i)
		BattleUI.panel(self, r, BattleUI.DARK_GOLD, 2.0)
		var x: float = r.position.x + 22
		var y: float = r.position.y + 44
		draw_string(fb, Vector2(x, y), str(c["name"]), HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 44, 30, BattleUI.IVORY)
		y += 40
		draw_string(fr, Vector2(x, y), Data.text("levelup.levels") % [c["from"], c["to"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, BattleUI.LIGHT_GOLD)
		var g: Dictionary = c["gains"]
		for line: String in ["+%d HP" % int(g["hp"]), "+%d Attack" % int(g["attack"]), "+%d Defense" % int(g["defense"])]:
			y += 34
			draw_string(fr, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, BattleUI.TEXT)
		for line: String in c["rewards"]:
			y += 10
			draw_multiline_string(fr, Vector2(x, y + 24), "▸ " + line, HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 44, 22, -1, BattleUI.GOLD)
			y += fr.get_multiline_string_size("▸ " + line, HORIZONTAL_ALIGNMENT_LEFT, CARD_W - 44, 22).y
		var bar := Rect2(x, r.end.y - 46, CARD_W - 44, 12)
		var frac: float = 1.0 if c["at_max"] else float(c["xp"]) / float(maxi(1, int(c["next"])))
		draw_rect(bar, Color("#1A1612"))
		draw_rect(Rect2(bar.position, Vector2(floorf(bar.size.x * frac * fill), bar.size.y)), BattleUI.GOLD)
		var t: String = Data.text("party.max") if c["at_max"] else Data.text("levelup.next") % [c["xp"], c["next"]]
		draw_string(fr, Vector2(x, bar.position.y - 8), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, BattleUI.DIM)
	if not others.is_empty():
		var bits: Array[String] = []
		for o: Dictionary in others:
			bits.append(Data.text("levelup.others") % [o["name"], o["xp"]])
		_centered(fr, "   ·   ".join(bits), 132 + CARD_H + 56, 24, BattleUI.TEXT)
	if restored:
		_centered(fb, "Your vitality has been fully restored.", 622, 31, BattleUI.LIGHT_GOLD)
		if Settings.motion_level > 0:
			for i: int in 24:
				draw_circle(Vector2(505+i*26, 644-56*fill+sin(i*4.2)*11), 3.0, Color(1,.8,.39,sin(fill*PI)))
	_centered(fr, Data.text("battle.continue"), size.y - 26, 20, BattleUI.DIM)


func _centered(f: Font, s: String, y: float, px: int, col: Color) -> void:
	var w: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(f, Vector2((size.x - w) / 2.0, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
