extends Place
## Title screen: a 320×180 stage (6× at 1080p) with the background, the four heroes and
## drifting ash; the title, tagline and menu in the UI layer at legacy logical ×6.

const STAGE := Vector2i(320, 180)
const U: float = 6.0  # UI units per logical title pixel

var menu: ChoiceList
var hint: Label
var _ash: TitleAsh
var _modal_open: bool = false


func enter(t: Dictionary) -> void:
	super.enter(t)
	GameState.busy_reason = ""
	var back := ColorRect.new()
	back.color = Palette.c("title_bg")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_layer.add_child(back)
	make_stage(STAGE, Palette.c("title_bg"))
	_build_scene()
	_build_ui()


func allows_autosave() -> bool:
	return false


func allows_pause() -> bool:
	return false


func allows_save() -> bool:
	return false


func freeze_for_capture() -> void:
	if _ash != null:
		_ash.frozen = true


func _build_scene() -> void:
	var hd: Dictionary = Data.doc("heroes")
	var bg := Sprite2D.new()
	bg.centered = false
	bg.texture = load("res://assets/ui/title_bg.png")
	stage.add_to_stage(bg)
	var shadows := TitleShadows.new()
	stage.add_to_stage(shadows)
	for id: Variant in hd.get("titleScreen", {}).get("drawOrder", []):
		var h: Dictionary = Data.hero(str(id))
		var pos := Vector2i(int(h["titleScreen"]["x"]), int(h["titleScreen"]["y"]))
		shadows.feet.append(pos)
		var spr := Sprite2D.new()
		spr.centered = false
		spr.texture = load(str(h["file"]))
		spr.position = Vector2(pos)
		stage.add_to_stage(spr)
	_ash = TitleAsh.new()
	_ash.frozen = Fx.capture_mode
	stage.add_to_stage(_ash)


func _build_ui() -> void:
	var display: Font = Palette.display()
	var lines: Array[String] = [Data.text("title.line1"), Data.text("title.line2")]
	for i: int in lines.size():
		for pass_i: int in 2:  # hard shadow first, then the ivory text
			var l := Label.new()
			l.text = lines[i]
			l.add_theme_font_override("font", display)
			l.add_theme_font_size_override("font_size", 168)
			l.add_theme_color_override("font_color", Palette.c("blood_shadow") if pass_i == 0 else Palette.c("ivory"))
			var off: float = 6.0 if pass_i == 0 else 0.0
			l.position = Vector2(22 * U + off, 25 * U + i * 28 * U - 34 + off)
			ui.add_child(l)
	var tag := Label.new()
	tag.text = Data.text("title.tagline")
	tag.add_theme_font_size_override("font_size", 32)
	tag.add_theme_color_override("font_color", Palette.c("gold"))
	tag.add_theme_constant_override("outline_size", 0)
	var fv := FontVariation.new()
	fv.base_font = Palette.regular()
	fv.spacing_glyph = 6
	tag.add_theme_font_override("font", fv)
	tag.position = Vector2(22 * U, 86 * U)
	ui.add_child(tag)
	menu = ChoiceList.new()
	menu.cursor_style = "cross"
	menu.unit = U
	menu.font_size = 64
	menu.spacing = 13 * U
	menu.position = Vector2(22 * U, 107 * U - 13 * U / 2.0)
	menu.size = Vector2(560, 13 * U * 3)
	ui.add_child(menu)
	var labels: Array[String] = [Data.text("menu.new_game"), Data.text("menu.load_game"), Data.text("menu.options")]
	var has_save: bool = SaveService.has_any_save()
	menu.set_items(labels, [true, has_save, true], 1 if has_save else 0)
	menu.chosen.connect(_on_chosen)
	var ver := Label.new()
	ver.text = "v" + str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	ver.add_theme_font_size_override("font_size", 24)
	ver.add_theme_color_override("font_color", Palette.c("footer"))
	ver.position = Vector2(23 * U, 171 * U - 18)
	ui.add_child(ver)
	hint = Label.new()
	hint.text = Data.text("title.hint")
	hint.add_theme_font_size_override("font_size", 24)
	hint.add_theme_color_override("font_color", Palette.c("footer"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.position = Vector2(1920 - 23 * U - 600, 6 * U)
	hint.size = Vector2(600, 40)
	ui.add_child(hint)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		hint.visible = false
	elif event is InputEventKey or event is InputEventJoypadButton:
		hint.visible = true


func _on_chosen(i: int) -> void:
	if _modal_open or Router.busy:
		return
	match i:
		0:
			_new_game()
		1:
			_open_modal(SlotPicker.new("load"))
		2:
			_open_modal(OptionsMenu.new())


func _open_modal(m: Modal) -> void:
	_modal_open = true
	menu.active = false
	ui.add_child(m)
	if m is SlotPicker:
		(m as SlotPicker).picked.connect(_load_slot)
	await m.closed
	_modal_open = false
	menu.active = true
	menu.queue_redraw()


func _new_game() -> void:
	if SaveService.has_any_save():
		_modal_open = true
		menu.active = false
		var yes: bool = await ConfirmDialog.ask(ui, Data.text("confirm.new_game"))
		_modal_open = false
		menu.active = true
		menu.queue_redraw()
		if not yes:
			return
	GameState.reset()
	Router.go({"scene": "chapel_square", "cutscene": "prologue_chapel"})


func _load_slot(slot: String) -> void:
	if SaveService.load(slot):
		Router.go(PlaceTargets.from_location(GameState.location))
