extends "art.gd"
## One emitter per struck combatant. Re-ignition restarts its visual clock.
## No damage, status, RNG, loot or turn callbacks live here.
var actor: BattleActor
var art: RefCounted
var role: String
var age := 0.0
var fatal := false
var dead_time := -1.0
var focus := Vector2.ZERO
var eye := Vector2.ZERO
var flames := Node2D.new()
var fire := ShaderMaterial.new()
var phase := 0.0
var strength := 0.0
var density := 1.0
var ashes := 0.0
var wet := false
var ghost := false
var bones := false
var moving_mat := ShaderMaterial.new()
var sockets := PackedVector2Array()


func setup(body: BattleActor) -> void:
	actor = body
	role = actor.sprite_id
	art = body.reaction.figure.art
	phase = body.phase*4.76
	wet = role in ["drowned","drowned_fisherman"]
	ghost = role in ["wraith","marine_ghost"]
	bones = role in ["skeleton","revenant"]
	moving_mat.shader = preload("moving.gdshader")
	for m: ShaderMaterial in [body.mat,body.reaction.light,moving_mat]:
		m.set_shader_parameter("divine_gold",T.flame_color)
		m.set_shader_parameter("divine_core",T.core_color)
	fire.shader = preload("sacred_flame.gdshader")
	fire.set_shader_parameter("core",T.core_color)
	fire.set_shader_parameter("gold",T.flame_color)
	fire.set_shader_parameter("amber",T.ember_color)
	flames.material = fire
	flames.draw.connect(_fire)
	add_child(flames)


func ignite(kill: bool,targets := 1) -> void:
	density = sqrt(4.0/maxi(4,targets))
	age = 0
	dead_time = -1
	fatal = kill
	ashes = 0
	step(0)


func _process(delta: float) -> void:
	step(delta*Settings.battle_speed_mult())


func _heat(v: Vector4) -> void:
	actor.mat.set_shader_parameter("consecration",v)
	actor.reaction.light.set_shader_parameter("consecration",v)
	if actor.pose and actor.pose.material==null: actor.pose.material = moving_mat
	moving_mat.set_shader_parameter("consecration",v)


func step(dt: float) -> void:
	age += dt
	if actor.dead and fatal:
		if dead_time<0: dead_time = age
		ashes = clampf((age-dead_time)/T.dissolve_duration,0,1)
		if ashes>=1 and not actor.gone: actor.set_dissolve(1,0)
	var life: float = T.burn_duration if not fatal else T.dissolve_duration+1.08
	if (actor.dead and not fatal) or age>=life:
		_heat(Vector4.ZERO)
		actor.burn = null
		queue_free()
		return
	var f := Vector2(actor.draw_feet())
	position = f
	visible = Rect2(-90,-40,820,570).has_point(f)
	var end := (1-smoothstep(.55,1,ashes)) if fatal else (1-smoothstep(.37,1,age/life))
	strength = end*density*T.burn_intensity*(.28+.72*smoothstep(0,T.ignition_duration,age))
	var amount := strength*(.84+.11*sin(age*7+phase)*Settings.motion_level)*radiance()
	_heat(Vector4(age,amount,ashes,1 if ghost else 0))
	if not visible: return
	var rig: Node2D = actor.reaction.figure
	var active: Node2D = actor.pose if actor.pose else (rig if actor.reaction.visible else null)
	if active and active.get("anchors")!=null and active.anchors.size()==4:
		sockets = active.anchors
	else:
		var foot: Vector2 = rig.foot
		sockets = PackedVector2Array([(art.eye-foot)*rig.scale,((art.hip+art.neck)*.5-foot)*rig.scale,
			(art.hand-foot)*rig.scale,(art.offhand-foot)*rig.scale])
	eye = sockets[0]
	focus = sockets[1]
	if ashes>0:
		# The stage anchors stay fixed. Only the disintegrating body sinks or rises.
		var shift := 0.0
		if ghost: shift = -45*ashes
		elif wet: shift = 29*ashes
		elif role in ["zombie","ghoul"]: shift = 41*ashes
		actor.sprite.position.y += shift
		for i in sockets.size(): sockets[i].y += shift
		eye = sockets[0]
		focus = sockets[1]
	fire.set_shader_parameter("clock",phase+age*(.28+.72*Settings.motion_level))
	fire.set_shader_parameter("fine",Settings.graphics=="high")
	flames.queue_redraw()
	queue_redraw()


func _fire() -> void:
	if strength<=0 or sockets.size()<4: return
	var count := maxi(4,roundi(density*quality(4,6,9)))
	for i in count:
		var base := sockets[i%4]
		if i>=4: base = focus+Vector2(sin(i*2.7)*15,cos(i*4.9)*21)
		var size := Vector2(17,44) if i!=1 else Vector2(39,70)
		if i==0: size = Vector2(20,46)
		if role=="vampire": size *= 1.18
		size.y *= T.flame_height*(.7+.3*strength)
		var alpha := minf(1,strength*.82*radiance())
		flames.draw_texture_rect(World2Fx.halo(),Rect2(base-size*Vector2(.5,.8),size),false,Color(fmod(i*.618+actor.phase,1),1,1,alpha))


func _draw() -> void:
	if sockets.size()<4: return
	var fade := 1-smoothstep(.58,1,ashes)
	var pulse := strength*(.86+.14*sin(age*6))
	var t := age*(.28+.72*Settings.motion_level)
	light(focus,72,T.ember_color,pulse*.68)
	light(eye,26,T.flame_color,pulse)
	glint(eye,7,T.core_color,strength)
	if bones: glint(eye-Vector2(6,0),5,WARM,strength)
	if wet:
		for i in quality(3,6,10):
			var u := fposmod(t*.92+i*.67,1)
			var pos := focus+Vector2(33*sin(i*4.2)*u,-53*u)
			light(pos,24,BLUE,(1-u)*strength*.76)
			draw_line(pos,pos+Vector2(1,3),Color(BLUE,strength*(1-u)),1.2,true)
	if T.enable_corruption_smoke:
		for i in roundi(density*quality(4,8,13)):
			var u := fposmod(t*.64+i*.618,1)
			var pos := eye.lerp(focus,float(i%3)*.5)+Vector2(18*sin(u*6+i*2.3)*(1+u),-76*u)
			var smoke := ASH.lerp(VIOLET,.48*u)
			if role=="vampire" and i%3==0: smoke = Color("#961533")
			if wet and i%2==0: smoke = BLUE
			var radius := 10+u*26
			draw_texture_rect(World2Fx.halo(),Rect2(pos-Vector2.ONE*radius,Vector2.ONE*radius*2),false,
				Color(smoke,clampf(strength*sin(u*PI)*smoothstep(0,.35,age),0,1)))
	if ghost or role=="vampire":
		for side: int in [-1,1]:
			ribbon(focus,eye+Vector2(24*side,-32),15,1.3,t*4+side,SPARK,.66*pulse,1.1)
	if fatal and ashes>0:
		_release()
	var count := roundi(density*quality(9,17,28))
	for i in count:
		var u := fposmod(i*.618+t*(.56+.07*(i%4)),1)
		var p := sockets[i%4]+Vector2(sin(i*4.7+u*6)*(7+25*u),-u*82)
		var a := sin(PI*u)*maxf(strength,.75*fade if fatal else 0)
		if i%6==0: glint(p,3,SPARK,a)
		else: draw_circle(p,.48+(i%3)*.22,Color(T.ember_color.lerp(WARM,u),a))


func _release() -> void:
	var release := smoothstep(.18,.88,ashes)
	var after := 1-smoothstep(T.dissolve_duration+.19,T.dissolve_duration+1.05,age)
	beam(Vector2.ZERO,39,after*release*.77,age)
	light(Vector2(0,-92*release),22,BLUE,sin(PI*ashes),1.9)
	draw_set_transform(Vector2.ZERO,0,Vector2(1,.24))
	draw_texture_rect(World2Fx.halo(),Rect2(-48,-34,96,68),false,Color(ASH,after*release))
	draw_set_transform(Vector2.ZERO)
	if bones:
		for i in 8:
			var u := smoothstep(.11+.044*i,.74+.032*i,ashes)
			var key := ["back1","front1","arm0","arm1","far0","far1","jaw","head"][i] as String
			if not art.mesh.has(key): continue
			var poly: PackedVector2Array = art.mesh[key]
			var center := Vector2.ZERO
			for v in poly: center += v
			center /= poly.size()
			var scale_ := Vector2(.41,.41)
			var pos := (center-Vector2(155,302))*scale_+Vector2(sin(i*5)*32*u,0)
			pos.y = lerpf(pos.y,-4,u*u)
			var m := Transform2D((i-3.5)*u,scale_,0,pos)
			m.origin -= m.basis_xform(center)
			draw_set_transform_matrix(m)
			draw_polygon(poly,PackedColorArray([Color(SPARK,sin(PI*u))]),art.uv[key],art.atlas)
		draw_set_transform(Vector2.ZERO)
	for i in quality(13,25,42):
		var u := clampf((age-.35-i*.019)/(T.dissolve_duration*.91),0,1)
		var point := Vector2(sin(i*2.34+u*2.8)*(9+48*u),-19-i%9*9-u*u*86)
		var c := ASH.lerp(T.flame_color,smoothstep(.22,.7,u))
		draw_line(point,point+Vector2.from_angle(i+u*7)*(3-u*2),Color(c,sin(PI*u)),1.5,true)
