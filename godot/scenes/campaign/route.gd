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
	var art := TextureRect.new()
	art.texture = load(file)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.position = pos
	art.scale = Vector2.ONE * factor
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)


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
	var chapter: Array = Campaign.CHAPTERS[area]
	_rect(Vector2.ZERO, Vector2(1920,1080), INK)
	_rect(Vector2(1228,56), Vector2(624,963), Color("#1b191e"))
	_rect(Vector2(1228,56), Vector2(624,3), GOLD)
	_rect(MAP_ORIGIN - Vector2.ONE * 3, Vector2(1126,726), Color("#92764e"))
	var image := "town" if area == "ending" else area
	if area == "city" and Campaign.cleared("city"):
		image = "city_safe"
	_image(overlay, "res://assets/campaign/%s.png" % image, MAP_ORIGIN, 2)
	_text("CHAPTER  " + chapter[0], 70, 36, 24, GOLD)
	_text(chapter[1], 68, 61, 76, IVORY, true)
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
	heading = _text("", 1276, 90, 50, GOLD, true)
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
	_text("Up / Down   Choose       Enter   Confirm       Esc   Menu       Tab   Journal", 70, 1026, 24, MUTED)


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
		if area == "town":
			_pin("home",Vector2(202,137),"Home",true)
			_pin("forge",Vector2(294,174),"Weapons",true)
			_pin("rest",Vector2(92,208),"Inn",true)
			_pin("water",Vector2(150,301),"Church",true)
			_pin("elixirs",Vector2(284,238),"Apothecary",true)
			rows = [["rest","Ashen Cup  ·  Rest"],["forge","Weapon shop"],["elixirs","Apothecary"],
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
	var files: Array = [Data.battle_sprites().sprites[enemy].file]
	if area == "city":
		files.append("res://assets/sprites/npc/npc_boy.png")
	for i in files.size():
		var marker := Sprite2D.new()
		marker.texture = load(files[i])
		marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		marker.scale = Vector2.ONE * (0.5 if i == 0 else 0.8)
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
			var art: Dictionary = Data.battle_sprites().sprites[enemy]
			_image(preview, art.file, Vector2(x,317), 1)
			x += 128
	elif GOODS.has(id):
		if Campaign.WEAPONS.has(id):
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
		description.text = "The apothecary sells healing draughts, purification elixirs and smelling salts."
	elif id == "services":
		description.text = "Rest, buy equipment or replenish your holy water. Each victory earns %d silver." % Campaign.REWARD
	elif id == "city" and area == "wood":
		description.text = "A girl runs out through the gate. 'They are climbing out of the wells! Please, my brothers are still in there.'"
	elif id == "fork" and area == "city":
		description.text = "A watchman holds out a broken chain. 'They all wore one of these. See the crest? Morlaine.'"
	elif id == "walk":
		description.text = "Explore the streets on foot. Press R to return to the campaign map."
	elif id == "home":
		description.text = "Return to the council hall." if GameState.flag("home_supplies") else "Your household has left two greater health potions at the council hall."
	elif id == "water":
		description.text = "Refill holy water at the font. You carry %d of 20." % GameState.inventory.get("holy_water",0)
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
		"services","forge","elixirs": _page(id)
		"rest":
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
		"world": Router.go({"world":{"spawn":"ashford_gate_east"}})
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
