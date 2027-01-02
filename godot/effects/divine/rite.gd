extends "art.gd"
## Behind the figures, illuminate the arena, trace the stonework and unfurl
## wings. In front, keep the moving relic, water, feathers and threads crisp.
const Rig = preload("res://scenes/battle/strikes/rig.gd")
var caster: BattleActor
var rite: String
var patients: Array[BattleActor]
var kills: Array[String]
var back: bool
var water: bool
var source := Vector2.ZERO
var origin := Vector2.ZERO
var launch := Vector2.ZERO
var t := 0.0
var after := 0.0
var fade := 0.0
var gather := 0.0
var hit := 0.0
var motion := 1.0
var lettering: Font
var pool: Node2D
var center_of_light := Vector2.ZERO


func setup(body: BattleActor,skill: String,targets: Array[BattleActor],purified: Array[String],
		behind: bool,rig: Rig,wet: bool) -> void:
	caster = body
	rite = skill
	patients = targets
	kills = purified
	back = behind
	if back and T.enable_divine_lighting:
		# Two additive pools per cast, regardless of how many targets are hit.
		pool = Node2D.new()
		var blend := CanvasItemMaterial.new()
		blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		pool.material = blend
		pool.draw.connect(_bounce)
		add_child(pool)
		for target in patients: center_of_light += target.feet
		center_of_light /= maxf(1,patients.size())
	water = wet
	source = body.feet-Vector2(0,68)
	origin = source
	launch = source
	if _flask():
		origin = body.feet+(rig.flask_hand(0)-Rig.FOOT)*rig.scale
		launch = body.feet+(rig.flask_hand(240)-Rig.FOOT)*rig.scale
	if rite=="exorcism": lettering = Palette.display()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_process(false)


func _flask() -> bool:
	return rite in ["smite","item:holy_water","item:greater_holy_water"]


func sample(ms: float,tail: bool) -> void:
	t = ms*.001
	after = maxf(t-.4,0)
	motion = Settings.motion_level
	gather = smoothstep(0,.27,t)*(1-smoothstep(.35,.91,t))
	fade = 1-smoothstep(.52,1.92,after)
	hit = smoothstep(.36,.43,t)*fade
	queue_redraw()
	if pool:
		pool.queue_redraw()
		var radius: float = T.illumination_radius
		for other: BattleActor in caster._stage.actors.values():
			var intensity := gather*(1-smoothstep(0,radius,other.feet.distance_to(caster.feet)))
			if not patients.is_empty():
				var d := other.feet.distance_to(center_of_light)
				intensity = maxf(intensity,hit*(1-smoothstep(0,radius,d)))
			other.reflected_light = maxf(other.reflected_light,intensity*T.bloom*radiance())
	if tail: set_process(true)


func _process(delta: float) -> void:
	if t>=2.32:
		queue_free()
		return
	sample((t+delta*Settings.battle_speed_mult())*1000,false)


func _draw() -> void:
	if back:
		if T.enable_divine_lighting:
			if rite in ["wrath_of_heaven","exorcism","smite"]:
				draw_rect(Rect2(-4,-4,648,368),Color("#080712",gather*.26*radiance()))
			light(source,T.illumination_radius,WARM,.33*gather)
		_cast()
	elif t<.69:
		_dust(source,52,gather,TRUE_GOLD,true)
	if _flask() and not back:
		_throw()
	for body in patients:
		var p := body.target_box().get_center()
		var foot := body.feet
		if back:
			_reflection(foot,p)
			_ground(foot,p)
		else:
			_foreground(body,p,foot)


const TRUE_GOLD := Color("#ffd76a")


func _cast() -> void:
	var head := source-Vector2(0,53)
	match rite:
		"wrath_of_heaven":
			_wings(source,1.0,gather,false)
			halo(head-Vector2(0,9),24,gather,t)
		"exorcism":
			crucifix(source-Vector2(0,47),167,gather*.94)
			for i in 6:
				var at := source+Vector2((-1 if i%2 else 1)*(32+i*4),25-i*13-t*34)
				draw_set_transform(at,.12*sin(t*3+i),Vector2.ONE*.42)
				draw_string(lettering,Vector2.ZERO,["LUX","PAX","IN","TENEBRIS","VIA","VERITAS"][i],HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color(SPARK,gather))
			draw_set_transform(Vector2.ZERO)
		"prayer":
			beam(caster.feet,63,gather*.88,t)
			halo(head,19,gather,t)
		"sanctuary":
			_rose(caster.feet,71,smoothstep(0,.4,t),gather)
		"last_sacrament":
			crucifix(source-Vector2(0,22),70,gather)
		"absolution":
			halo(head,22,gather,t)
		"divine_protection":
			stamp(GLASS,source,Vector2(78,157),0,gather*.6)


func _bounce() -> void:
	var r: float = T.illumination_radius
	var a := radiance()*T.bloom
	var span := Vector2(r,r*1.35)
	pool.draw_texture_rect(World2Fx.halo(),Rect2(source-span,2*span),false,Color(WARM,a*gather*.34))
	if patients.is_empty() or hit<=0: return
	var energy := a*hit*(.37+.08*cos(12*after)*motion)
	var floor_span := Vector2(r*1.45,r*.47)
	pool.draw_texture_rect(World2Fx.halo(),Rect2(center_of_light-floor_span,2*floor_span),false,Color(T.ember_color,energy))


func _reflection(foot: Vector2,p: Vector2) -> void:
	if not T.enable_divine_lighting: return
	var pooled := hit*(1-smoothstep(.25,1.46,after))/sqrt(float(patients.size()))
	var radius: float = T.illumination_radius
	light(p,radius,T.flame_color,.54*pooled)
	light(foot,radius*.61,T.ember_color,.81*pooled,.26)
	if water:
		for i in quality(5,11,18):
			var q := foot+Vector2(33*cos(i*4.76+t*3),2+i*2)
			light(q,13+7*sin(i*3+t),SPARK,pooled*.78,.14)


func _ground(foot: Vector2,p: Vector2) -> void:
	var reveal := smoothstep(.25,.62,t)
	match rite:
		"smite":
			beam(foot,26+42*hit,hit*.87,t)
			_rose(foot,54,reveal,hit*.71)
			crucifix(foot-Vector2(0,74+31*reveal),120*reveal,hit)
		"wrath_of_heaven":
			beam(foot,39+hit*61,hit*sqrt(4.0/maxi(4,patients.size())),t)
			crucifix(foot-Vector2(0,134),52,gather)
			_rose(foot,47,reveal,hit*.62)
		"sanctuary":
			_rose(foot,53,reveal,fade*reveal)
			beam(foot,47,hit*.63,t)
		"divine_protection":
			_wings(p,.64,hit,true)
			beam(foot,70,hit*.6,t)
		"last_sacrament":
			beam(foot,30,hit*.82,t)
		"exorcism":
			beam(foot,44,hit*.74,t)
		"item:holy_water","item:greater_holy_water":
			_rose(foot,52,reveal,hit)
			beam(foot,29,hit*.55,t)


func _foreground(body: BattleActor,p: Vector2,foot: Vector2) -> void:
	var head := foot-Vector2(0,124)
	match rite:
		"smite","item:holy_water","item:greater_holy_water":
			if after>0: _splash(p,foot)
			if rite!="smite":
				halo(head,20,hit,t)
				_spiral(foot,BLUE,hit)
		"wrath_of_heaven":
			_feather_blades(p)
			_fall(head,hit)
		"exorcism":
			_expel(body,p,kills.has(body.id))
		"prayer":
			_spiral(foot,WARM,hit*.75)
			_dust(p,26,hit,WARM)
		"sanctuary":
			halo(head,21,hit*.77,t)
			_spiral(foot,SPARK,hit)
			_fall(head,hit*.73)
			light(p,52,WARM,sin(PI*clampf(after/.82,0,1))*.42)
		"absolution":
			_wave(p)
			_dust(p,45,hit,BLUE)
		"divine_protection":
			var close := smoothstep(0,.6,after)
			for side: int in [-1,1]:
				stamp(GLASS,p+Vector2(side*(48-29*close),0),Vector2(46,114),side*(.28-.22*close),hit*.64)
			crucifix(p-Vector2(0,19),44,hit*(1-close))
		"last_sacrament":
			var u := smoothstep(.13,.4,t)
			for i in 3:
				ribbon(source,p,15+i*3,.65,2.1*i+t*3,SPARK,fade*.68,1.2,u)
			crucifix(p-Vector2(0,25),56,hit)
			_dust(p,29,hit,T.core_color)
		_:
			# Ordinary cleansing items share a routing key with Absolution.
			_dust(p,22,hit,BLUE)


func _wings(p: Vector2,size: float,alpha: float,fold: bool) -> void:
	if alpha<=0: return
	var open := 1-smoothstep(0,.65,after) if fold else smoothstep(0,.29,t)*(1-.58*smoothstep(.33,.8,t))
	var count := quality(9,14,20)
	for side: int in [-1,1]:
		for layer in quality(2,3,3):
			for i in count:
				var u := i/float(count-1)
				var angle := lerpf(1.46,-1.06+u*1.67,open)+layer*.045
				var h := (132-layer*31-37*u+7*cos(i*3.1))*size
				var root := p+Vector2(side*(8+21*sin(u*PI)),-25+u*44)*size
				var a := alpha*(.57+layer*.15)*(1-.38*u)
				var m := Transform2D(angle,Vector2.ZERO)
				m.x *= side
				m.y.x *= side
				m.x.y *= side
				m.origin = root
				draw_set_transform_matrix(m)
				draw_texture_rect(FEATHER,Rect2(0,-h*.23,h,h*.26),false,Color(WARM,a))
		draw_set_transform(Vector2.ZERO)
		light(p+Vector2(side*48,-32),86,SPARK,alpha*.67)


func _rose(at: Vector2,r: float,reveal: float,a: float) -> void:
	if a<=0 or reveal<=0: return
	var count := 12
	for i in count:
		var k := smoothstep(0,.28,reveal-.72*i/count)
		if k<=0: continue
		var m := Transform2D(i*TAU/count,Vector2.ZERO)
		m.x.y *= .33
		m.y.y *= .33
		m.origin = at
		draw_set_transform_matrix(m)
		draw_texture_rect(PETAL,Rect2(0,-r*.278,r*k,r*.556),false,Color(SPARK,a*k))
		if i%3==0:
			draw_texture_rect(CROSS,Rect2(r*.74,-r*.24,r*.32,r*.48),false,Color(WARM,a*k))
	draw_set_transform(Vector2.ZERO)


func _dust(at: Vector2,r: float,a: float,ink: Color,inward := false) -> void:
	if a<=0 or motion==0: return
	for i in quality(7,13,22):
		var u := fposmod(t*.8+i*.618,1)
		var d := Vector2.from_angle(i*2.39+t*1.6)
		var q := at+d*r*(1-u) if inward else at+Vector2(d.x*r,-u*91)
		glint(q,1.4+2.6*absf(d.y),ink,sin(PI*u)*a*motion)


func _arc(u: float,end: Vector2) -> Vector2:
	return launch.lerp(end,u)-Vector2(0,4*u*(1-u)*minf(67,launch.distance_to(end)*.36))


func _throw() -> void:
	if t>.4 or patients.is_empty(): return
	var end := patients[0].target_box().get_center()
	var u := clampf((t-.24)/.16,0,1)
	var q := _arc(u,end)
	if t<.24 and caster.pose is Rig:
		var rig := caster.pose as Rig
		q = caster.feet+(rig.flask_hand(t*1000)-Rig.FOOT)*rig.scale
		_dust(q,24,gather,SPARK,true)
		crucifix(q-Vector2(0,22),18,gather)
	else:
		var prev := q
		for i in 15:
			var k := 1-i/15.0
			var dot := _arc(maxf(0,u-i*.019),end)
			draw_line(prev,dot,Color(SPARK,k*.83),1+k*1.8,true)
			if motion>0: draw_circle(dot+Vector2(0,i*sin(i*5.7)),k*1.65,Color(BLUE,k))
			prev = dot
	light(q,32,BLUE,.8)
	stamp(FLASK,q,Vector2(13,20),-u*TAU*1.35,1)


func _splash(p: Vector2,foot: Vector2) -> void:
	var u := clampf(after/.78,0,1)
	var a := (1-u)*(.32+.68*motion)
	light(p,85,T.core_color,1-smoothstep(0,.26,after))
	light(foot,78,BLUE,a,.28)
	if u>=1: return
	for i in quality(12,24,39):
		var v := minf(1,u*(1+.38*sin(i*7.9)))
		var d := Vector2.from_angle(i*2.39996)
		var speed := 49+34*absf(sin(i*3.47))
		var pos := p+d*speed*(1-pow(1-v,3))+Vector2(0,v*v*126-29*v)
		pos.y = minf(foot.y,pos.y)
		var c := BLUE if i%3 else SPARK
		if i%4==0:
			var edge := d.rotated(9*v)*3
			draw_colored_polygon(PackedVector2Array([pos-edge,pos+edge*.69,pos+edge.orthogonal()]),Color(WARM,a))
		elif i%3==0:
			ribbon(p,pos,4,.8,i+t*9,c,a*a,1.5)
		draw_line(pos,pos-d*(1-v)*5,Color(c,a),1.6,true)
		draw_circle(pos,1.2,Color(T.core_color,a))
		if pos.y==foot.y: light(pos,11,c,a,.22)
	for side: int in [-1,1]:
		var stream := PackedVector2Array()
		for j in 17:
			var k := j/16.0
			stream.append(foot+Vector2(side*k*79*sqrt(u),-sin(k*PI)*(11+33*u)))
		draw_polyline(stream,Color(BLUE,a*.82),1.5,true)


func _spiral(foot: Vector2,c: Color,a: float) -> void:
	for i in 2:
		ribbon(foot,foot-Vector2(0,141),34,1.56,PI*i-t*5,c,a*.63,1.3)


func _fall(at: Vector2,a: float) -> void:
	if motion==0: return
	for i in (2 if patients.size()>5 else quality(3,5,8)):
		var u := fposmod(i*.618+after*.56,1)
		plume(at+Vector2(sin(i*2.39+u*3)*52,133*u),i+u*4,11+i,a*sin(PI*u)*motion)


func _feather_blades(p: Vector2) -> void:
	var u := smoothstep(.18,.4,t)
	var a := smoothstep(.16,.3,t)*(1-smoothstep(.4,.63,t))
	if a<=0: return
	a /= sqrt(float(patients.size()))
	for i in 3:
		var base := source+Vector2(-45,-91+33*i)
		var tip := base.lerp(p,u)-Vector2(0,sin(u*PI)*(49-21*i))
		var count := quality(7,13,21)
		var prev := base
		for j in count:
			var v := (j+1.0)/count
			var k := v*u
			var at := base.lerp(p,k)-Vector2(0,sin(k*PI)*(49-21*i))
			at.y += sin(k*16+i-t*17)*sin(k*PI)*11
			var power := a*v
			draw_line(prev,at,Color(T.flame_color,power*.46),2+5*v,true)
			draw_line(prev,at,Color(WARM,power),1.6,true)
			if j%2==0:
				light(at,18,T.ember_color,power)
				plume(at,at.direction_to(prev).angle()+sin(t*16+j)*.5,23*v,power)
			prev = at
		plume(tip,base.direction_to(p).angle()+.18,29,a)
		light(tip,23,T.flame_color,a)


func _wave(p: Vector2) -> void:
	var u := smoothstep(.14,.41,t)
	var center := source.lerp(p,u)+Vector2(-58*smoothstep(0,.68,after),0)
	light(center,41,BLUE,fade*.56,2.1)
	for side: int in [-1,1]:
		ribbon(source,center,14,1.6,t*8+side*1.57,SPARK,fade*.76,1.4)
		var scrap := p+Vector2(-69*sqrt(after),side*35)
		ribbon(p,scrap,13,1.2,t*6,VIOLET,hit*(1-smoothstep(.15,.83,after)),3)
	for i in 4:
		var extent := Vector2(8,40+i*6)
		ribbon(center-extent,center+extent,26,1.3,t*7+i,BLUE if i%2 else WARM,fade*.64,1.45)
	for i in 9:
		var q := p+Vector2.from_angle(i*2.39+t*.32)*sqrt(after)*65
		plume(q,i*2.39+t,19,hit*.7)


func _expel(body: BattleActor,p: Vector2,kill: bool) -> void:
	var u := smoothstep(0,.85,after)
	var shadow := p+Vector2(14*sin(PI*u),-u*(124 if kill else 42))
	if not kill: shadow = shadow.lerp(p,smoothstep(.68,1.53,after))
	stamp(body.textures.base,shadow,Vector2(128,128),-.23*u,hit*.67,Vector2(.5,.5),VIOLET)
	for side: int in [-1,1]:
		ribbon(p+Vector2(0,51),shadow-Vector2(0,45),38,2.15,t*4+side*1.57,SPARK,hit,2)
	crucifix(p-Vector2(0,33),61,hit)
	_dust(shadow,27,hit,SPARK)
