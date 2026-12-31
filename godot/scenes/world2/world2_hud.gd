class_name World2Hud
extends Control
## Screen-space chrome. Never part of the landscape, even at full zoom.
const GOLD := Color("#e6bc69")
const IVORY := Color("#fff1d2")
const DARK := Color("#040911e0")
const LEGEND := ["main_quest","side_quest","ancient","dungeon","shop","rest"]
const NAMES := ["Main Quest","Side Quest","Ancient","Dungeon","Shop","Rest Point"]
const OBJECTIVE := Rect2(183,34,398,108)
const KEYBAR := Rect2(522,997,876,61)
var serif: Font = load("res://assets/fonts/Crimson.ttf")
var scene: WorldScene
var legend: Control
var objective: Label
var clock: Label
var distance: Label
var detail: Panel9
var place_name: Label
var description: Label
var action: Label
var title: Label
var buttons: Array[Control] = []


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


static func inscription(parent: Control, content: String, rect: Rect2, font: Font, px: int, color: Color = IVORY) -> Label:
	var l := Label.new()
	l.text = content
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font",font)
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",color)
	l.add_theme_color_override("font_outline_color",Color("#020307da"))
	l.add_theme_constant_override("outline_size",5)
	l.add_theme_color_override("font_shadow_color",Color.BLACK)
	l.add_theme_constant_override("shadow_offset_y",2)
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _ready() -> void:
	name = "AtlasFrame"
	title = inscription(self,"The Ashen Vow",Rect2(1520,17,362,82),load("res://assets/fonts/Fraktur.ttf"),48,GOLD)
	title.name = "Cartouche"
	inscription(self,"Current Objective",Rect2(207,37,350,34),Palette.display(),22,GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	objective = inscription(self,"",Rect2(207,79,352,55),serif,22)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	objective.add_theme_constant_override("line_spacing",-5)
	legend = Panel9.new()
	legend.name = "Legend"
	legend.position = Vector2(26,153)
	legend.size = Vector2(160,218)
	legend.fill = DARK
	legend.corner_size = 8
	add_child(legend)
	for i: int in LEGEND.size():
		var item := inscription(legend,NAMES[i],Rect2(50,13+i*32,106,32),serif,21)
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var icon := AtlasIcon.new(LEGEND[i])
		icon.position = Vector2(28,30+i*32)
		legend.add_child(icon)
	clock = inscription(self,"",Rect2(1492,988,356,36),serif,24)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	distance = inscription(self,"",Rect2(1472,1021,376,29),serif,20,GOLD)
	distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	detail = Panel9.new()
	detail.name = "Approach"
	detail.position = Vector2(682,862)
	detail.size = Vector2(556,116)
	detail.fill = DARK
	add_child(detail)
	place_name = inscription(detail,"",Rect2(10,9,536,36),Palette.display(),26,GOLD)
	description = inscription(detail,"",Rect2(12,46,532,30),serif,22)
	action = inscription(detail,"",Rect2(12,77,532,28),serif,21,GOLD)
	detail.visible = false
	var x := 553.0
	for pair: Array in [["E","Travel",147],["Q","Legend",158],["Tab","Quests",171],["G","Route",145],["Esc","Close",159]]:
		var target := Control.new()
		target.name = pair[1]
		target.position = Vector2(x,1000)
		target.size = Vector2(pair[2],54)
		target.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		add_child(target)
		buttons.append(target)
		var cap := inscription(target,pair[0],Rect2(0,8,52,36),serif,25,GOLD)
		cap.draw.connect(func() -> void:
			cap.draw_rect(Rect2(1,1,50,34),GOLD,false,1.3,true))
		inscription(target,pair[1],Rect2(63,5,100,44),serif,25).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		target.gui_input.connect(_press.bind(pair[0]))
		target.mouse_entered.connect(_hover.bind(target,true))
		target.mouse_exited.connect(_hover.bind(target,false))
		x += float(pair[2])+9


func _hover(c: Control, on: bool) -> void:
	c.create_tween().tween_property(c,"modulate",Color("#ffce78") if on else Color.WHITE,0.12)


func _press(event: InputEvent, key: String) -> void:
	if not event.is_action_pressed("map_walk") or Router.busy or scene.encountering or scene._modal_open():
		return
	accept_event()
	match key:
		"E": scene.interact()
		"Q": toggle_legend()
		"Tab": Router.open_quests()
		"G": scene.route_visible = not scene.route_visible
		"Esc": scene.close_atlas()


func toggle_legend() -> void:
	legend.visible = not legend.visible


func refresh(remaining: float, destination: String, hovered: String) -> void:
	clock.text = "%s   ·   %s" % [scene.region.get("name",""),GameState.clock_text()]
	distance.text = "%s   ·   %d m" % [destination,ceili(remaining/32.0)] if remaining > 0 else "Wheel   Zoom     ·     Space   Centre"
	buttons[3].modulate.a = 1.0 if scene.route_visible else 0.62
	var l := scene.trigger
	var approaching := not l.is_empty()
	var choice := scene.selected if not scene.path.is_empty() else ("" if approaching else hovered)
	if choice != "" and choice != str(l.get("id","")):
		l = World2Rules.location(scene.data,choice)
		approaching = false
	detail.visible = not l.is_empty()
	if not detail.visible:
		return
	var c: Array = l.trigger.center
	var zone := World2Rules.region_at(scene.regions,c[0],c[1])
	var risk: String = ["Safe","Low","High","Extreme"][int(zone.get("danger",0))]
	var sub: String = l.get("subtitle",zone.get("name",""))
	if sub == l.name:
		sub = "A road through the high country" if l.id == "ironspine" else "The wilds of Ashford"
	place_name.text = l.name
	description.text = "%s   ·   Danger  %s" % [sub,risk]
	if approaching:
		var enter := "Enter" if l.has("enter") else "Examine"
		if scene.chapter_here() != "":
			enter = "Choose an encounter"
		action.text = "[ E ]  %s" % enter
	elif scene.selected == choice:
		action.text = "[ F ]  Fast travel    ·    Right click  Cancel" if scene.can_fast_travel(l) else "Walking   ·   Right click to cancel"
	else:
		action.text = "Click to walk here"


func _draw() -> void:
	var ink := Color("#040811bd")
	Panel9.frame(self,Rect2(6,6,1908,1068),GOLD,52)
	for x: int in [-1,1]:
		for y: int in [-1,1]:
			draw_set_transform(Vector2(960+x*951,540+y*531),0,Vector2(-x,-y))
			for j: int in 2:
				var pos := Vector2(31+j*19,12)
				draw_arc(pos,10,PI*0.4,TAU*1.03,20,GOLD,1.6,true)
				draw_arc(Vector2(pos.y,pos.x),10,PI*0.5,TAU*1.2,20,GOLD,1.6,true)
			Panel9.diamond(self,Vector2(12,12),6,GOLD)
	draw_set_transform(Vector2.ZERO)
	for r: Rect2 in [OBJECTIVE,KEYBAR]:
		draw_rect(r,DARK)
		Panel9.frame(self,r,GOLD,22)
	for r: Rect2 in [Rect2(207,73,351,1),Rect2(1540,92,325,1)]:
		draw_set_transform(r.position)
		Panel9.rule(self,r.size.x)
	draw_set_transform(Vector2.ZERO)
	# Hilt and tapered blade alongside the title.
	draw_line(Vector2(1497,30),Vector2(1497,104),ink,10,true)
	draw_line(Vector2(1497,30),Vector2(1497,104),GOLD,4,true)
	draw_line(Vector2(1477,55),Vector2(1517,55),GOLD,4,true)
	Panel9.diamond(self,Vector2(1497,31),6,GOLD)
	Panel9.diamond(self,Vector2(1497,55),6,IVORY)
	var origin := Vector2(98,86)
	draw_circle(origin,57,ink)
	for radius: int in [35,43,47]:
		draw_arc(origin,radius,0,TAU,80,GOLD,1.4,true)
	for j: int in 32:
		var d := Vector2.RIGHT.rotated(j*TAU/32)
		draw_line(origin+d*38,origin+d*42,GOLD,1.0,true)
	for i: int in 8:
		var d := Vector2.RIGHT.rotated(i*PI/4)
		var end := origin+d*(49 if i%2 == 0 else 31)
		for side: int in [-1,1]:
			draw_colored_polygon(PackedVector2Array([origin,origin+d.orthogonal()*side*6+d*9,end]),GOLD if side>0 else Color("#74492a"))
		if i%2 == 0:
			var at := origin+d*60+Vector2(-10,6)
			draw_string(Palette.display(),at,["E","S","W","N"][i/2],HORIZONTAL_ALIGNMENT_CENTER,20,19,GOLD)
	draw_circle(origin,7,GOLD)
	draw_circle(origin,4,ink)


class AtlasIcon:
	extends Control
	var kind: String
	var width: float

	func _init(key: String, pixels := 24.0) -> void:
		kind = key
		width = pixels
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if kind in ["main_quest","side_quest","rest"]:
			var c := Color("#58bcff") if kind == "side_quest" else Color("#ffb21f")
			draw_texture_rect(World2Fx.halo(),Rect2(-Vector2.ONE*width,Vector2.ONE*width*2),false,Color(c,0.65))
		MapIcons.draw(self,kind,-Vector2.ONE*width/2,width)
