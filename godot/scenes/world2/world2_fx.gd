class_name World2Fx
extends Node2D
## One projected, culled layer for local effects. Coordinates are survey units.
const K := KingdomChart.SCALE
const LAMPS := [[455,179],[400,159],[476,154],[498,179],[431,166],[355,117],[316,145],
	[566,149],[607,120],[655,113],[703,110],[772,92],[851,80],[947,124],
	[673,223],[473,217],[494,286],[300,293],[272,295],[337,298],[545,354],
	[588,397],[726,371],[745,375],[450,441],[475,439],[545,475],[569,544]]
var scene: WorldScene
var t := 0.0
var view := Rect2()
var frozen := false
var high := true
var guard: Texture2D
var sparse := false
var smoke: Texture2D
var sites: Array[Sprite2D] = []
var flashes: Array[Sprite2D] = []
var fog: Array[Sprite2D] = []
static var _light: GradientTexture2D
static var _add: CanvasItemMaterial


static func additive() -> CanvasItemMaterial:
	if not _add:
		_add = CanvasItemMaterial.new()
		_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add


static func halo() -> GradientTexture2D:
	if not _light:
		_light = GradientTexture2D.new()
		_light.width = 96
		_light.height = 96
		_light.fill = GradientTexture2D.FILL_RADIAL
		_light.fill_from = Vector2(0.5,0.5)
		_light.fill_to = Vector2(1,0.5)
		_light.gradient = Gradient.new()
		_light.gradient.offsets = PackedFloat32Array([0,0.12,0.36,1])
		_light.gradient.colors = PackedColorArray([Color.WHITE,Color("#ffffff9e"),Color("#ffffff3a"),Color("#ffffff00")])
	return _light


func setup(s: WorldScene) -> void:
	scene = s
	scale = Vector2.ONE*K
	frozen = s.frozen or Fx.capture_mode
	guard = Paint.figure("watchman")
	smoke = halo()
	sites = KingdomChart.decorate(s.world_root)
	for piece: Sprite2D in sites:
		piece.z_index = 2
	for l: Array in LAMPS:
		_light_at(Vector2(l[0],l[1]),Color("#ff952e"),0.31)
	_light_at(Vector2(1042,137),Color("#ff190e"),1.42)
	_light_at(Vector2(929,334),Color("#44eaff"),1.75)
	_light_at(Vector2(235,450),Color("#ffdc99"),0.7)
	for p: Vector2 in [Vector2(145,268),Vector2(359,135),Vector2(632,210),Vector2(952,354),
			Vector2(811,510),Vector2(950,561),Vector2(1060,184),Vector2(506,362)]:
		var mist := Sprite2D.new()
		mist.texture = halo()
		mist.position = p
		mist.set_meta("base",p)
		mist.scale = Vector2(2.6,0.44)
		mist.modulate = Color("#beddfb52")
		add_child(mist)
		fog.append(mist)


func _light_at(p: Vector2, c: Color, size: float) -> void:
	var s := Sprite2D.new()
	s.texture = halo()
	s.position = p
	s.scale = Vector2.ONE*size
	s.material = additive()
	s.modulate = c
	add_child(s)
	flashes.append(s)


func advance(delta: float, frame: Rect2, player: Vector2, motion: float) -> void:
	view = Rect2(frame.position/K,frame.size/K)
	high = Settings.graphics == "high"
	if not frozen and not Debug.fx_freeze:
		t += delta*motion
	sparse = not high or motion < 1.0
	for s: Sprite2D in sites:
		var bounds: Rect2 = s.get_meta("bounds")
		s.visible = frame.intersects(bounds)
		if not s.visible:
			continue
		# Ignore the transparent margins around spires and branches.
		var body := bounds.grow_individual(-bounds.size.x*0.12,-bounds.size.y*0.15,-bounds.size.x*0.12,-bounds.size.y*0.05)
		var occluded := body.has_point(player) or body.has_point(player-Vector2(0,40))
		s.modulate.a = move_toward(s.modulate.a,0.59 if occluded else 1.0,delta*3.8)
		if String(s.name) == scene.trigger.get("id",""):
			s.self_modulate = Color(1.19,1.13,1.04)
		else:
			s.self_modulate = Color.WHITE
	for i: int in flashes.size():
		var lamp := flashes[i]
		lamp.visible = high and view.grow(80).has_point(lamp.position)
		if lamp.visible:
			lamp.modulate.a = 0.43+0.07*sin(t*(5.2+i*0.14)+i*13.4)+0.04*sin(t*11+i*3)
	for i: int in fog.size():
		var mist := fog[i]
		var base: Vector2 = mist.get_meta("base")
		mist.visible = high and view.grow(160).has_point(base)
		if mist.visible:
			mist.position = base + Vector2(sin(t*0.16+i)*40,cos(t*0.27+i)*5) + (view.get_center()-base)*0.045
	queue_redraw()


func _draw() -> void:
	# Sail tips and cross-braces on a separate hub.
	var hub := Vector2(544,453)
	if view.grow(38).has_point(hub):
		for n: int in 4:
			draw_set_transform(hub,t*0.4+n*PI/2+0.65)
			draw_rect(Rect2(7,-4,23,4),Color("#cfb995"))
			for j: int in 6:
				draw_line(Vector2(8+4*j,-4),Vector2(8+4*j,0),Color("#634531"),0.7)
			draw_line(Vector2.ZERO,Vector2(31,0),Color("#291c13"),1.7)
		draw_set_transform(Vector2.ZERO)
		draw_circle(hub,2.8,Color("#d7a75e"))
	if sparse:
		return
	if view.intersects(Rect2(290,90,300,370)):
		for i: int in 3:
			var p := Vector2(418+37*i,187+9*sin(i*1.6)) + Vector2(15*cos(t*0.41+i),0)
			draw_texture_rect(guard,Rect2(p-Vector2(6,12),Vector2(12,12)),false)
		for p: Vector2 in [Vector2(431,136),Vector2(481,131),Vector2(465,418),Vector2(565,150)]:
			for i: int in 5:
				var age := fposmod(t*0.18+i*0.2+p.x,1)
				var xy := p+Vector2(age*12,-age*27)
				var size := Vector2.ONE*(6+age*28)
				draw_texture_rect(smoke,Rect2(xy-size/2,size),false,Color(0.72,0.81,0.92,0.44*(1-age)))
		for p: Vector2 in [Vector2(456,104),Vector2(413,133),Vector2(318,247)]:
			draw_line(p,p+Vector2(0,-9),Color("#32271b"),0.9)
			draw_colored_polygon(PackedVector2Array([p+Vector2(0,-9),p+Vector2(11,-8+sin(t*3+p.x)*1.8),p+Vector2(0,-4)]),Color("#a32421"))
	# A skiff at the dock and crows riding the air above the pass.
	if view.grow(30).has_point(Vector2(700,219)):
		var boat := Vector2(700+2.6*sin(t*0.36),219+sin(t*1.12))
		draw_set_transform(boat,-0.23+0.07*sin(t*1.5))
		draw_colored_polygon(PackedVector2Array([Vector2(-9,-2),Vector2(9,-2),Vector2(5,2),Vector2(-5,2)]),Color("#301f1a"))
		draw_line(Vector2(-9,-2),Vector2(9,-2),Color("#e2af6a"),1.1,true)
		draw_line(Vector2(0,-2),Vector2(0,-13),Color("#15151f"),1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(0,-13),Vector2(-6,-4),Vector2(0,-4)]),Color("#ccb591"))
		draw_set_transform(Vector2.ZERO)
	if view.intersects(Rect2(372,232,189,90)):
		for i: int in 5:
			var a := t*0.23+i*0.24
			var p := Vector2(464+cos(a)*76,266+sin(a*1.8)*26+i*4)
			var wing := Vector2(4,1.8*sin(t*5+i))
			draw_polyline(PackedVector2Array([p-wing,p+Vector2(0,1),p+Vector2(wing.x,-wing.y)]),Color("#040e17"),1.25,true)
	if view.grow(70).has_point(Vector2(1043,103)):
		for i: int in 12:
			var a := t*(0.6+i*0.04)+i*2.37
			var b := Vector2(1043+cos(a)*(38+i*3),99+sin(a*1.8)*22)
			var wing := Vector2(3.2,2.5*sin(9*t+i))
			draw_polyline(PackedVector2Array([b-wing,b+Vector2(0,1),b+Vector2(wing.x,-wing.y)]),Color("#090c15"),1.3,true)
	if view.intersects(Rect2(0,90,280,218)):
		for i: int in 64:
			var p := Vector2(fposmod(i*113+t*3,263),116+fposmod(i*79+t*(4+i%5),180))
			draw_circle(p,0.68,Color("#c4deefa3"))
	for i: int in 28:
		var p := Vector2(742+i*13,526+sin(i*4.8)*48+cos(t*1.3+i)*4)
		if view.has_point(p):
			draw_texture_rect(smoke,Rect2(p-Vector2(4,4),Vector2(8,8)),false,Color(0.31,1,0.85,0.46+sin(t+i)*0.42))
