extends Modal

const INTRO := "Three nights ago, my lord, the dead began climbing from their graves. We thought it was the cemetery alone. Then the fishermen saw their drowned companions walking along the shore.\n\nNow there are skeletons at the forest edge, even in the children’s park. My men are stretched thin guarding the gates. Help us reclaim our streets, and you shall be rewarded."
const PAY := "%d EXP   ·   %d silver   ·   +10 Ashford reputation\n3 healing potions and 2 holy waters" % [CityHunt.XP,CityHunt.PAY]
const THANKS := "Fifteen of them… and you still stand before me. The cemetery is silent again. Our fishermen can return to the water, and our people may finally walk the streets without fear.\n\nYou’ve earned the gratitude of Ashford. But I fear this is only the beginning. Something has awakened beyond our walls."
var speech := Label.new()
var choices := ChoiceList.new()
var liberated := false


func _init() -> void:
	super._init(Rect2(318,120,1284,840),0.65,"The Restless Dead")
	process_mode = Node.PROCESS_MODE_ALWAYS


func open() -> void:
	if not Router.can_open_overlay() or not GameState.busy_reason.is_empty():
		free()
		return
	Router.get_tree().paused = true
	Router.add_overlay(self)


func _ready() -> void:
	Paint.place_image(panel,Paint.figure("watchman"),Rect2(-48,182,460,460))
	var heading := Label.new()
	heading.position = Vector2(365,126)
	heading.text = "CAPTAIN OF THE WATCH     /     ASHFORD     ·     LEVEL 1–3"
	heading.add_theme_color_override("font_color",Color("#dfba77"))
	heading.add_theme_font_size_override("font_size",24)
	panel.add_child(heading)
	speech.position = Vector2(365,186)
	speech.size = Vector2(850,318)
	speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech.add_theme_font_size_override("font_size",29)
	speech.add_theme_font_override("font",preload("res://assets/fonts/Crimson.ttf"))
	panel.add_child(speech)
	choices.position = Vector2(385,555)
	choices.size = Vector2(830,260)
	choices.font_size = 30
	choices.spacing = 51
	panel.add_child(choices)
	choices.chosen.connect(choose)
	choices.cancelled.connect(leave)
	if GameState.flag("ashford_safe"):
		CityHunt.collect()
		speech.text = "Our streets are quiet again, my lord. May the bells ring only for the living."
		finish()
	elif GameState.flag("ashford_accepted"):
		briefing()
	else:
		speech.text = INTRO
		choices.set_items(["I will cleanse the city.","Where have the creatures been seen?","What reward are you offering?","What caused the dead to rise?","I need more time."])


func briefing() -> void:
	if CityHunt.safe(GameState):
		speech.text = "The bells have fallen silent. What news of the dead?"
		choices.set_items(["Ashford is safe.","Leave"])
	else:
		speech.text = "The watch has marked your local map. Select a skull to follow the road.\n"
		for z: HuntTerritory in CityHunt.ZONES.values():
			speech.text += "\n"+z.title+"    "+z.count(GameState)
		speech.text += "\nUndead eliminated    "+CityHunt.progress(GameState)
		choices.set_items(["Leave"])


func choose(index: int) -> void:
	match choices.items[index]:
		"I will cleanse the city.":
			CityHunt.accept()
			SaveService.autosave()
			briefing()
		"Where have the creatures been seen?":
			speech.text = "Cross the bridge for the cemetery. Take the path past the first graves to reach the crypt. Follow the road east for the pond and the park. The forest patrol disappeared west of the hall."
		"What reward are you offering?":
			speech.text = "From the watch treasury, once all five districts are safe.\n\n"+PAY
		"What caused the dead to rise?":
			speech.text = "One of our gravediggers saw a light from Morlaine House. By morning every coffin he’d buried that week was empty."
		"Ashford is safe.":
			if CityHunt.claim():
				liberated = true
				speech.text = THANKS+"\n"+PAY
				choices.position.y = 700
				choices.size.y = 62
				finish()
		_:
			leave()


func finish() -> void:
	if GameState.flags.get("watch_supplies",{}):
		speech.text += "\nYour pack is full. I’ll hold the rest for you."
	SaveService.autosave()
	choices.set_items(["Leave"])


func leave() -> void:
	get_tree().paused = false
	close()
	if liberated:
		var card := Label.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.text = "A S H F O R D\nTHE CITY IS SAFE\nThe restless dead have fallen. A fragile peace has returned."
		card.position = Vector2(420,170)
		card.size = Vector2(1080,180)
		card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		card.add_theme_color_override("font_color",Color("#f2d394"))
		card.add_theme_font_size_override("font_size",32)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#110e10db")
		card.add_theme_stylebox_override("normal",style)
		Router.current.ui.add_child(card)
		card.modulate.a = 0
		var tween := card.create_tween()
		tween.tween_property(card,"modulate:a",1.0,0.65)
		tween.tween_interval(3)
		tween.tween_property(card,"modulate:a",0.0,0.8)
		tween.tween_callback(card.queue_free)
