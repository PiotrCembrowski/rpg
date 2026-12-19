class_name LootMarks
extends Node2D
## Over each enemy on the battle stage (the vfx layer): the items he has stolen (their 16×16
## icons, side by side, floating with a 1 px bob) and, while he winds up Smoke and Run, the
## fleeing mark; a wind-up (Sundering Chop, Aimed Shot) and Another Round's +30% the same way.
## Over a hero an Aimed Shot is locked on: the red crosshair. Whole pixels; redrawn every frame
## from the battle state.

const BOB_PERIOD_S: float = 0.5
const GAP: int = 2

var state: BattleState
var stage: BattleStage
## Combatant id -> how many of his items to show (a fresh steal waits for its blow).
var hold: Dictionary[String, int] = {}


func setup(s: BattleState, st: BattleStage) -> void:
	state = s
	stage = st
	name = "LootMarks"


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if state == null or stage == null:
		return
	var bob: int = 0 if stage.frozen or fposmod(stage.stage_t, BOB_PERIOD_S) < BOB_PERIOD_S / 2.0 else -1
	for c: Combatant in state.enemies(true):
		var a: BattleActor = stage.actors.get(c.id)
		if a == null or a.gone:
			continue
		var icons: Array[Texture2D] = []
		var shown: int = mini(c.loot.size(), int(hold.get(c.id, c.loot.size())))
		for k: int in shown:
			var id: String = c.loot[k]
			var tex: Texture2D = ItemBook.icon(state.item_def(id))
			if tex != null:
				icons.append(tex)
		for st: String in ["fleeing", "winding", "another_round"]:
			if c.has_status(st):
				icons.append(StatusIcons.icon(st))
		_row(a, icons, bob)
	for h: Combatant in state.heroes(true):
		var ha: BattleActor = stage.actors.get(h.id)
		if ha != null and h.has_status("aimed"):
			_row(ha, [StatusIcons.icon("aimed")], 0)


func _row(a: BattleActor, icons: Array, bob: int) -> void:
	if icons.is_empty():
		return
	var top: Rect2 = a.target_box()
	var w: int = 0
	for t: Texture2D in icons:
		w += int(t.get_width()) + GAP
	w -= GAP
	var x: int = roundi(top.get_center().x) - w / 2
	var y: int = roundi(top.position.y) - 20 + bob
	for t: Texture2D in icons:
		var h: int = int(t.get_height())
		draw_texture(t, Vector2(x, y + (16 - h) / 2))
		x += int(t.get_width()) + GAP
