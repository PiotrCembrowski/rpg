class_name LocationPanel
extends Modal
## A location on the world map without an interior (Watcher's Keep, the ruins, the shrine…):
## its name and subtitle on a parchment banner like the map's, the examine text, and
## Rest (rest points), Shop (traders; a placeholder) and Leave.

signal rest_chosen

var location: Dictionary = {}
var actions: Array[String] = []
var list: ChoiceList


func _init(l: Dictionary) -> void:
	location = l
	actions = actions_for(l)
	var h: float = 300.0 + 56.0 * actions.size()
	super._init(Rect2(560, round((1080.0 - h) / 2.0), 800, h), 0.45)
	var banner := WorldUI.Parchment.new()
	banner.lines = [[str(l.get("name", "")), Palette.display(), 40, WorldUI.INK]]
	if l.has("subtitle"):
		banner.lines.append([str(l["subtitle"]), Palette.regular(), 18, WorldUI.INK_SUB])
	banner.padding = Vector4(28, 8, 28, 10)
	panel.add_child(banner)
	banner.fit()
	banner.position = Vector2(round((800 - banner.size.x) / 2.0), -banner.size.y / 2.0)
	var text := Label.new()
	text.text = str(l.get("examine", ""))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_override("font", Palette.regular())
	text.add_theme_font_size_override("font_size", 26)
	text.add_theme_color_override("font_color", Color("#DDD5C4"))
	text.position = Vector2(60, banner.size.y / 2.0 + 40)
	text.size = Vector2(680, 120)
	panel.add_child(text)
	list = ChoiceList.new()
	list.font_size = 32
	list.spacing = 56.0
	list.position = Vector2(110, h - 40 - 56.0 * actions.size())
	list.size = Vector2(420, 56.0 * actions.size())
	panel.add_child(list)
	var labels: Array[String] = []
	for a: String in actions:
		labels.append(Data.text("world2." + a))
	list.set_items(labels)
	list.chosen.connect(_on_chosen)
	list.cancelled.connect(close)


## Rest where `rest`, Shop where `shop`, always Leave.
static func actions_for(l: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if l.get("rest", false):
		out.append("rest")
	if l.get("shop", false):
		out.append("shop")
	out.append("leave")
	return out


func choose(action: String) -> void:
	var i: int = actions.find(action)
	if i >= 0:
		_on_chosen(i)


func _on_chosen(i: int) -> void:
	match actions[i]:
		"rest":
			close()
			rest_chosen.emit()
		"shop":
			# TODO(design): no shops yet; the trader is a placeholder.
			Toast.show_on(get_parent(), Data.text("world.shop_empty"))
		_:
			close()


## Esc closes the panel, not the pause menu behind it.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		close()
