class_name WorldMiniature
extends Node2D
## Visual proxy for BakedActor's feet. Its silhouette remains readable at
## kingdom scale while collision and distance stay in the original world units.
var rider := Sprite2D.new()
var mantle := ShaderMaterial.new()
var glow := Sprite2D.new()
var shadow := Sprite2D.new()
var frames: Array[Texture2D] = []
var sector := 2
var step := 0.0
var armed := false
var lantern := Vector2.ZERO


func _ready() -> void:
	name = "Aldric"
	for sheet: String in ["walk","stride"]:
		for n: int in 16:
			frames.append(Paint.cell(sheet,n,4,4))
	shadow.texture = BattleStage.shadow_texture(40)
	shadow.scale = Vector2(0.9,0.65)
	add_child(shadow)
	glow.texture = World2Fx.halo()
	glow.material = World2Fx.additive()
	add_child(glow)
	mantle.shader = preload("res://shaders/wayfarer.gdshader")
	rider.material = mantle
	rider.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(rider)
	armed = "sun_blade" in GameState.party.get("aldric",{}).get("equipment",[])


func pose(p: Vector2, heading: Vector2, moving: bool, running: bool, dt: float, time: float, zoom: float, wade: int) -> void:
	position = p
	scale = Vector2.ONE * lerpf(1.72,0.84,smoothstep(0.25,1.25,zoom))
	if heading.length_squared() > 0.00001:
		sector = posmod(roundi(heading.angle() / (PI/4)),8)
	step = fmod(step + dt*(10 if running else 6),4.0) if moving else 0.0
	var diagonal := sector % 2 == 1
	var sheet_row: int = [2,4,0,4,3,5,1,5][sector]
	if diagonal and moving and running:
		sheet_row += 2
	var index := sheet_row*4 + int(step)
	rider.flip_h = diagonal and sector in [3,5]
	rider.texture = frames[index]
	mantle.set_shader_parameter("wind",time)
	mantle.set_shader_parameter("rim",lerpf(0.94,0.19,smoothstep(0.25,0.79,zoom)))
	var breathing := 0.013*sin(time*2.7) if not moving else 0.0
	var height := 62.0 + breathing*62.0 - wade
	rider.scale = Vector2(62,height)/rider.texture.get_size()
	rider.position = Vector2(0,-height*0.47)
	rider.skew = (-1 if sector in [0,1,7] else 1)*0.07 if moving and running else 0.0
	rider.modulate = Color(1.54,1.48,1.37)
	lantern = Vector2(-14 if sector in [3,4,5] else 14,-24+sin(step*PI)*1.5)
	glow.position = lantern
	glow.modulate = Color(1,0.62,0.21,0.52+sin(time*7.7)*0.06)
	glow.scale = Vector2.ONE*0.94
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0,Vector2(1,0.34))
	draw_arc(Vector2.ZERO,21,0,TAU,40,Color("#24140e"),5,true)
	draw_arc(Vector2.ZERO,21,0,TAU,40,Color("#ffe298"),2.6,true)
	draw_set_transform(Vector2.ZERO)
	if armed:
		var hand := Vector2(-lantern.x*0.88,-27)
		var point := hand + Vector2(-lantern.x*0.52,20)
		draw_line(hand,point,Color("#ffc763"),3,true)
		draw_line(hand,point,Color("#fff6d8"),1,true)
		draw_line(hand-Vector2(5,0),hand+Vector2(5,0),Color("#ecab49"),2,true)
	draw_circle(lantern,3.8,Color("#ff9629"))
	draw_circle(lantern,2.1,Color("#fff4b6"))
