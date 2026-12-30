extends Control
var district: String
var active := false
const GOLD := Color("#ffd079")
const INK := Color("#270e19")


func _init(id: String, hint: String, at: Vector2, selected: bool, go: Callable) -> void:
	district = id
	active = selected
	position = at-Vector2(22,22)
	size = Vector2(44,44)
	tooltip_text = hint
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			go.call(id))


func _draw() -> void:
	draw_set_transform(Vector2(22,22))
	if district == "captain" or active:
		var diamond := PackedVector2Array([Vector2(-20,0),Vector2(0,-23),Vector2(20,0),Vector2(0,23)])
		draw_colored_polygon(diamond,GOLD)
		draw_colored_polygon(PackedVector2Array([Vector2(-16,0),Vector2(0,-18),Vector2(16,0),Vector2(0,18)]),INK)
	if district == "captain":
		draw_string(Palette.bold(),Vector2(-7,9),"?" if CityHunt.safe(GameState) else "!",0,-1,25,GOLD)
		return
	draw_circle(Vector2.ZERO,16,INK)
	draw_circle(Vector2.ZERO,14,Color("#801932"))
	var bone := Color("#ffd4ae")
	draw_circle(Vector2(0,-2),8,bone)
	draw_rect(Rect2(-5,2,10,7),bone)
	for x in [-3,3]:
		draw_circle(Vector2(x,-2),2.2,INK)
		draw_line(Vector2(x,6),Vector2(x,9),INK)
	draw_circle(Vector2(0,2),1.2,INK)
