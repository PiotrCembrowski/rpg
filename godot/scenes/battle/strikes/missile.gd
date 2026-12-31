extends Node2D
var origin: Vector2
var end: Vector2
var color: Color
var p := 0.0


func setup(start: Vector2,target: Vector2,c: Color) -> void:
	origin = start
	end = target
	color = c
	rotation = (end-origin).angle()


func fly(progress: float) -> void:
	p = progress
	position = origin.lerp(end,p)
	queue_redraw()
	if p>=1:
		hide()
		queue_free()


func _draw() -> void:
	var tail := minf(110,p*origin.distance_to(end))*Settings.motion_level
	if tail>0:
		draw_polygon(PackedVector2Array([Vector2(-tail,0),Vector2(-4,-2),Vector2.ZERO,Vector2(-4,2)]),
			PackedColorArray([Color(color,0),Color(color,0.15),color,Color(color,0.15)]))
		draw_line(Vector2(-tail,0),Vector2.ZERO,Color(color,0.47),1,true)
		for i in 4:
			var d := fmod(p*90+i*23,85)
			draw_circle(Vector2(-d,sin(i*3.4)*d/14),0.9,Color(color,1-d/85))
	draw_line(Vector2(-38,0),Vector2.ZERO,Color("#d2b584"),1.4,true)
	for side: int in [-1,1]:
		draw_line(Vector2(-32,0),Vector2(-39,side*2),color,1.3,true)
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(-7,-2),Vector2(-5,0),Vector2(-7,2)]),color)
