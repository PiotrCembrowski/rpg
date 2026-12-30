extends Button
## An unobtrusive shortcut to the local map. In combat only the tally is shown.
var combat := false


func setup(parent: Control, fighting := false) -> void:
	combat = fighting
	parent.add_child(self)
	position = Vector2(1448,135) if combat else Vector2(1448,48)
	size = Vector2(420,58)
	focus_mode = Control.FOCUS_NONE
	if combat:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		pressed.connect(func(): Router.sidebar.open("map",{"tab":"local"}))
		tooltip_text = "Open the local map and choose a destination."
	add_theme_font_override("font",Palette.regular())
	add_theme_font_size_override("font_size",25)
	add_theme_color_override("font_color",Color("#efd6a4"))
	var border := StyleBoxFlat.new()
	border.bg_color = Color("#100e15dc")
	border.border_color = Color("#883644") if combat else Color("#8d7042")
	border.set_border_width_all(2)
	add_theme_stylebox_override("normal",border)
	GameState.changed.connect(update_progress)
	update_progress()


func update_progress() -> void:
	visible = not GameState.flag("ashford_safe")
	text = "The Restless Dead   ·   "+CityHunt.progress(GameState)
	if not combat:
		if not GameState.flag("ashford_accepted"):
			text = "The Restless Dead   ·   Find the Captain"
		elif CityHunt.safe(GameState):
			text = "Report to the Captain of the Watch"


func _draw() -> void:
	if not combat:
		return
	for side: int in [-1,1]:
		var d := Vector2(side,-1)
		var p := Vector2(37,29)
		draw_line(p-d*12,p+d*12,Color("#df5562"),4)
		draw_line(p-d*6-Vector2(1,side)*5,p-d*6+Vector2(1,side)*5,Color("#e9bf79"),3)
