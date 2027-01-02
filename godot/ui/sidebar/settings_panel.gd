class_name SettingsPanel
extends SidebarPanel
## Settings: one store (Settings, user://settings.cfg), every change applied and saved at
## once. Two columns 56 apart: AUDIO and DISPLAY | GAMEPLAY and CONTROLS (read-only key caps
## from the InputMap; there is no rebinding). Footer: the help box for the focused row, and
## Restore defaults, Quit to title, Back. Focus: the row_focus frame and the gold cursor;
## ↑/↓ in reading order (left column, right column, then the buttons); ←/→ change a value.

const COL_W: float = 712.0
const COL_GAP: float = 56.0
const FOOT_Y: float = 742.0

## Help lines: [name key, line] per row, shown in the footer box while the row has focus.
const HELP: Dictionary[String, String] = {
	"master": "Everything the game plays.",
	"music": "The score.",
	"sfx": "Footsteps, blows, doors and menus.",
	"ambience": "Wind, water, fire and the crowd.",
	"window_mode": "Fullscreen, a window, or a borderless window the size of the screen.",
	"pixel_scale": "Auto fills the view. Choose a fixed whole-number scale to limit the image size.",
	"ambient_motion": "Controls scenery motion, combat trails and impact flashes. Reduced softens effects. Off keeps essential attack poses.",
	"damage_flashes": "Brief highlights where a blow lands. Turn off to remove damage flashes.",
	"impact_pauses": "Hold the impact pose briefly on a successful hit.",
	"blood_intensity": "Amount of blood and crimson mist. Set to zero to disable blood effects.",
	"screen_shake": "The battle stage shakes on heavy blows.",
	"graphics": "High adds mist, light shafts, weather and finer detail. Low reduces rendering work.",
	"brightness": "Brightens or darkens the game view, never the menus.",
	"text_speed": "How fast dialogue writes out. Confirm still shows a line at once.",
	"battle_animations": "Fast plays battle actions 1.6 times as fast.",
	"danger_warnings": "Show warning signs before wilderness fights. Press Confirm to skip the warning. Fights still happen with warnings off.",
	"language": "More languages may come later.",
	"restore": "Every setting back to its default. Controls are not changed.",
	"quit": "Back to the title screen. Progress since your last save is lost.",
	"back": "Back to the menu.",
}

const LEFT_ROWS: Array[String] = ["master", "music", "sfx", "ambience", "window_mode", "pixel_scale", "ambient_motion", "screen_shake", "brightness", "graphics", "blood_intensity"]
const RIGHT_ROWS: Array[String] = ["text_speed", "battle_animations", "danger_warnings", "language", "damage_flashes", "impact_pauses"]
const BUTTONS: Array[String] = ["restore", "quit", "back"]

var rows: Dictionary[String, SbSettingRow] = {}
## Focus order: row keys, then the buttons.
var order: Array[String] = []
var focus_index: int = 0
var buttons: Dictionary[String, Button] = {}
var help_title: Label
var help_text: Label
var _built: bool = false


func _init() -> void:
	super._init()
	set_header(Sb.t("sidebar.settings.title"), Sb.t("sidebar.settings.sub"))
	var saved := Sb.label(Sb.t("sidebar.settings.saved"), 15, Sb.c("muted"))
	saved.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	saved.position = Vector2(SidebarPanel.PAD_X + SidebarPanel.BODY_W - 600, 102)
	saved.size = Vector2(600, 20)
	add_child(saved)


func nav_sub() -> String:
	return Sb.t("sidebar.sub.settings")


func refresh() -> void:
	if not _built:
		_build()
		_built = true
		if not Settings.changed.is_connected(_sync):
			Settings.changed.connect(_sync)
	_sync()
	_show_focus()


func _build() -> void:
	var y: float = 0.0
	y = _section(Vector2(0, y), "audio", ["master", "music", "sfx", "ambience"])
	_section(Vector2(0, y + 22), "display", ["window_mode", "pixel_scale", "ambient_motion", "screen_shake", "brightness", "graphics", "blood_intensity"])
	var ry: float = _section(Vector2(COL_W + COL_GAP, 0), "gameplay", RIGHT_ROWS)
	_controls(Vector2(COL_W + COL_GAP, ry + 22))
	order.assign(LEFT_ROWS + RIGHT_ROWS + BUTTONS)
	_build_footer()


## A section title (gold 24, spaced) and its rows; returns the y under it.
func _section(at: Vector2, id: String, keys: Array) -> float:
	var t := Sb.caps(Sb.t("sidebar.settings." + id), 24, Sb.c("gold"), 4)
	t.position = at + Vector2(0, 14)
	body.add_child(t)
	var y: float = at.y + 54.0
	for k: String in keys:
		var r := SbSettingRow.new(k, Sb.t("sidebar.settings.row." + k), _control_for(k), COL_W)
		r.position = Vector2(at.x, y)
		r.scale.y = 0.96
		r.clicked.connect(func() -> void: focus_key(k))
		body.add_child(r)
		rows[k] = r
		y += SbSettingRow.HEIGHT
	return y


func _control_for(k: String) -> Control:
	match k:
		"master", "music", "sfx", "ambience", "brightness", "blood_intensity":
			var s := SbBlockSlider.new(int(Settings.get(k)))
			s.value_set.connect(func(v: int) -> void:
				focus_key(k)
				Settings.set_value(k, v))
			return s
		"window_mode", "pixel_scale", "battle_animations", "language", "graphics":
			var cy := SbCycleControl.new("")
			cy.stepped.connect(func(d: int) -> void:
				focus_key(k)
				cycle(k, d))
			return cy
		"ambient_motion":
			return _segmented(k, Settings.MOTIONS, "options.motion.")
		"text_speed":
			return _segmented(k, Settings.TEXT_SPEEDS, "options.")
		"screen_shake", "danger_warnings", "damage_flashes", "impact_pauses":
			var sg := SbSegmentedControl.new([Sb.t("options.on"), Sb.t("options.off")], 0)
			sg.picked.connect(func(i: int) -> void:
				focus_key(k)
				Settings.set_value(k, i == 0))
			return sg
	return null


func _segmented(k: String, values: Array[String], prefix: String) -> SbSegmentedControl:
	var labels: Array = []
	for v: String in values:
		labels.append(Sb.t(prefix + v))
	var sg := SbSegmentedControl.new(labels, 0)
	sg.picked.connect(func(i: int) -> void:
		focus_key(k)
		Settings.set_value(k, values[i]))
	return sg


## The CONTROLS section: read-only key caps from the InputMap.
func _controls(at: Vector2) -> void:
	var t := Sb.caps(Sb.t("sidebar.settings.controls"), 24, Sb.c("gold"), 4)
	t.position = at + Vector2(0, 14)
	body.add_child(t)
	var y: float = at.y + 54.0
	for row: Array in control_rows():
		var caps := HBoxContainer.new()
		caps.add_theme_constant_override("separation", 8)
		for k: String in row[1]:
			caps.add_child(SbKeyCap.new(k))
		var r := SbSettingRow.new("", str(row[0]), caps, COL_W)
		r.position = Vector2(at.x, y)
		r.scale.y = 0.96
		body.add_child(r)
		y += SbSettingRow.HEIGHT


## [label, [key names]] per Controls row, read from the InputMap.
static func control_rows() -> Array:
	var move: Array[String] = []
	var mk: Array[String] = keys_of("move_up") + keys_of("move_left")
	if mk.has("Up") or mk.has("Left"):
		move.append(Sb.t("sidebar.keys.arrows"))
	if mk.has("W") and mk.has("A"):
		move.append("WASD")
	return [
		[Sb.t("sidebar.settings.ctl.move"), move],
		[Sb.t("sidebar.settings.ctl.confirm"), keys_of("ui_accept").slice(0, 2)],
		[Sb.t("sidebar.settings.ctl.cancel"), keys_of("menu_toggle").slice(0, 2)],
		[Sb.t("sidebar.settings.ctl.run"), keys_of("run").slice(0, 1)],
		[Sb.t("sidebar.settings.ctl.menus"), keys_of("menu_profile").slice(0, 1) + keys_of("menu_map").slice(0, 1) + keys_of("menu_settings").slice(0, 1)],
	]


## The keyboard keys bound to an action, in InputMap order ("Esc", "Enter", "Shift" ...).
static func keys_of(action: String) -> Array[String]:
	var out: Array[String] = []
	if not InputMap.has_action(action):
		return out
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			var k: InputEventKey = e
			var code: Key = k.keycode if k.keycode != KEY_NONE else k.physical_keycode
			var s: String = OS.get_keycode_string(code)
			s = {"Escape": "Esc", "Kp Enter": "", "Space": "Space"}.get(s, s)
			if not s.is_empty() and not out.has(s):
				out.append(s)
	return out


func _build_footer() -> void:
	var help := Sb.panel("SbCard", Rect2(0, FOOT_Y, 760, 94))
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(help)
	help_title = Sb.caps("", 14, Sb.c("gold"), 3)
	help_title.position = Vector2(18, 16)
	help.add_child(help_title)
	help_text = Sb.label("", 17, Sb.c("secondary"))
	help_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_text.position = Vector2(18, 40)
	help_text.size = Vector2(724, 48)
	help.add_child(help_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var specs: Array = [["restore", &"SbButton"], ["quit", &"SbDangerButton"], ["back", &"SbPrimaryButton"]]
	for sp: Array in specs:
		var k: String = sp[0]
		var b := Button.new()
		b.text = Sb.t("sidebar.settings.btn." + k)
		b.theme_type_variation = sp[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 52)
		b.add_theme_font_size_override("font_size", 19)
		b.pressed.connect(func() -> void:
			focus_key(k)
			activate(k))
		row.add_child(b)
		buttons[k] = b
	body.add_child(row)
	row.reset_size()
	row.position = Vector2(SidebarPanel.BODY_W - row.get_combined_minimum_size().x, FOOT_Y + 42)


## Sets every control from the store.
func _sync() -> void:
	for k: String in rows:
		var c: Control = rows[k].control
		if c is SbBlockSlider:
			(c as SbBlockSlider).set_value(int(Settings.get(k)))
		elif c is SbCycleControl:
			(c as SbCycleControl).set_text(value_text(k))
		elif c is SbSegmentedControl:
			var sg: SbSegmentedControl = c
			match k:
				"ambient_motion":
					sg.set_index(Settings.MOTIONS.find(Settings.ambient_motion))
				"text_speed":
					sg.set_index(Settings.TEXT_SPEEDS.find(Settings.text_speed))
				"screen_shake", "danger_warnings", "damage_flashes", "impact_pauses":
					sg.set_index(0 if bool(Settings.get(k)) else 1)


static func value_text(k: String) -> String:
	match k:
		"window_mode":
			return Sb.t("options.window." + Settings.window_mode)
		"graphics":
			return Settings.graphics.capitalize()
		"pixel_scale":
			return Sb.t("sidebar.settings.scale_auto") if Settings.pixel_scale == "auto" else Settings.pixel_scale + "×"
		"battle_animations":
			return Sb.t("sidebar.settings.anim." + Settings.battle_animations)
		"language":
			return Sb.t("sidebar.settings.lang." + Settings.language)
	return ""


## Pixel scale choices: auto, then 1× up to the largest that fits.
static func scale_options() -> Array[String]:
	var out: Array[String] = ["auto"]
	for i: int in range(1, Settings.largest_fit() + 1):
		out.append(str(i))
	return out


func cycle(k: String, d: int) -> void:
	var opts: Array[String] = []
	match k:
		"window_mode":
			opts = Settings.WINDOW_MODES
		"graphics":
			opts = Settings.GRAPHICS
		"pixel_scale":
			opts = scale_options()
		"battle_animations":
			opts = Settings.BATTLE_ANIMS
		"language":
			opts = Settings.LANGUAGES
	if opts.is_empty():
		return
	var i: int = maxi(0, opts.find(str(Settings.get(k))))
	Settings.set_value(k, opts[posmod(i + d, opts.size())])


## ←/→ on a row.
func change(k: String, d: int) -> void:
	var c: Control = rows[k].control if rows.has(k) else null
	if c is SbBlockSlider:
		(c as SbBlockSlider).step(d)
	elif c is SbSegmentedControl:
		(c as SbSegmentedControl).step(d)
	elif c is SbCycleControl:
		cycle(k, d)


func activate(k: String) -> void:
	match k:
		"restore":
			_restore()
		"quit":
			_quit()
		"back":
			if sidebar != null:
				sidebar.set_zone("nav")


func _restore() -> void:
	var d := ConfirmDialog.new(Sb.t("sidebar.settings.confirm_restore"), Data.text("confirm.yes"), Data.text("confirm.no"))
	Router.add_overlay(d)
	if await d.answered:
		Settings.reset_to_defaults()


func _quit() -> void:
	var d := ConfirmDialog.new(Sb.t("sidebar.settings.confirm_quit"), Data.text("confirm.yes"), Data.text("confirm.no"))
	Router.add_overlay(d)
	if await d.answered:
		if sidebar != null:
			sidebar.close()
		Router.close_overlays()
		Router.go({"title": true})


# --- focus -------------------------------------------------------------------------------

func focused_key() -> String:
	return order[focus_index] if focus_index < order.size() else ""


func focus_key(k: String) -> void:
	var i: int = order.find(k)
	if i < 0:
		return
	focus_index = i
	if sidebar != null and sidebar.zone != "panel":
		sidebar.set_zone("panel")
	_show_focus()


func enter_focus() -> void:
	super.enter_focus()
	_show_focus()


func leave_focus() -> void:
	super.leave_focus()
	_show_focus()


func _show_focus() -> void:
	var k: String = focused_key()
	for rk: String in rows:
		rows[rk].set_focused(has_focus_in and rk == k)
	for bk: String in buttons:
		var b: Button = buttons[bk]
		b.add_theme_color_override("font_color", Sb.c("gold_light") if has_focus_in and bk == k and bk != "back" else (Color("#15110A") if bk == "back" else (Color("#E8B4A8") if bk == "quit" else Sb.c("secondary"))))
		b.modulate = Color(1.15, 1.15, 1.15) if has_focus_in and bk == k else Color.WHITE
	if help_title != null:
		var hk: String = k if HELP.has(k) else "ambient_motion"
		var key: String = ("sidebar.settings.btn." if BUTTONS.has(hk) else "sidebar.settings.row.") + hk
		help_title.text = Sb.t(key).to_upper()
		help_text.text = Sb.tr_text(HELP[hk])


func handle(event: InputEvent) -> bool:
	var d: Vector2i = SidebarPanel.dir_of(event)
	var k: String = focused_key()
	if d.y != 0:
		focus_index = clampi(focus_index + d.y, 0, order.size() - 1)
		_show_focus()
		return true
	if d.x != 0:
		if BUTTONS.has(k):
			focus_index = clampi(focus_index + d.x, order.size() - BUTTONS.size(), order.size() - 1)
			_show_focus()
		else:
			change(k, d.x)
		return true
	if SidebarPanel.is_confirm(event):
		if BUTTONS.has(k):
			activate(k)
		else:
			change(k, 1)
		return true
	return false
