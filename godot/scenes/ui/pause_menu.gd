class_name PauseMenu
extends Modal
## Esc / Start: Resume / Party / Items / Save / Load / Options / Quests / Quit to title,
## plus World map on the explorable world map (the place has open_map).
## TODO(design): the spec lists Resume / Save / Load / Options / Quit. "Quests" is added because Tab
## cycles hotspots in flat scenes, and "Rest until dawn" appears only at rest points (Morlaine G16,
## G18 once reconsecrated; world-map rest nodes).
## Shows the place, the time of day ("Night · 01:40") and the play time.
## Save is disabled during cutscenes and battles. The tree is paused while it is open;
## the Router keeps it on its own layer, which always processes.

const ROWS: Array[String] = ["resume", "map", "party", "items", "save", "load", "rest", "options", "quests", "quit"]

var rows: Array[String] = []
var list: ChoiceList
var info: Label
var can_save: bool = true
var can_rest: bool = false
var can_map: bool = false
var _sub: Modal = null


func _init(p_can_save: bool = true, p_can_rest: bool = false, p_can_map: bool = false) -> void:
	can_save = p_can_save
	can_rest = p_can_rest
	can_map = p_can_map
	rows = rows_for(can_rest, can_map)
	var h: float = 284.0 + 66.0 * rows.size()
	super._init(Rect2(660, round((1080.0 - h) / 2.0), 600, h), 0.6, Data.text("pause.title"))
	process_mode = Node.PROCESS_MODE_ALWAYS
	info = Label.new()
	info.position = Vector2(50, 106)
	info.size = Vector2(500, 80)
	info.add_theme_font_size_override("font_size", 26)
	info.add_theme_color_override("font_color", Color("#A89F8E"))
	info.text = status_text()
	panel.add_child(info)
	list = ChoiceList.new()
	list.font_size = 38
	list.spacing = 66.0
	list.position = Vector2(110, 210)
	list.size = Vector2(420, 66 * rows.size())
	panel.add_child(list)
	var labels: Array[String] = []
	var on: Array[bool] = []
	for r: String in rows:
		labels.append(Data.text("pause." + r) if r != "quests" else Data.text("quests.title"))
		on.append(row_enabled(r, can_save, SaveService.has_any_save()))
	list.set_items(labels, on)
	list.chosen.connect(_on_chosen)
	list.cancelled.connect(resume)


## The rows shown: Rest only where the place is a rest point, World map only on the world map.
static func rows_for(rest_here: bool, map_here: bool = false) -> Array[String]:
	var out: Array[String] = []
	for r: String in ROWS:
		if (r != "rest" or rest_here) and (r != "map" or map_here):
			out.append(r)
	return out


## Which rows can be picked: Save needs a place that allows it, Load needs a save.
static func row_enabled(row: String, save_ok: bool, any_save: bool) -> bool:
	match row:
		"save":
			return save_ok
		"load":
			return any_save
	return true


## Two lines: the place, then "Night · 01:40 · played 1:05" (hours:minutes of play).
static func status_text() -> String:
	var loc: String = str(GameState.location.get("name", ""))
	var secs: int = int(GameState.play_seconds)
	var when: String = "%s · %s" % [Data.text("time." + GameState.time_of_day()), GameState.clock_text()]
	var played: String = Data.text("pause.played") % ("%d:%02d" % [secs / 3600, (secs / 60) % 60])
	return "%s\n%s · %s" % [loc, when, played] if not loc.is_empty() else "%s · %s" % [when, played]


func _unhandled_input(event: InputEvent) -> void:
	if _sub != null:
		return
	if event.is_action_pressed("menu") or event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
		resume()
	elif event.is_action_pressed("quests"):
		get_viewport().set_input_as_handled()
		_open_sub(QuestLog.new())


func resume() -> void:
	get_tree().paused = false
	close()


func _on_chosen(i: int) -> void:
	match rows[i]:
		"resume":
			resume()
		"map":
			resume()
			if Router.current != null and Router.current.has_method("open_map"):
				Router.current.call("open_map")
		"rest":
			GameState.rest_until_morning()
			SaveService.autosave()
			Toast.show_on(get_parent(), Data.text("world.rested"), GameState.clock_text())
			info.text = status_text()
		"save":
			var p := SlotPicker.new("save")
			p.picked.connect(_save_to)
			_open_sub(p)
		"load":
			var p := SlotPicker.new("load")
			p.picked.connect(_load_from)
			_open_sub(p)
		"party":
			_open_sub(PartyScreen.new())
		"items":
			_open_sub(ItemsScreen.new())
		"options":
			_open_sub(OptionsMenu.new())
		"quests":
			_open_sub(QuestLog.new())
		"quit":
			var d := ConfirmDialog.new(Data.text("pause.quit_confirm"), Data.text("confirm.yes"), Data.text("confirm.no"))
			d.answered.connect(func(yes: bool) -> void:
				if yes:
					_leave({"title": true}))
			_open_sub(d)


func _open_sub(m: Modal) -> void:
	_sub = m
	list.active = false
	list.queue_redraw()
	get_parent().add_child(m)
	m.closed.connect(_sub_closed)


func _sub_closed() -> void:
	_sub = null
	if is_queued_for_deletion():
		return
	list.active = true
	list.queue_redraw()
	info.text = status_text()


func _save_to(slot: String) -> void:
	if SaveService.save(slot) == OK:
		Toast.show_on(get_parent(), Data.text("toast.saved"), Data.text("load.slot") % slot)
	list.set_items(list.items, list.enabled, list.selected)


func _load_from(slot: String) -> void:
	if SaveService.load(slot):
		_leave(PlaceTargets.from_location(GameState.location))


func _leave(t: Dictionary) -> void:
	get_tree().paused = false
	GameState.busy_reason = ""
	close()
	Router.go(t)
