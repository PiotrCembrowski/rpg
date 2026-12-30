extends Node2D
## Anchored to the existing door in Ashford's baked projection.
var t := 0.0
var shop := Apothecary.at("town")


func _ready() -> void:
	shop.figure(self,Rect2(-131,-245,252,252),true).show_behind_parent = true


func _process(delta: float) -> void:
	if visible:
		t += delta*Settings.motion_level
		queue_redraw()


func _draw() -> void:
	var glow := World2Fx.halo()
	for i: int in 7:
		var age := fposmod(t*0.25+i/7.0,1.0)
		var p := Vector2(-61+age*28,-221-age*65)
		draw_texture_rect(glow,Rect2(p-Vector2(24,18),Vector2(48,36)),false,Color(.7,.74,.77,.57*(1-age)))
	for x: int in [-37,23]:
		draw_texture_rect(glow,Rect2(x-23,-117,46,46),false,Color(1,.54,.15,.65+.12*sin(t*8+x)))
