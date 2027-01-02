class_name OptionsMenu
extends Modal
## The title screen's options (in exploration the sidebar's Settings panel has them all): the
## four volumes (0–100 in steps of 10), Window mode, Pixel scale (Auto / 1×–N×), Text speed,
## Ambient motion (Full / Reduced / Off), Graphics (High / Low), Back. Same store (Settings); saved at once.
## Esc or Backspace goes back.

const ROWS: Array[String] = ["master", "music", "sfx", "ambience", "window_mode", "pixel_scale", "text_speed", "ambient_motion", "graphics", "back"]
const VOLUMES: Array[String] = ["master", "music", "sfx", "ambience"]

var list: ChoiceList


func _init() -> void:
	super._init(Rect2(510, 136, 900, 818), 0.6, Data.text("options.title"))
	list = ChoiceList.new()
	list.font_size = 36
	list.spacing = 61.0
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
		_bar(Settings.master), _bar(Settings.music), _bar(Settings.sfx), _bar(Settings.ambience),
		Data.text("options.window." + Settings.window_mode),
		Data.text("options.auto") if Settings.pixel_scale == "auto" else Settings.pixel_scale + "×",
		Data.text("options." + Settings.text_speed), Data.text("options.motion." + Settings.ambient_motion), Settings.graphics.capitalize(), "",
	]
	list.set_values(v)


static func _bar(level: int) -> String:
	var n: int = level / 10
	return "%s %d" % ["■".repeat(n) + "□".repeat(10 - n), level]


## Auto, then 1× up to the largest scale that fits the window.
static func scale_options() -> Array[String]:
	var out: Array[String] = ["auto"]
	for i: int in range(1, Settings.largest_fit() + 1):
		out.append(str(i))
	return out


func _on_chosen(i: int) -> void:
	if ROWS[i] == "back":
		close()
	else:
		_change(ROWS[i], 1, true)


func _change(row: String, dir: int, wrap: bool) -> void:
	match row:
		"master", "music", "sfx", "ambience":
			var nxt: int = int(Settings.get(row)) + 10 * dir
			if wrap and nxt > 100:
				nxt = 0
			Settings.set_value(row, clampi(nxt, 0, 100))
		"window_mode":
			var i: int = Settings.WINDOW_MODES.find(Settings.window_mode)
			Settings.set_value(row, Settings.WINDOW_MODES[posmod(i + dir, Settings.WINDOW_MODES.size())])
		"pixel_scale":
			var opts: Array[String] = scale_options()
			var i: int = maxi(0, opts.find(Settings.pixel_scale))
			Settings.set_value(row, opts[posmod(i + dir, opts.size())])
		"text_speed":
			var i: int = Settings.TEXT_SPEEDS.find(Settings.text_speed)
			Settings.set_value(row, Settings.TEXT_SPEEDS[posmod(i + dir, Settings.TEXT_SPEEDS.size())])
		"graphics":
			Settings.set_value(row, Settings.GRAPHICS[posmod(Settings.GRAPHICS.find(Settings.graphics)+dir,Settings.GRAPHICS.size())])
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
