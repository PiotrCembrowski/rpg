extends Button
## An always-visible route back from free exploration, with a shortcut for the local service.
var destination: Dictionary


func setup(place: Place, area: String, local := "") -> void:
	destination = {"campaign":area}
	text = "R   ·   Campaign map"
	match local:
		"storeroom":
			text = "R   ·   Weapon shop"
			destination.page = "forge"
		"herbalist":
			text = "R   ·   Apothecary"
			destination = {"shop":"town","back":{"scene":"herbalist","spawn":"door"}}
		"tavern", "chapel":
			text = "R   ·   Town services"
			destination.page = "services"
	place.ui.add_child(self)
	position = Vector2(70, 48)
	size = Vector2(320,62)
	focus_mode = Control.FOCUS_NONE
	add_theme_font_override("font", Palette.regular())
	add_theme_font_size_override("font_size", 27)
	add_theme_color_override("font_color", Color("#e0bd79"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#101016ee")
	style.set_border_width_all(2)
	style.border_color = Color("#957346")
	add_theme_stylebox_override("normal",style)
	pressed.connect(_travel)


func _travel() -> void:
	if not Router.can_open_overlay() or not GameState.busy_reason.is_empty():
		return
	for node: Node in get_parent().get_children():
		if node is Modal or node is DialogueView:
			return
	Router.go(destination)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_R and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		_travel()
