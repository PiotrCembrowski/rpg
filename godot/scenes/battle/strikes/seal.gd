extends Node2D
## A short-lived illuminated seal centered on the recipient.
var rite: String
var source: Vector2
var t := 0.0


func step(p: float) -> void:
	t = p
	queue_redraw()
	if p>=1:
		queue_free()


func _draw() -> void:
	var alpha := sin(t*PI)*Settings.motion_level
	var gold := Color("#ffc76b",alpha)
	var ivory := Color("#fff9d6",alpha)
	var radius := 18+32*Timeline.ease_out_quad(t)
	draw_texture_rect(World2Fx.halo(),Rect2(-75,-75,150,150),false,Color(gold,alpha*0.4))
	match rite:
		"last_sacrament":
			var prev := source
			for i in range(1,33):
				var u := i/32.0
				var next := source*(1-u)+Vector2(0,sin(u*PI)*26+sin(u*TAU*3-t*7)*4)
				draw_line(prev,next,ivory,1.6,true)
				prev = next
		"smite":
			var y := -165*(1-smoothstep(0,0.33,t))
			draw_line(Vector2(0,y-140),Vector2(0,y),ivory,4,true)
			draw_line(Vector2(-17,y-47),Vector2(17,y-47),gold,2,true)
		"divine_protection":
			draw_arc(Vector2.ZERO,55,0,TAU,64,ivory,2,true)
			draw_arc(Vector2.ZERO,51,0,TAU,64,gold,1,true)
		"absolution","sanctuary","prayer":
			draw_set_transform(Vector2(0,47-t*(115 if rite=="absolution" else 22)),0,Vector2(1,0.27))
			for i in 3:
				draw_arc(Vector2(0,-35*i),radius-i*4,0,TAU,48,ivory if i==1 else gold,3,true)
		_:
			var wrath := rite=="wrath_of_heaven"
			draw_arc(Vector2.ZERO,radius,0,TAU,48,gold,1.6,true)
			for i in (16 if wrath else 8):
				var axis := Vector2.from_angle(i*PI/(8 if wrath else 4)+t*1.6)
				draw_line(axis*(radius-6),axis*(radius+(26 if wrath else 6)),ivory,1.5,true)
				if not wrath:
					draw_line(axis*radius,axis.rotated(PI/2)*radius,gold,1,true)
