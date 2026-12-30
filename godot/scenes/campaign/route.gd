extends Place
## The expedition atlas. Pins and the keyboard list issue the same commands.
const GOLD := Color("#e0bd79")
const IVORY := Color("#efe3cd")
const MUTED := Color("#b1a595")
const INK := Color("#101016")
const MAP_ORIGIN := Vector2(70, 166)
const GOODS := {
	"sun_blade":"Sunsteel sword", "yew_bow":"Yew longbow", "ash_pike":"Ash pike",
	"health_potion":"Health potion", "purification_elixir":"Purification elixir",
	"greater_health_potion":"Greater health potion", "smelling_salts":"Smelling salts",
}
var area: String
var page: String
var actions: Array[String] = []
var list: ChoiceList
var description: Label
var heading: Label
var pins: Dictionary = {}
var preview: Control
var overlay: Control


func enter(t: Dictionary) -> void:
	super.enter(t)
	area = t.campaign
	if not Campaign.accessible(area):
		area = "town"
	GameState.location = {"kind":"campaign","area":area,"name":Campaign.CHAPTERS[area][1]}
	_page(t.get("page", ""))


func _rect(pos: Vector2, dimensions: Vector2, color: Color) -> void:
	var r := ColorRect.new()
	r.position = pos
	r.size = dimensions
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(r)


func _text(content: String, x: int, y: int, px: int, color: Color, title := false) -> Label:
	var label := Label.new()
	label.position = Vector2(x, y)
	label.text = content
	label.add_theme_font_override("font", Palette.display() if title else Palette.regular())
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	overlay.add_child(label)
	return label


func _image(parent: Control, file: String, pos: Vector2, factor: int) -> void:
	var id := file.get_file().get_basename()
	var tex: Texture2D = load(file)
	var size := tex.get_size() * factor
	if file.contains("/portraits/"):
		tex = Paint.portrait(id, tex)
	elif file.contains("/sprites/"):
		tex = Paint.figure(id, tex)
	elif file.contains("/items/"):
		tex = Paint.icon(id,tex)
	Paint.place_image(parent,tex,Rect2(pos,size))


func _page(next: String, start := 0) -> void:
	if overlay:
		overlay.hide()
		overlay.queue_free()
	page = next
	actions.clear()
	pins.clear()
	overlay = Control.new()
	ui.add_child(overlay)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	if ui.has_node("Medicine"):
		ui.move_child(ui.get_node("Medicine"),-1)
	var chapter: Array = Campaign.CHAPTERS[area]
	var bg := Paint.place_image(overlay,Paint.sheet("title"),Rect2(0,0,1920,1080))
	bg.modulate = Color("#404955")
	_rect(Vector2.ZERO, Vector2(1920,1080), Color("#080d10af"))
	var panel := Panel9.new()
	panel.position = Vector2(1228,56)
	panel.size = Vector2(624,963)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(panel)
	var image := "town" if area == "ending" else area
	var map := Paint.cell("atlas",Paint.MAPS.find(image),2,3)
	var picture := Paint.place_image(overlay,map,Rect2(MAP_ORIGIN,Vector2(1120,720)))
	if area == "city" and Campaign.cleared("city"):
		var quiet := ShaderMaterial.new()
		quiet.shader = preload("res://shaders/aftermath.gdshader")
		picture.material = quiet
	var frame := Control.new()
	frame.position = MAP_ORIGIN
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func() -> void: Panel9.frame(frame, Rect2(-3,-3,1126,726),Color("#af8d56"),45))
	overlay.add_child(frame)
	_text("CHAPTER  " + chapter[0], 70, 36, 24, GOLD)
	_text(chapter[1], 68, 61, 63, IVORY, true)
	_text("Level %d     ·     %d silver" % [GameState.party.aldric.level, Campaign.silver()], 856, 97, 28, GOLD)
	_party()
	var objective := _text("", 1276, 883, 23, MUTED)
	objective.size = Vector2(526,128)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.text = chapter[2]
	if Campaign.DISTRICTS.has(area) and Campaign.cleared(area):
		objective.text = {
			"town":"The city gate is open. Leave for Splitwood when you are ready.",
			"wood":"The road is open. Bellhaven is burning.",
			"city":"The last fire is out. The watch opens the north gate for you.",
			"village":"All three lanes are safe. The villagers can go home.",
			"house":"The curse has lifted.",
		}[area]
	elif area == "ending":
		objective.text = "The end"
	elif area == "house":
		objective.text = "Level 7-8 recommended. The basement seal binds the stair to the second floor."
	heading = _text("", 1276, 90, 36, GOLD, true)
	description = _text("", 1276, 164, 28, IVORY)
	description.size = Vector2(536,170)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview = Control.new()
	overlay.add_child(preview)
	_rect(Vector2(1276,469), Vector2(526,2), Color("#655035"))
	list = ChoiceList.new()
	list.position = Vector2(1300,493)
	list.size.x = 530
	list.spacing = 54
	list.font_size = 30
	list.col_normal = Color("#d0c7b7")
	list.col_selected = Color("#ffda8b")
	overlay.add_child(list)
	var labels: Array[String] = []
	var enabled: Array[bool] = []
	for row: Array in _rows():
		actions.append(row[0])
		labels.append(row[1])
		enabled.append(row.size() < 3 or row[2])
	# Once one route is safe, highlight onward travel. The other route stays playable.
	if page.is_empty() and area in ["town", "wood", "city"] and Campaign.cleared(area):
		start = actions.find({"town":"wood", "wood":"city", "city":"fork"}[area])
	list.set_items(labels, enabled, start)
	list.selection_changed.connect(_focus)
	list.chosen.connect(_choose)
	list.cancelled.connect(_cancel)
	_focus(list.selected)
	_text("Up / Down   Choose       Enter   Confirm       Esc   Menu       Tab   Journal       M   World", 70, 1026, 24, MUTED)


func refresh_party() -> void:
	_page(page,list.selected)


func _party() -> void:
	var x := 70
	for hero: Combatant in BattleState.for_party(GameState.party).heroes():
		_image(overlay, "res://assets/battle/portraits/%s.png" % hero.id, Vector2(x,923), 3)
		_text(hero.name, x+85, 914, 27, IVORY)
		_text("%d / %d" % [hero.hp, hero.max_hp], x+85, 945, 23, MUTED)
		_rect(Vector2(x+85,982), Vector2(158,7), Color("#39272c"))
		_rect(Vector2(x+85,982), Vector2(158*hero.hp_ratio(),7), Color("#aa544e"))
		x += 285


func _rows() -> Array:
	var rows := []
	if page == "services":
		if area == "city":
			_shop_pin(Vector2(281,197))
		if area == "town":
			_pin("home",Vector2(202,137),"Home",true)
			_pin("forge",Vector2(294,174),"Weapons",true)
			_pin("rest",Vector2(92,208),"Inn",true)
			_pin("water",Vector2(150,301),"Church",true)
			_shop_pin(Vector2(331,252))
			rows = [["rest","Ashen Cup  ·  Rooms"],["forge","Weapon shop"],["elixirs","Apothecary"],
				["water","Church  ·  Holy water"],["home","Aldric's home"],["walk","Walk through Ashford"]]
		else:
			rows = [["rest","Chapel  ·  Rest"],["water","Chapel  ·  Holy water"],["forge","Armoury"],["elixirs","Apothecary"]]
		return rows + [["back","Return to the roads"]]
	if page in ["forge","elixirs"]:
		for id: String in GOODS:
			if Campaign.WEAPONS.has(id) != (page == "forge"):
				continue
			var owned: bool = page == "forge" and id in GameState.party[Campaign.WEAPONS[id]].equipment
			var price := "Equipped" if owned else "%d silver" % Campaign.PRICES[id]
			rows.append([id, GOODS[id] + "  ·  " + price, not owned])
		return rows + [["services","Back to services"]]
	for id: String in Campaign.DISTRICTS.get(area, []):
		var fight: Dictionary = Campaign.FIGHTS[id]
		var open := Campaign.available(id)
		var status := "" if open else ("  ·  Clear" if Campaign.won(id) else "  ·  Locked")
		if open:
			_patrol(fight)
		_pin(id, fight.at, fight.title, open)
		rows.append([id, fight.title + status, open])
	match area:
		"town":
			rows.append(["services","Town services"])
			rows.append(["wood","Leave for Splitwood", Campaign.cleared(area)])
		"wood":
			rows.append(["city","Enter Bellhaven", Campaign.cleared(area)])
			rows.append(["town","Back to Ashford"])
			rows.append(["world","Explore the world on foot"])
		"city":
			rows.append(["services","Chapel and shops"])
			rows.append(["fork","Take the north road", Campaign.cleared(area)])
			rows.append(["wood","Back to Splitwood"])
		"fork":
			_pin("house", Vector2(446,122), "Morlaine", true)
			_pin("village", Vector2(402,294), "Hollow End", true)
			rows = [["house","Morlaine House  ·  Lv 7-8"],["village","Hollow End  ·  Optional"],["city","Back to Bellhaven"]]
		"village":
			_shop_pin(Vector2(366,268))
			rows.append(["elixirs","Hollow End Herb House"])
			rows.append(["fork","Return to the fork"])
		"house":
			if Campaign.won("foyer"):
				rows.append(["explore","Explore the manor"])
			rows.append(["fork","Return to the fork"])
		"ending":
			rows = [["title","Return to title"]]
	return rows


## Small patrols travel between the pin and its approach. Stop once the district is safe.
func _patrol(fight: Dictionary) -> void:
	var at: Vector2 = MAP_ORIGIN + fight.at * 2
	var enemy: String = fight.party[0]
	var roles := [enemy]
	if area == "city":
		roles.append("boy")
	for i in roles.size():
		var marker := Sprite2D.new()
		marker.texture = Paint.figure(roles[i])
		marker.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		marker.scale = Vector2.ONE * (64.0 if i == 0 else 48.0) / marker.texture.get_size()
		marker.position = at + Vector2(-32 + 58*i, -56)
		overlay.add_child(marker)
		if Fx.capture_mode or Settings.motion_level == 0:
			continue
		var patrol := marker.create_tween().set_loops()
		var step := Vector2(48 * Settings.motion_level, 0)
		patrol.tween_property(marker, "position", marker.position + step, 2.4)
		patrol.tween_callback(marker.set_flip_h.bind(true))
		patrol.tween_property(marker, "position", marker.position, 2.4)
		patrol.tween_callback(marker.set_flip_h.bind(false))


func _shop_pin(at: Vector2) -> void:
	var shop := Apothecary.at(area)
	var pos := MAP_ORIGIN+at*2
	shop.figure(overlay,Rect2(pos-Vector2(71,143),Vector2(142,142)),true)
	_pin("elixirs",at,shop.title,true)
	shop.pin(overlay,pos+Vector2(78,-83),func(): _choose(actions.find("elixirs")))


func _pin(id: String, at: Vector2, title: String, active: bool) -> void:
	var pin := Button.new()
	pin.text = title
	pin.disabled = not active
	pin.focus_mode = Control.FOCUS_NONE
	pin.add_theme_font_override("font", Palette.regular())
	pin.add_theme_font_size_override("font_size", 25)
	pin.add_theme_color_override("font_disabled_color", Color("#a3c6ae") if Campaign.won(id) else MUTED)
	pin.add_theme_color_override("font_color", IVORY)
	for state: String in ["normal","disabled","hover","pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#121018ee")
		style.border_color = GOLD if state in ["hover","pressed"] else Color("#876a4a")
		style.set_border_width_all(2)
		style.content_margin_left = 14
		style.content_margin_right = 14
		pin.add_theme_stylebox_override(state,style)
	overlay.add_child(pin)
	pin.size = Vector2(0,46)
	pin.position = (MAP_ORIGIN + at*2 - pin.size/2).round()
	pin.mouse_entered.connect(func() -> void: list.select(actions.find(id)))
	pin.pressed.connect(func() -> void: _choose(actions.find(id)))
	pins[id] = pin


func _focus(index: int) -> void:
	var id := actions[index]
	var chapter: Array = Campaign.CHAPTERS[area]
	for key: String in pins:
		pins[key].self_modulate = Color(1.45,1.3,1) if key == id else Color.WHITE
	for c: Node in preview.get_children():
		c.queue_free()
	heading.text = list.items[index].split("  ·")[0]
	description.text = "Follow the road with the company."
	if Campaign.FIGHTS.has(id):
		var f: Dictionary = Campaign.FIGHTS[id]
		description.text = f.text
		var x: int = 1540 - 64 * f.party.size()
		for enemy: String in f.party:
			Paint.place_image(preview,Paint.figure(enemy),Rect2(x,317,128,128))
			x += 128
	elif GOODS.has(id):
		if Campaign.WEAPONS.has(id):
			Paint.place_image(preview,Paint.icon(id),Rect2(1492,335,106,106))
			description.text = "Equip %s immediately. Adds 8 attack." % str(Campaign.WEAPONS[id]).capitalize()
		else:
			description.text = "In your pack: %d. Use from Items or during battle." % GameState.inventory.get(id, 0)
			_image(preview,"res://assets/items/%s.png" % id, Vector2(1492,335),6)
	elif id == "village":
		description.text = "The cottages are safe." if Campaign.cleared("village") else "No watchmen. No walls. Help the villagers and gain experience before the mansion."
	elif id == "house":
		description.text = "The Count's guard will overwhelm an inexperienced party. Reach level 7 or 8 by saving Hollow End or clearing roads you passed by."
	elif id == "fork" and area == "village" and Campaign.cleared(area):
		description.text = "One by one the shutters open. A child in a red cap waves until the trees hide him."
	elif id == "title":
		heading.text = "Dawn in Ashford"
		description.text = chapter[2] + " " + ("Hollow End sends its children to ring the chapel bell." if Campaign.cleared("village") else "No bells answer from Hollow End.")
	elif id == "forge":
		description.text = "Silver buys one permanent weapon upgrade for each of the three fighters."
	elif id == "elixirs":
		var shop := Apothecary.at(area)
		description.text = shop.merchant+"   ·   Medicines, remedies and trade."
		Paint.place_image(preview,Apothecary.icon("mortar"),Rect2(1492,335,106,106))
	elif id == "services":
		description.text = "Rest, buy equipment or replenish your holy water. Each victory earns %d silver." % Campaign.REWARD
	elif id == "city" and area == "wood":
		description.text = "A girl runs out through the gate. 'They are climbing out of the wells! Please, my brothers are still in there.'"
	elif id == "fork" and area == "city":
		description.text = "A watchman holds out a broken chain. 'They all wore one of these. See the crest? Morlaine.'"
	elif id == "walk":
		description.text = "Explore the streets on foot. Press R to return." if GameState.flag("ashford_safe") else "The Restless Dead  ·  Find the Captain by the bridge. Open the local map to follow the gold diamond."
	elif id == "home":
		description.text = "Return to the council hall." if GameState.flag("home_supplies") else "Your household has left two greater health potions at the council hall."
	elif id == "water":
		description.text = "Refill holy water at the font. You carry %d of 20." % GameState.inventory.get("holy_water",0)
	elif id == "rest" and area == "town":
		description.text = "Rent a room for the company. The innkeeper will estimate your stay before you pay."
	elif id == "rest":
		description.text = "Sleep until morning and restore the whole company to full health."
	elif id == "world":
		description.text = "Scout the region and fight roaming monsters for experience. Return to Ashford or Morlaine to rejoin the expedition."


func _cancel() -> void:
	if page.is_empty():
		Router.open_pause()
	else:
		_page("" if page == "services" else "services")


func _choose(index: int) -> void:
	if Router.busy or index < 0 or not list.enabled[index]:
		return
	var id := actions[index]
	if Campaign.available(id):
		Router.go(Campaign.encounter(id, area))
		return
	if Campaign.accessible(id):
		Router.go({"campaign":id})
		return
	var message := ""
	match id:
		"back": _page("")
		"elixirs": Router.go({"shop":area,"back":{"campaign":area,"page":page}})
		"services","forge": _page(id)
		"rest":
			if area == "town":
				preload("res://recovery/inn.gd").new().open()
				return
			GameState.rest_until_morning()
			message = "The company is fully rested."
		"water":
			var n := GameState.give_item("holy_water", 20)
			message = "Holy water refilled." if n else "Your flasks are full."
		"home":
			if not GameState.flag("home_supplies"):
				GameState.give_item("greater_health_potion", 2)
				GameState.set_flag("home_supplies")
			Router.go({"scene":"council","spawn":"door"})
		"walk": Router.go({"scene":"ashford","spawn":"start"})
		"world": Router.go(WorldScene.expedition({"campaign":area}))
		"explore": Router.go({"manor":"G1"})
		"title": Router.go({"title":true})
		_:
			if GOODS.has(id):
				message = Campaign.buy(id)
	if not message.is_empty():
		_page(page,index)
		Toast.show_on(ui,message)
		if not Fx.capture_mode:
			SaveService.autosave()

func _unhandled_input(event: InputEvent) -> void:
	if area != "ending" and not Router.busy and event.is_action_pressed("map"):
		get_viewport().set_input_as_handled()
		Router.go(WorldScene.expedition({"campaign":area}))
