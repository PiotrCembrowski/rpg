class_name MerchantPanel
extends Control

const GOLD := Color("#ebc279")
const IVORY := Color("#faeccf")
const DIM := Color("#b1b8aa")
const MODES := ["Buy","Sell","Buy back"]
const FILTERS := ["All","Restoratives","Remedies"]
const REMEDIES := ["blood_purifier","plague_remedy","antidote","holy_water","purification_elixir","smelling_salts"]
const TALK := ["Browse medicines","Sell supplies","Local rumors","Supernatural diseases","Leave"]
var shop: Apothecary
var book := ItemBook.from_data()
var talking := true
var mode := "Buy"
var category := "All"
var row := 0
var qty := 1
var items: Array[String] = []
var feedback := ""
var buttons: Dictionary = {}
var hovered := ""
var closing := false
var serif := preload("res://assets/fonts/Crimson.ttf")


func _init(data: Apothecary) -> void:
	shop = data
	feedback = shop.greeting
	set_anchors_preset(PRESET_FULL_RECT)


func _ready() -> void:
	shop.figure(self,Rect2(235,95,156,131),false,true)
	modulate.a = 0
	create_tween().tween_property(self,"modulate:a",1.0,0.17*Settings.motion_level)


func refresh() -> void:
	items.clear()
	for id: String in shop.prices:
		if mode == "Buy" and not shop.available(id):
			continue
		if mode != "Buy" and shop.left(id,mode) <= 0:
			continue
		if category != "All" and (id in REMEDIES) != (category == "Remedies"):
			continue
		items.append(id)
	row = clampi(row,0,maxi(0,items.size()-1))
	qty = 1
	queue_redraw()


func transact() -> void:
	if items.is_empty():
		return
	var id := items[row]
	feedback = shop.trade(id,mode,qty)
	if feedback == "":
		feedback = "%s   × %d   ·   %s" % [book.def(id).name,qty,"Sold" if mode == "Sell" else "Purchased"]
		Audio.sfx("menu_confirm")
		refresh()
		if Router.current != null and Router.current.allows_save() and not Fx.capture_mode:
			SaveService.autosave()
	queue_redraw()


func back() -> void:
	if not talking:
		talking = true
		feedback = shop.greeting
		row = 0
		queue_redraw()
		return
	closing = true
	var tween := create_tween()
	tween.tween_property(self,"modulate:a",0.0,0.14*Settings.motion_level)
	tween.tween_callback(queue_free)


func choose(key: String) -> void:
	if closing or key == "":
		return
	if key == "Leave" or key == "Back":
		back()
		return
	if key == "Local rumors" or key == "Supernatural diseases":
		feedback = shop.rumor if key == "Local rumors" else shop.disease
		row = TALK.find(key)
	elif key in MODES or key in FILTERS or key in TALK:
		if key in FILTERS:
			category = key
		else:
			mode = key if key in MODES else ("Sell" if key == TALK[1] else "Buy")
			category = "All"
		talking = false
		row = 0
		feedback = ""
		refresh()
	elif key == "Trade":
		transact()
	elif key.begins_with("row"):
		row = int(key.substr(3))
		qty = 1
		feedback = ""
	elif not items.is_empty():
		qty = maxi(1,shop.limit(items[row],mode)) if key == "Max" else clampi(qty+(1 if key=="+" else -1),1,book.max_stack(items[row]))
		feedback = ""
	queue_redraw()


func step(n: int) -> void:
	var count := TALK.size() if talking else items.size()
	if count > 0:
		row = posmod(row+n,count)
		qty = 1
		if not talking:
			feedback = ""
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		hovered = ""
		tooltip_text = ""
		for key: String in buttons:
			if buttons[key].has_point(event.position):
				hovered = key
				if key.begins_with("row"):
					var i := int(key.substr(3))
					if i < items.size():
						tooltip_text = ItemBook.effect_text(book.def(items[i]))
				break
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if hovered != "" else CURSOR_ARROW
		queue_redraw()
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT: choose(hovered)
			MOUSE_BUTTON_RIGHT: back()
			MOUSE_BUTTON_WHEEL_UP: step(-1)
			MOUSE_BUTTON_WHEEL_DOWN: step(1)
		accept_event()


func _unhandled_input(e: InputEvent) -> void:
	if closing:
		return
	if e.is_action_pressed("menu") or e.is_action_pressed("cancel"):
		back()
	elif e.is_action_pressed("move_up",true):
		step(-1)
	elif e.is_action_pressed("move_down",true):
		step(1)
	elif e.is_action_pressed("confirm") or e.is_action_pressed("interact"):
		choose(TALK[row] if talking else "Trade")
	elif not talking:
		if e.is_action_pressed("move_left",true):
			choose("−")
		elif e.is_action_pressed("move_right",true):
			choose("+")
		elif e.is_action_pressed("next_target") or e.is_action_pressed("quests"):
			choose(MODES[(MODES.find(mode)+1)%3])
		elif e.is_action_pressed("prev_target"):
			choose(FILTERS[(FILTERS.find(category)+1)%3])
		elif e.is_action_pressed("map"):
			choose("Max")
	get_viewport().set_input_as_handled()


func line(value: String,x: int,y: int,w: int,px := 28,col := IVORY,center := false,font: Font = null) -> void:
	draw_string(font if font else serif,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT,w,px,col)


func button(key: String,r: Rect2,lit := false,caption := "") -> void:
	buttons[key] = r
	draw_rect(r,Color("#624223") if lit else (Color("#393129") if hovered == key else Color("#161c1d")))
	Panel9.frame(self,r,GOLD if lit or hovered == key else Color("#705938"),10)
	line(key if caption == "" else caption,r.position.x,r.get_center().y+9,r.size.x,27,GOLD if lit else IVORY,true)


func paragraph(value: String,x: int,y: int,w: int,px: int,col: Color) -> void:
	for part: String in DialogueLayout.wrap(value,serif,px,w):
		line(part,x,y,w,px,col,true)
		y += px+3


func _draw() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1920,1080),Color("#0003098c"))
	var frame := Rect2(205,80,1510,920)
	draw_rect(frame,Color("#060c10f5"))
	Panel9.frame(self,frame,GOLD,52)
	line(shop.title,400,156,1120,47,GOLD,true,Palette.display())
	line(shop.merchant,400,205,1120,33,IVORY,true)
	draw_texture_rect(Apothecary.icon("mortar"),Rect2(1540,102,122,116),false)
	draw_line(Vector2(245,234),Vector2(1675,234),Color("#947448"),2)
	if talking:
		paragraph(feedback,390,331,1140,37,IVORY)
		for i: int in TALK.size():
			button(TALK[i],Rect2(610,454+i*85,700,66),i == row)
		return
	for i: int in 3:
		button(MODES[i],Rect2(255+187*i,260,175,53),mode==MODES[i])
		button(FILTERS[i],Rect2(1055+205*i,260,192,53),category==FILTERS[i])
	draw_line(Vector2(960,343),Vector2(960,895),Color("#6b5436"),1)
	line("SUPPLIES",270,364,300,21,GOLD)
	line("STOCK       SILVER",726,364,219,21,GOLD)
	var start := clampi(row-4,0,maxi(0,items.size()-8))
	for i: int in range(start,mini(items.size(),start+8)):
		var id := items[i]
		var y := 382+(i-start)*63
		var r := Rect2(254,y,679,60)
		var key := "row"+str(i)
		buttons[key] = r
		if row==i or hovered==key:
			draw_rect(r,Color("#483621") if row==i else Color("#252825"))
			Panel9.frame(self,r,GOLD,12)
		draw_texture_rect(Paint.icon(id),Rect2(266,y+4,52,52),false)
		line(book.def(id).name,336,y+39,382,28)
		var count := shop.left(id,mode)
		line("∞" if count < 0 else str(count),714,y+39,82,27,DIM,true)
		line(str(shop.price(id,mode)),831,y+39,72,28,GOLD,true)
	if items.is_empty():
		line("No supplies in this selection.",263,465,650,30,DIM,true)
	else:
		var id := items[row]
		var item := book.def(id)
		line(item.name,982,390,694,33,GOLD,true,Palette.display())
		line("%s   ·   %d / %d in pack" % [item.rarity.capitalize(),GameState.inventory.get(id,0),book.max_stack(id)],982,433,694,25,DIM,true)
		draw_texture_rect(Paint.icon(id),Rect2(1241,448,176,176),false)
		paragraph(ItemBook.effect_text(item),991,660,676,25,IVORY)
		if item.get("healing",0) > 0 and id != "health_potion":
			line("%+d HP vs. Health Potion" % (item.healing-book.def("health_potion").healing),991,729,676,24,DIM,true)
		button("−",Rect2(1045,753,58,50))
		line(str(qty),1106,786,72,28,IVORY,true)
		button("+",Rect2(1182,753,58,50))
		button("Max",Rect2(1250,753,96,50))
		line("Total   %d silver" % (qty*shop.price(id,mode)),1380,787,260,29,GOLD)
		button("Trade",Rect2(1072,824,519,62),true,"Purchase" if mode=="Buy" else mode)
	line("%d silver   ·   %d / %d" % [Campaign.silver(),row+1 if items else 0,items.size()],260,952,310,30,GOLD)
	line(feedback if feedback else "↑ ↓ Browse     ← → Quantity     M Max     Tab Trade mode",570,951,898,26,IVORY,true)
	button("Back",Rect2(1510,916,153,52))
