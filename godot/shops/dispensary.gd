extends Place
## The three rooms share walkable floor bounds. The back counter masks the merchant.
const FLOOR := Rect2(234,452,1452,504)
var shop: Apothecary
var merchant: Sprite2D
var actor := Sprite2D.new()
var feet := Vector2(960,884)
var goal := Vector2.INF
var request := ""
var elapsed := 0.0
var stride := 0.0
var facing := 1
var panel: MerchantPanel
var prompt: Label
var ambience := Control.new()
var shop_label: Label
var flask: Sprite2D


func enter(t: Dictionary) -> void:
	super.enter(t)
	shop = Apothecary.at(t.shop)
	if t.has("feet"):
		feet = Vector2(t.feet[0],t.feet[1])
	var room := Paint.sheet("dispensary")
	Paint.place_image(ui,room,Rect2(0,0,1920,1080))
	merchant = shop.figure(ui,Rect2(792,22,336,336))
	merchant.texture = Paint.region(Paint.sheet("physicians"),Rect2(shop.portrait*512+85,518,342,342))
	flask = Paint.place_image(ui,Apothecary.icon("minor_healing"),Rect2(932,222,48,48))
	Paint.place_image(ui,Paint.region(room,Rect2(416,217,850,122)),Rect2(416*1920./1672,217*1080./941,850*1920./1672,122*1080./941))
	ambience.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(ambience)
	ambience.draw.connect(_atmosphere)
	ui.add_child(actor)
	actor.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	actor.texture = Paint.cell("walk",4,4,4)
	actor.scale = Vector2(208,208)/actor.texture.get_size()
	var font := preload("res://assets/fonts/Crimson.ttf")
	shop_label = World2Hud.inscription(ui,shop.title,Rect2(50,22,660,66),Palette.display(),33,World2Hud.GOLD)
	World2Hud.inscription(ui,shop.merchant,Rect2(750,321,420,52),font,35)
	prompt = World2Hud.inscription(ui,"",Rect2(180,996,1560,60),font,31)
	_update_location()


func _update_location() -> void:
	GameState.location = {"kind":"shop","name":shop.title,"shop":target.shop,"back":target.back,"feet":[feet.x,feet.y]}


func allows_pause() -> bool:
	return not is_instance_valid(panel)


func _process(delta: float) -> void:
	if not shop:
		return
	elapsed += delta*Settings.motion_level
	var trading := is_instance_valid(panel)
	prompt.visible = not trading
	shop_label.visible = not trading
	var tilt := sin(elapsed*1.1)
	merchant.position.x = 792 + (0.0 if trading else 19.0*tilt)
	merchant.position.y = 22+sin(elapsed*2.2)*2.5
	merchant.skew = 0.0 if trading else tilt*0.034
	flask.position = Vector2(943+tilt*24,202+sin(elapsed*2.2)*19)
	flask.rotation = 0.0 if trading else maxf(0,tilt)*1.5
	ambience.queue_redraw()
	if Router.busy or trading:
		return
	var dir := Input.get_vector("move_left","move_right","move_up","move_down")
	var old := feet
	var speed := delta*(610 if Input.is_action_pressed("run") else 390)
	if dir != Vector2.ZERO:
		goal = Vector2.INF
		request = ""
		feet = (feet+dir*speed).clamp(FLOOR.position,FLOOR.end)
	elif goal != Vector2.INF:
		feet = feet.move_toward(goal,speed)
		if feet == goal:
			goal = Vector2.INF
			var action := request
			request = ""
			if action != "":
				_act(action)
	var diff := feet-old
	if diff != Vector2.ZERO:
		facing = (2 if diff.x>0 else 3) if absf(diff.x)>absf(diff.y) else (0 if diff.y>0 else 1)
		stride = fmod(stride+diff.length()/44,4)
	else:
		stride = 0
	actor.texture = Paint.cell("walk",facing*4+int(stride),4,4)
	actor.position = feet-Vector2(0,95)
	prompt.text = "E   Speak to "+shop.merchant if _near() else "Walk to the counter or click the physician"
	prompt.text += "       ·       Esc   Leave"
	if target.shop == "town":
		prompt.text += "       ·       R   Herbalist’s back room"
	_update_location()


func _near() -> bool:
	return absf(feet.x-960)<406 and feet.y<610


func _act(action: String) -> void:
	goal = Vector2.INF
	if action == "talk":
		panel = MerchantPanel.new(shop)
		ui.add_child(panel)
	elif action == "herbs":
		Router.go({"scene":"herbalist","spawn":"door"})
	else:
		Router.go(target.back)


func _unhandled_input(e: InputEvent) -> void:
	if Router.busy or is_instance_valid(panel):
		return
	if e.is_action_pressed("menu") or e.is_action_pressed("cancel"):
		_act("leave")
	elif e.is_action_pressed("map_expedition") and target.shop == "town":
		_act("herbs")
	elif e.is_action_pressed("interact"):
		if _near():
			_act("talk")
		elif feet.y>890 and absf(feet.x-960)<310:
			_act("leave")
		else:
			goal = Vector2(960,497)
			request = "talk"
	elif e.is_action_pressed("map_walk"):
		request = ""
		goal = e.position.clamp(FLOOR.position,FLOOR.end)
		if e.position.y < 426 and absf(e.position.x-960)<485:
			goal = Vector2(960,500)
			request = "talk"
		elif e.position.y > 938 and absf(e.position.x-960)<320:
			goal = Vector2(960,950)
			request = "leave"
	else:
		return
	get_viewport().set_input_as_handled()


func _atmosphere() -> void:
	var a := ambience
	var glow := World2Fx.halo()
	a.draw_texture_rect(glow,Rect2(feet-Vector2(105,26),Vector2(210,52)),false,Color.BLACK)
	a.draw_texture_rect(glow,Rect2(74,114,357,344),false,Color(1,.46,.12,.33+.06*sin(elapsed*9)))
	for i: int in 15:
		var age := fposmod(elapsed*.34+i*.31,1)
		var pos := Vector2(1665+33*sin(i+age*7),235-age*175)
		a.draw_texture_rect(glow,Rect2(pos-Vector2(49,44),Vector2(98,88)),false,Color(.35,1,.62,.25*(1-age)))
		a.draw_circle(Vector2(1660+44*sin(i*8),235-age*24),2+age*4,Color(.68,1,.69,1-age),false,1)
	for i: int in 58:
		a.draw_circle(Vector2(100+fposmod(i*113+elapsed*9,1700),920-fposmod(i*71+elapsed*14,760)),1.6,Color(1,.83,.44,.28+.24*sin(i+elapsed)))
