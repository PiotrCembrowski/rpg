class_name SlotPicker
extends Modal
## Autosave + slots 1–3 with location name, time of day and play time.
## mode "load": empty slots are disabled. mode "save": no autosave row.

signal picked(slot: String)

var mode: String = "load"
var slots: Array[String] = []
var list: ChoiceList


func _init(p_mode: String = "load") -> void:
	mode = p_mode
	super._init(Rect2(360, 250, 1200, 560), 0.6, Data.text("load.title" if p_mode == "load" else "save.title"))
	for s: String in SaveService.SLOTS:
		if mode == "save" and s == "autosave":
			continue
		slots.append(s)
	list = ChoiceList.new()
	list.font_size = 34
	list.spacing = 74.0
	list.value_x = 300.0
	list.position = Vector2(110, 150)
	list.size = Vector2(1040, 74 * (slots.size() + 1))
	panel.add_child(list)
	var labels: Array[String] = []
	var on: Array[bool] = []
	var vals: Array[String] = []
	for s: String in slots:
		labels.append(Data.text("load.autosave") if s == "autosave" else Data.text("load.slot") % s)
		var has: bool = SaveService.has_save(s)
		on.append(has or mode == "save")
		vals.append(describe(SaveService.read_meta(s)) if has else Data.text("load.empty"))
	labels.append(Data.text("load.back"))
	on.append(true)
	vals.append("")
	list.set_items(labels, on)
	list.set_values(vals)
	list.chosen.connect(_on_chosen)
	list.cancelled.connect(close)


static func describe(meta: Dictionary) -> String:
	var loc: String = str(meta.get("location_name", ""))
	var tod: String = Data.text("time." + str(meta.get("time_of_day", "night")))
	var secs: int = int(meta.get("play_seconds", 0))
	return "%s · %s %s · %d:%02d" % [loc if not loc.is_empty() else "—", tod, str(meta.get("clock", "")), secs / 3600, (secs / 60) % 60]


func _on_chosen(i: int) -> void:
	if i >= slots.size():
		close()
		return
	picked.emit(slots[i])
	close()
