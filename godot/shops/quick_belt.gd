extends Button
## Never spend a rare elixir automatically. Right-click to change the selected dose.
const DOSES := ["minor_healing","health_potion","greater_health_potion","superior_healing","restoration"]
var dose := ""
var cooldown := 0.0


func _ready() -> void:
	name = "Medicine"
	focus_mode = FOCUS_NONE
	position = Vector2(42,925) if Router.current is BakedScene or Router.current is FlatScene else Vector2(665,48)
	size = Vector2(164,76)
	expand_icon = true
	add_theme_constant_override("icon_max_width",62)
	add_theme_font_override("font",Palette.regular())
	add_theme_font_size_override("font_size",26)
	add_theme_color_override("font_color",Color("#ebc279"))
	pressed.connect(drink)
	GameState.changed.connect(refresh)
	refresh()


func refresh() -> void:
	if not GameState.has_item(dose):
		cycle()
	else:
		display()


func cycle() -> void:
	var index := DOSES.find(dose)
	dose = ""
	for offset: int in range(1,DOSES.size()+1):
		var id: String = DOSES[(index+offset)%DOSES.size()]
		if GameState.has_item(id):
			dose = id
			break
	display()


func display() -> void:
	icon = Apothecary.icon(dose if dose else "health_potion")
	var events := InputMap.action_get_events("quick_medicine")
	var key := OS.get_keycode_string(events[0].physical_keycode) if events and events[0] is InputEventKey else ""
	text = "%s  ×%d" % [key,GameState.inventory.get(dose,0)]
	tooltip_text = ItemBook.from_data().def(dose).name+" · Heal most injured ally\nRight click to switch" if dose else "No potions"


func _process(delta: float) -> void:
	cooldown = maxf(0,cooldown-delta)
	var place := Router.current
	visible = not Router.busy and GameState.busy_reason.is_empty() and place != null and place.allows_save()
	if visible and place.has_method("_modal_open"):
		visible = not place._modal_open()
	disabled = cooldown > 0 or dose.is_empty()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		cycle()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("quick_medicine"):
		get_viewport().set_input_as_handled()
		drink()


func drink() -> void:
	if disabled or Router.busy or not visible:
		return
	var target := {}
	var lowest := 1.0
	for hero: Dictionary in ItemsModel.hero_rows(dose,GameState.party,GameState.inventory):
		var ratio: float = float(hero.hp)/hero.max_hp
		if hero.on and hero.hp > 0 and ratio < lowest:
			target = hero
			lowest = ratio
	if target.is_empty():
		Toast.show_on(get_parent(),"No one needs healing.")
		return
	var used := dose
	var result := GameState.use_item(used,target.id)
	if result.ok:
		cooldown = 1.0
		disabled = true
		if Router.current.has_method("refresh_after_medicine"):
			Router.current.refresh_after_medicine()
		Audio.sfx("menu_confirm")
		preload("res://shops/heal_burst.gd").play(self,size/2,used)
		Toast.show_on(get_parent(),ItemsModel.result_text(target.name,result.events))
