extends Node2D
## Coordinates in battle-stage pixels. Painted details are drawn at subpixel scale.
const T = preload("sacred.tres")
const CROSS = preload("cross.svg")
const FEATHER = preload("feather.svg")
const GLASS = preload("lancet.svg")
const PETAL = preload("petal.svg")
const FLASK = preload("flask.svg")
const BLUE := Color("#bcebff")
const SPARK := Color("#ffe79b")
const WARM := Color("#fff6ce")
const VIOLET := Color("#391747")
const ASH := Color("#16121b")


func quality(low: int,medium: int,high: int) -> int:
	match Settings.graphics:
		"low": return low
		"medium": return medium
	return high


func radiance() -> float:
	return (1.0 if Settings.damage_flashes else 0.43)*(0.55+0.45*Settings.motion_level)


func light(at: Vector2, radius: float, color: Color, strength: float, aspect := 1.0) -> void:
	if strength<=0 or radius<=0: return
	var span := Vector2(radius,radius*aspect)
	draw_texture_rect(World2Fx.halo(),Rect2(at-span,span*2),false,Color(color,clampf(strength*T.bloom*radiance(),0,1)))


func stamp(tex: Texture2D, at: Vector2, size: Vector2, angle: float, alpha: float, pivot := Vector2(0.5,0.5), ink := Color.WHITE) -> void:
	if alpha<=0 or size.x<=0 or size.y<=0: return
	draw_set_transform(at,angle)
	draw_texture_rect(tex,Rect2(-size*pivot,size),false,Color(ink,minf(1,alpha)))
	draw_set_transform(Vector2.ZERO)


func crucifix(at: Vector2,h: float,power: float) -> void:
	light(at,h*0.68,T.flame_color,power*0.74)
	stamp(CROSS,at,Vector2(h*0.675,h),0,power,Vector2(.5,.32))


func glint(at: Vector2,r: float,c: Color,a: float) -> void:
	if r<=0.05 or a<=0: return
	draw_line(at-Vector2(0,r),at+Vector2(0,r),Color(c,a*.55),.65,true)
	draw_line(at-Vector2(r*.62,0),at+Vector2(r*.62,0),Color(c,a*.8),.6,true)
	draw_circle(at,maxf(.48,r*.16),Color(T.core_color,a),true,-1,true)


func plume(base: Vector2,angle: float,size: float,alpha: float) -> void:
	stamp(FEATHER,base,Vector2(size,size*.26),angle,alpha,Vector2(0,.92))


func halo(at: Vector2,r: float,alpha: float,clock: float) -> void:
	light(at,r*1.7,T.flame_color,alpha*.5,.34)
	for i in 16:
		var theta := TAU*i/16+clock*.45
		var d := Vector2.from_angle(theta)*Vector2(1,.21)
		var spot := at+d*r
		draw_line(spot,spot+d*(4 if i%2 else 8),Color(SPARK,alpha),.8,true)
		if i%4==0: glint(spot,3,WARM,alpha)
	draw_set_transform(at,0,Vector2(1,.21))
	draw_arc(Vector2.ZERO,r,0,TAU,48,Color(WARM,alpha),1.25,true)
	draw_set_transform(Vector2.ZERO)


func beam(at: Vector2,width: float,a: float,t: float) -> void:
	if a<=0: return
	var count := quality(4,7,11)
	for i in count:
		var u := float(i)/(count-1)-.5
		var x := u*width+sin(t*3+i*5)*width*.037
		var w := width*(.024 if i%2 else .21)
		var b := at+Vector2(x,0)
		var top := Vector2(at.x+x*.49+18,-8)
		var ink := Color(T.core_color if i%2 else T.flame_color,a*(.19 if i%2 else .11))
		var clear := Color(ink,0)
		var strip := PackedVector2Array([top-Vector2(w*.5,0),top+Vector2(w*.5,0),b+Vector2(w,0),b-Vector2(w,0)])
		draw_polygon(strip,PackedColorArray([clear,clear,ink,ink]))
	light(at,width*1.6,T.flame_color,a*.54,.32)
	light(at-Vector2(0,82),width*.68,WARM,a*.43,3.8)


func ribbon(start: Vector2,end: Vector2,bend: float,turns: float,phase: float,c: Color,a: float,width: float,progress := 1.0) -> void:
	if progress<=0 or a<=0 or start.distance_squared_to(end)<1: return
	var path := PackedVector2Array()
	var colors := PackedColorArray()
	var normal := start.direction_to(end).orthogonal()
	var count := quality(18,30,46)
	for i in count+1:
		var u := float(i)/count
		var k := u*progress
		var swell := sin(PI*k)
		var offset := bend*swell*sin(turns*k*TAU+phase)
		path.append(start.lerp(end,k)+normal*offset)
		colors.append(Color(c,a*(.24+.76*sin(PI*u))))
	draw_polyline_colors(path,colors,width,true)
