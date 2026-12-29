class_name Panel9
extends Control
## Dark panel with a double bronze rule and diamond ornaments.

@export var fill: Color = Color("#0c1114f5")
@export var border: Color = Color("#4A4128")
@export var outline: Color = Color("#0A0908")
@export var corner: Color = Color("#C9A961")
@export var corner_size: float = 12.0
@export var border_width: float = 3.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


static func diamond(ci: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var x := Vector2(radius,0)
	var y := Vector2(0,radius)
	ci.draw_polyline(PackedVector2Array([at-x,at-y,at+x,at+y,at-x]), color, 2.0, true)
	ci.draw_circle(at, radius*0.36, color, true, -1.0, true)


static func rule(ci: CanvasItem, width: float) -> void:
	var c := Color("#af8850")
	var x := width * 0.5
	ci.draw_line(Vector2.ZERO, Vector2(x-15,0), c, 1.5, true)
	ci.draw_line(Vector2(x+15,0), Vector2(width,0), c, 1.5, true)
	diamond(ci, Vector2(x,0), 9, c)


static func frame(ci: CanvasItem, r: Rect2, bronze := Color("#997748"), arm := 28.0) -> void:
	ci.draw_rect(r.grow(2),Color("#040607bb"),false,4)
	ci.draw_rect(r, bronze,false,1.8)
	ci.draw_rect(r.grow(-6),Color(bronze,0.42),false,1)
	for side: int in [-1,1]:
		for end: int in [-1,1]:
			var p := r.get_center() + r.size * Vector2(side,end) / 2
			var x := Vector2(-side,0)
			var y := Vector2(0,-end)
			ci.draw_polyline(PackedVector2Array([p+x*arm,p+x*12+y*12,p+y*arm]),bronze,1.6,true)
			diamond(ci,p+(x+y)*6,4,Color("#dfbc79"))


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, fill)
	frame(self,r,corner.darkened(0.25),corner_size*2.6)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
