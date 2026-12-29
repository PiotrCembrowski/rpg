class_name LocationPanel
extends Modal
## A location on the world map without an interior (Watcher's Keep, the ruins, the shrine…):
## its name and subtitle in the atlas typeface, the examine text, and
## Rest (rest points), Shop (provisions) and Leave.

signal rest_chosen

var location: Dictionary = {}
var actions: Array[String] = []
var list: ChoiceList
var text: Label
var trading := false
const STOCK := ["health_potion","purification_elixir"]


func _init(l: Dictionary) -> void:
	location = l
	actions = actions_for(l)
	var h: float = 300.0 + 56.0 * actions.size()
	super._init(Rect2(560, round((1080.0 - h) / 2.0), 800, h), 0.45)
	World2Hud.inscription(panel,l.name,Rect2(15,18,770,55),Palette.display(),38,World2Hud.GOLD)
	World2Hud.inscription(panel,l.get("subtitle",""),Rect2(15,71,770,34),load("res://assets/fonts/CrimsonItalic.ttf"),26)
	text = Label.new()
	text.text = str(l.get("examine", ""))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_override("font", Palette.regular())
	text.add_theme_font_size_override("font_size", 26)
	text.add_theme_color_override("font_color", Color("#DDD5C4"))
	text.position = Vector2(60, 126)
	text.size = Vector2(680, 120)
	panel.add_child(text)
	list = ChoiceList.new()
	list.font_size = 32
	list.spacing = 56.0
	list.position = Vector2(110, h - 40 - 56.0 * actions.size())
	list.size = Vector2(600, 56.0 * actions.size())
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
	if trading:
		if i >= STOCK.size():
			close()
		else:
			text.text = "%s   ·   %d silver remaining" % [Campaign.buy(STOCK[i]), Campaign.silver()]
		return
	match actions[i]:
		"rest":
			close()
			rest_chosen.emit()
		"shop":
			trading = true
			text.text = "Road provisions   ·   %d silver" % Campaign.silver()
			var labels: Array[String] = []
			for item: String in STOCK:
				labels.append("%s   ·   %d silver" % [item.replace("_"," ").capitalize(),Campaign.PRICES[item]])
			labels.append(Data.text("world2.leave"))
			list.position.y = panel.size.y-40-56*labels.size()
			list.set_items(labels)
		_:
			close()


## Esc closes the panel, not the pause menu behind it.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		close()
