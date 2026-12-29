class_name Weather
extends Node2D
## Deterministic near-field layer. No game RNG or per-particle nodes.
var scene: String
var clock := 0.0
var drift := Vector2.ZERO


func _draw() -> void:
	var rain := scene in ["ashford","lakeshore","graveyard","world2"]
	var fire := scene in ["title","outskirts","manor_bedroom"]
	var streaks := PackedVector2Array()
	var colors := PackedColorArray()
	for i: int in (75 if rain else 30):
		var seed_x := float((i*149+113)%641)
		var seed_y := float((i*i*31+17)%359)
		var z := 0.6 + (i%7)*0.14
		var life := clock*z
		var p := Vector2(seed_x,seed_y) - drift * z
		if rain:
			p += Vector2(-32,160)*life
		else:
			p += Vector2(-9*life+sin(life+i)*5,(-17 if fire else 6)*life)
		p = p.posmodv(Vector2(640,360))
		var a := (0.28+0.21*sin(i+life))*z
		if rain:
			streaks.append(p)
			streaks.append(p+Vector2(-1,5)*z)
			colors.append(Color(0.71,0.82,0.9,a*0.3))
			if i%6 == 0:
				var age := fposmod(clock+i*0.37,1.0)
				var at := Vector2(seed_x,242+seed_y*0.31)
				draw_arc(at,age*3.0,0.3,2.9,8,Color(0.7,0.8,0.9,0.2*(1.0-age)),-1.0,false)
		elif scene == "forest":
			draw_line(p,p+Vector2(sin(life)*3,1),Color(0.75,0.46,0.19,a),-1.0,false)
		else:
			var c := Color("#ffa552") if fire else Color("#ffedc1")
			if fire:
				draw_circle(p,z*2.7,Color(c,a*0.2))
			draw_rect(Rect2(p,Vector2.ONE*z),Color(c,a))
	if not streaks.is_empty():
		draw_multiline_colors(streaks,colors,-1.0,false)
