class_name QuestLog
extends Modal
## Tab / Y: the main quest, then side quests. Each shows its done steps (dim) and its
## current objective (bright); finished quests are marked Done. Later steps stay hidden.

const COL_TITLE := Color("#D8BC78")
const COL_NOW := Color("#ECE4D3")
const COL_DONE := Color("#5E5A55")
const COL_HEAD := Color("#C9A961")

var box: VBoxContainer


func _init() -> void:
	super._init(Rect2(360, 130, 1200, 820), 0.6, Data.text("quests.title"))
	process_mode = Node.PROCESS_MODE_ALWAYS
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(60, 120)
	scroll.size = Vector2(1110, 660)
	panel.add_child(scroll)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	var rows: Array[Dictionary] = entries(GameState)
	if rows.is_empty():
		_line(Data.text("quests.none"), 30, COL_DONE)
	for r: Dictionary in rows:
		match str(r["kind"]):
			"heading":
				_spacer(10)
				_line(str(r["text"]).to_upper(), 24, COL_HEAD)
			"quest":
				_line(str(r["text"]) + ("   · " + Data.text("quests.done") if r.get("done", false) else ""), 36, COL_DONE if r.get("done", false) else COL_TITLE)
			"step":
				_line(("   ▸ " if r.get("current", false) else "   – ") + str(r["text"]), 28, COL_NOW if r.get("current", false) else COL_DONE)


## The log as a flat list of rows: {kind: heading|quest|step, text, done, current}.
## Pure, so tests can check what is revealed.
static func entries(gs: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind: String in ["main", "side"]:
		var group: Array[Dictionary] = []
		for q: Dictionary in Data.quests():
			if str(q.get("kind", "")) != kind:
				continue
			var st: Dictionary = gs.quests.get(q["id"], {})
			var state: String = str(st.get("state", "inactive"))
			if state == "inactive":
				continue
			var done: bool = state == "done"
			group.append({"kind": "quest", "text": str(q.get("title", q["id"])), "done": done})
			if q.id == CityHunt.ID:
				group.append({"kind":"step","text":"Ashford   ·   Level 1–3   ·   Undead eliminated   "+CityHunt.progress(gs),"current":not done})
			for step: Dictionary in q.get("steps", []):
				var step_done: bool = st.get("steps", {}).get(step["id"], "todo") == "done"
				var objective := str(step.get("objective",""))
				if q.id == CityHunt.ID and CityHunt.ZONES.has(step.id):
					objective += "    "+CityHunt.ZONES[step.id].count(gs)
				group.append({"kind": "step", "text": objective, "done": step_done, "current": not step_done and not done and (step.id != "report" or q.id != CityHunt.ID or CityHunt.safe(gs))})
				if not step_done and not q.get("parallel",false):
					break
		if not group.is_empty():
			out.append({"kind": "heading", "text": Data.text("quests." + kind)})
			out.append_array(group)
	return out


func _line(text: String, size_px: int, col: Color) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(1080, 0)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	box.add_child(l)


func _spacer(h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	box.add_child(c)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel") or event.is_action_pressed("quests") or event.is_action_pressed("menu") or event.is_action_pressed("confirm"):
		get_viewport().set_input_as_handled()
		close()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		close()
