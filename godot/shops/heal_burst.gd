extends Node2D


static func play(parent: Node, at: Vector2, medicine := "health_potion") -> void:
	if Settings.motion_level <= 0:
		return
	var burst := new()
	burst.position = at
	burst.id = medicine
	burst.z_index = 80
	parent.add_child(burst)


var id: String
var elapsed := 0.0


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= 0.78:
		queue_free()
	else:
		queue_redraw()


func _draw() -> void:
	var f := elapsed / 0.78
	for i: int in 18:
		var p := Vector2(sin(i*2.4)*(30+f*46),cos(i*2.4)*28-f*(60+i*4))
		draw_circle(p,4.0*(1-f),Color(1,.12,.19,1-f))
	draw_set_transform(Vector2(0,-65*f),-2.0*sin(f*PI))
	draw_texture_rect(Apothecary.icon(id if id in Apothecary.ICONS else "health_potion"),Rect2(-27,-27,54,54),false,Color(1,1,1,1-f*f))
