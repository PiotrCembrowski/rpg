class_name GameOverPlace
extends Place
## Game Over (section 12.1): the party has fallen. Load last save, or back to the title.

var menu: ChoiceList


func enter(t: Dictionary) -> void:
	super.enter(t)
	GameState.busy_reason = ""
	make_stage(Vector2i(640, 360), Color("#050407"))
	# The arena, dark and still, behind the words.
	var bg := Sprite2D.new()
	bg.centered = false
	bg.texture = load("res://assets/battle/arena/graveyard_bg.png") as Texture2D
	bg.modulate = Color(0.32, 0.30, 0.36)
	stage.add_to_stage(bg)
	var vig := Sprite2D.new()
	vig.centered = false
	vig.texture = load("res://assets/battle/arena/vignette.png") as Texture2D
	stage.add_to_stage(vig)
	var title := Label.new()
	var ls := LabelSettings.new()
	ls.font = Palette.display()
	ls.font_size = 144
	ls.font_color = Color("#B5473A")
	ls.shadow_color = Color(0, 0, 0, 0.85)
	ls.shadow_offset = Vector2(6, 6)
	title.label_settings = ls
	title.text = Data.text("game_over.title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 300)
	title.size = Vector2(1920, 180)
	ui.add_child(title)
	var sub := Label.new()
	var ls2 := LabelSettings.new()
	ls2.font = Palette.regular()
	ls2.font_size = 30
	ls2.font_color = Color("#C8BFAE")
	sub.label_settings = ls2
	sub.text = Data.text("game_over.subtitle")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(0, 480)
	sub.size = Vector2(1920, 50)
	ui.add_child(sub)
	menu = ChoiceList.new()
	menu.font_size = 40
	menu.spacing = 60.0
	menu.position = Vector2(800, 640)
	var has_save: bool = not SaveService.latest_slot().is_empty()
	menu.set_items([Data.text("game_over.load"), Data.text("game_over.title_menu")], [has_save, true])
	menu.chosen.connect(_on_chosen)
	ui.add_child(menu)
	Audio.music("")


func allows_autosave() -> bool:
	return false


func allows_pause() -> bool:
	return false


func allows_save() -> bool:
	return false


func _on_chosen(i: int) -> void:
	if Router.busy:
		return
	if i == 0:
		var slot: String = SaveService.latest_slot()
		if not slot.is_empty() and SaveService.load(slot):
			Router.go(PlaceTargets.from_location(GameState.location))
	else:
		Router.go({"title": true})
