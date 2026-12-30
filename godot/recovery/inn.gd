extends Modal
## A paused overlay keeps both the physical tavern and the services map intact.
const RULES = preload("res://recovery/recovery.tres")
const GOLD := Color("#ebc279")
const IVORY := Color("#faeccf")
const DIM := Color("#bac1b3")
const GREEN := Color("#a3dfa5")
const GREETING := "You look as though death itself has been following you. A warm bed and a few quiet nights might persuade it to leave."
const HEALTHY := "You appear to be in good health, traveller. A room is still available should you wish to pass the night."
const ROOM := preload("res://assets/paint/manor_bedroom.png")
const SERIF := preload("res://assets/fonts/Crimson.ttf")

enum Page { TALK, RENT, CONFIRM, SLEEP, MORNING }
var page := Page.TALK
var quote: Dictionary
var receipts: Array[Dictionary] = []
var speech := ""
var options: Array[String] = []
var rects: Dictionary = {}
var selected := 0
var elapsed := 0.0
var clock := 0.0
var saved := true
var fire := AudioStreamPlayer.new()


func _init() -> void:
	super._init(Rect2(),0)
	panel.hide()
	process_mode = Node.PROCESS_MODE_ALWAYS


func open() -> void:
	if not Router.can_open_overlay() or not GameState.busy_reason.is_empty():
		free()
		return
	Router.get_tree().paused = true
	Router.add_overlay(self)


func _ready() -> void:
	quote = RULES.estimate(1)
	speech = HEALTHY if quote.needed == 0 else GREETING
	fire.stream = preload("res://recovery/hearth.wav")
	fire.bus = "Ambience"
	add_child(fire)
	fire.play()
	_set_page(Page.TALK)


func _set_page(next: Page) -> void:
	page = next
	elapsed = 0
	selected = 0
	rects.clear()
	options.clear()
	match page:
		Page.TALK: options.assign(["Rent a room","Rest until fully recovered","Accommodation prices","Local rumors","Leave"])
		Page.RENT: options.assign(["Rest","Full recovery","Cancel"])
		Page.CONFIRM: options.assign(["Confirm payment","Cancel"])
		Page.SLEEP: options.assign(["Skip"])
		Page.MORNING: options.assign(["Continue your journey"])
	queue_redraw()


func _process(delta: float) -> void:
	clock += delta * Settings.motion_level
	elapsed += delta
	if page == Page.SLEEP and elapsed >= receipts.size()*2.8:
		_set_page(Page.MORNING)
	queue_redraw()


func _allowed(key: String) -> bool:
	match key:
		"Rest", "Confirm payment": return quote.allowed and not receipts
		"Full recovery": return quote.needed > 0 and Campaign.silver() >= quote.needed * RULES.room_price
		"−": return quote.nights > 1
		"+": return quote.nights < quote.needed and Campaign.silver() >= (quote.nights+1)*RULES.room_price
	return true


func _change(n: int) -> void:
	if page == Page.RENT and _allowed("+" if n > 0 else "−"):
		quote = RULES.estimate(quote.nights+n)
		queue_redraw()


func _back() -> void:
	match page:
		Page.SLEEP: _set_page(Page.MORNING)
		Page.CONFIRM: _set_page(Page.RENT)
		Page.RENT: _set_page(Page.TALK)
		_:
			get_tree().paused = false
			if receipts and Router.current.has_method("refresh_party"):
				Router.current.refresh_party()
			close()


func choose(key: String) -> void:
	if is_queued_for_deletion() or not _allowed(key):
		return
	if page == Page.RENT and key in ["−","+"]:
		_change(1 if key == "+" else -1)
		return
	if key not in options:
		return
	match key:
		"Rent a room", "Rest until fully recovered":
			quote = RULES.estimate(1)
			if key == "Rest until fully recovered":
				if quote.needed == 0:
					speech = HEALTHY
					return
				var affordable: int = Campaign.silver()/RULES.room_price if RULES.room_price else quote.needed
				quote = RULES.estimate(clampi(affordable,1,quote.needed))
			_set_page(Page.RENT)
		"Accommodation prices":
			speech = "One room for the whole company costs %d silver per night. Each night restores %d%% of each guest’s maximum health." % [RULES.room_price,roundi(RULES.recovery_per_night*100)]
		"Local rumors":
			speech = "The ferryman leaves a lamp by the lake for his drowned sons. Last night, someone carried it home."
		"Rest", "Full recovery":
			if key == "Full recovery":
				quote = RULES.estimate(quote.needed)
			_set_page(Page.CONFIRM)
		"Confirm payment":
			receipts = RULES.book(quote)
			if receipts.is_empty():
				quote = RULES.estimate(1)
				_set_page(Page.RENT)
				return
			saved = Fx.capture_mode or SaveService.autosave() == OK
			_set_page(Page.SLEEP)
		_: _back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel") or event.is_action_pressed("menu"):
		_back()
	elif event.is_action_pressed("move_up",true):
		selected = posmod(selected-1,options.size())
	elif event.is_action_pressed("move_down",true):
		selected = (selected+1)%options.size()
	elif event.is_action_pressed("move_left",true):
		_change(-1)
	elif event.is_action_pressed("move_right",true):
		_change(1)
	elif event.is_action_pressed("confirm") or event.is_action_pressed("interact"):
		choose(options[selected])
	else:
		return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_back()
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		mouse_default_cursor_shape = CURSOR_ARROW
		for key: String in rects:
			if rects[key].has_point(event.position) and _allowed(key):
				mouse_default_cursor_shape = CURSOR_POINTING_HAND
				if key in options:
					selected = options.find(key)
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					choose(key)
				break


func _text(s: String, x: float, y: float, w: float, px := 30, color := IVORY, font: Font = SERIF) -> void:
	draw_string(font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER,w,px,color)


func _button(key: String, x: int, y: int, w: int) -> void:
	var r := Rect2(x,y,w,62)
	rects[key] = r
	var enabled := _allowed(key)
	var lit := enabled and (key == options[selected] or r.has_point(get_local_mouse_position()))
	draw_rect(r,Color("#593921") if lit else Color("#121415f0"))
	Panel9.frame(self,r,GOLD if lit else Color("#826338"),13)
	_text(key,x,y+41,w,31,GOLD if lit else (IVORY if enabled else Color("#817f78")))


func _frame(r: Rect2) -> void:
	draw_rect(r,Color("#080e11f3"))
	Panel9.frame(self,r,GOLD,48)


func _draw() -> void:
	rects.clear()
	draw_texture_rect(ROOM,Rect2(0,0,1920,1080),false)
	var halo := World2Fx.halo()
	var night := page == Page.SLEEP
	var dawn := page == Page.MORNING
	var phase := fmod(elapsed,2.8)/2.8
	var light := (.82+.09*sin(clock*9)+.06*sin(clock*13))*(1-phase*.65 if night else 1.0)
	draw_texture_rect(halo,Rect2(350,265,510,490),false,Color(1,.48,.12,light))
	draw_texture_rect(halo,Rect2(1220,170,490,470),false,Color(.42,.64,1,.28))
	if dawn:
		draw_texture_rect(halo,Rect2(750,-300,1390,1320),false,Color(1,.79,.43,.65))
	draw_rect(Rect2(0,0,1920,1080),Color(0,0,0,.1 if dawn else .24))
	if night or dawn:
		_sleep_panel(night)
		if night:
			var fade := maxf(0,1.0-minf(phase,1-phase)*7)
			draw_rect(Rect2(0,0,1920,1080),Color(0,0,0,fade*.94))
		return
	if page == Page.TALK:
		_frame(Rect2(950,105,803,870))
		_text("The Ashen Cup",970,219,763,60,GOLD,Palette.display())
		_text("ASHFORD    ·    INNKEEPER",970,269,763,23,DIM)
		var y := 345
		for line: String in DialogueLayout.wrap(speech,SERIF,33,677):
			_text(line,1006,y,691,33)
			y += 39
		for i: int in options.size():
			_button(options[i],1055,493+85*i,595)
	else:
		_booking()


func _booking() -> void:
	_frame(Rect2(238,76,1444,928))
	_text("The Ashen Cup",250,172,1420,58,GOLD,Palette.display())
	_text("ASHFORD     ·     %d%% RECOVERY PER NIGHT     ·     %d SILVER PER ROOM" % [roundi(RULES.recovery_per_night*100),RULES.room_price],250,226,1420,26,DIM)
	for i: int in quote.rows.size():
		var row: Dictionary = quote.rows[i]
		var y := 310+i*93
		var ratio: float = float(row.hp)/row.maximum
		_text(row.name,288,y,202,33,GOLD)
		_text("%d / %d HP   ·   %.1f%%" % [row.hp,row.maximum,100*ratio],500,y,329,28)
		draw_rect(Rect2(513,y+13,300,9),Color("#48292b"))
		draw_rect(Rect2(513,y+13,300*row.after/row.maximum,9),Color("#82ad82"))
		draw_rect(Rect2(513,y+13,300*ratio,9),Color("#cc4545"))
		_text("Healthy" if ratio >= 1 else ("Wounded" if ratio >= .5 else "Seriously wounded"),830,y,274,27,DIM)
		_text("+%d / night" % row.dose,1100,y,192,27)
		_text("→   %d / %d HP" % [row.after,row.maximum],1280,y,334,30,GREEN)
	draw_line(Vector2(315,645),Vector2(1605,645),Color("#997646"),2)
	_text("Full recovery   ·   %d nights   ·   %d silver" % [quote.needed,quote.needed*RULES.room_price],298,706,640,31,GOLD)
	_text("Purse   ·   %d silver" % Campaign.silver(),978,706,610,31,GOLD)
	if page == Page.CONFIRM:
		_text("Pay %d silver for %s and wake at dawn?" % [quote.cost,_duration(quote.nights)],255,805,1410,41)
		_button(options[0],485,881,445)
		_button(options[1],990,881,445)
		return
	_button("−",418,752,66)
	_text(_duration(quote.nights),490,796,246,36)
	_button("+",740,752,66)
	_text("Total   ·   %d silver" % quote.cost,940,796,660,38,IVORY)
	if not quote.allowed:
		_text("You cannot afford this stay.",260,850,1400,26,GOLD)
	elif quote.needed > quote.nights and not _allowed("Full recovery"):
		_text("Your purse covers a partial stay.",260,850,1400,26,DIM)
	for i: int in options.size():
		_button(options[i],330+i*427,881,400)


func _duration(n: int) -> String:
	return "1 night" if n == 1 else "%d nights" % n


func _sleep_panel(night: bool) -> void:
	var record := receipts[mini(int(elapsed/2.8),receipts.size()-1)] if night else receipts.back() as Dictionary
	var full: bool = quote.nights >= quote.needed
	var heading := "Night %d" % record.night if night else ("Fully recovered" if full else "Daybreak")
	_frame(Rect2(1110,222,710,636))
	_text(heading,1125,318,680,49,GOLD,Palette.display())
	var summary := "%s   ·   %d silver   ·   %s" % [_duration(quote.nights),quote.cost,GameState.clock_text()]
	_text("The warmth of the hearth eases your suffering." if night else summary,1125,383,680,29)
	for i: int in record.rows.size():
		var row: Dictionary = record.rows[i]
		var gain: int = row.gain if night else row.after-quote.rows[i].hp
		_text(row.name,1130,466+i*60,205,29)
		_text("+%d HP" % gain,1335,466+i*60,170,29,GREEN)
		_text("%d / %d HP" % [row.after,row.maximum],1510,466+i*60,259,29)
	if not saved:
		_text("Autosave failed. Save manually after leaving.",1125,710,680,25,GOLD)
	_button(options[0],1240,745,450)
