class_name OptionsMenu
extends Modal
## Music, SFX (0–10), Fullscreen, Pixel scale (Auto / 2×–6×), Text speed, Ambient motion
## (Full / Reduced / Off), Back.
## Changes are saved at once. Esc or Backspace goes back.

const ROWS: Array[String] = ["music", "sfx", "fullscreen", "pixel_scale", "text_speed", "ambient_motion", "back"]

var list: ChoiceList


func _init() -> void:
	super._init(Rect2(510, 200, 900, 686), 0.6, Data.text("options.title"))
	list = ChoiceList.new()
	list.font_size = 36
	list.spacing = 66.0
	list.value_x = 470.0
	list.position = Vector2(110, 140)
	list.size = Vector2(740, 66 * ROWS.size())
	panel.add_child(list)
	var labels: Array[String] = []
	for r: String in ROWS:
		labels.append(Data.text("options." + r))
	list.set_items(labels)
	_refresh()
	list.chosen.connect(_on_chosen)
	list.cancelled.connect(close)


func _refresh() -> void:
	var v: Array[String] = [
		_bar(Settings.music), _bar(Settings.sfx),
		Data.text("options.on") if Settings.fullscreen else Data.text("options.off"),
		Data.text("options.auto") if Settings.pixel_scale == "auto" else Settings.pixel_scale + "×",
		Data.text("options." + Settings.text_speed), Data.text("options.motion." + Settings.ambient_motion), "",
	]
	list.set_values(v)


static func _bar(level: int) -> String:
	return "%s %d" % ["■".repeat(level) + "□".repeat(10 - level), level]


func _on_chosen(i: int) -> void:
	if ROWS[i] == "back":
		close()
	else:
		_change(ROWS[i], 1, true)


func _change(row: String, dir: int, wrap: bool) -> void:
	match row:
		"music", "sfx":
			var cur: int = Settings.music if row == "music" else Settings.sfx
			var nxt: int = cur + dir
			if wrap and nxt > 10:
				nxt = 0
			Settings.set_value(row, clampi(nxt, 0, 10))
		"fullscreen":
			Settings.set_value(row, not Settings.fullscreen)
		"pixel_scale":
			var i: int = Settings.SCALES.find(Settings.pixel_scale)
			Settings.set_value(row, Settings.SCALES[posmod(i + dir, Settings.SCALES.size())])
		"text_speed":
			var i: int = Settings.TEXT_SPEEDS.find(Settings.text_speed)
			Settings.set_value(row, Settings.TEXT_SPEEDS[posmod(i + dir, Settings.TEXT_SPEEDS.size())])
		"ambient_motion":
			var i: int = Settings.MOTIONS.find(Settings.ambient_motion)
			Settings.set_value(row, Settings.MOTIONS[posmod(i + dir, Settings.MOTIONS.size())])
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_left", true) or event.is_action_pressed("move_right", true):
		var dir: int = -1 if event.is_action_pressed("move_left", true) else 1
		if list.selected >= 0 and ROWS[list.selected] != "back":
			_change(ROWS[list.selected], dir, false)
		get_viewport().set_input_as_handled()
