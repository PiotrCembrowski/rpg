extends Node2D
## Enemy performance in source pixels. The stage still owns feet, shadows,
## targeting, and depth. Only this node and the presentation offset move.
const Anatomy = preload("anatomy.gd")
const Ribbon = preload("../strikes/ribbon.gd")
static var library := {}
var anchors := PackedVector2Array()
var actor: BattleActor
var art: Anatomy
var skill: String
var role: String
var variant: int
var mode: String
var contact := 170.0
var duration := 760.0
var lead := 0.0
var now := 0.0
var second := false
var heavy := false
var missed := false
var guarded := false
var cancelled := false
var prior_idle: bool
var intensity: float
var high: bool
var foot: Vector2
var root: Vector2
var target: Vector2
var advance: Vector2
var angle: float
var wind: Vector3
var hit: Vector3
var sweep: Vector3
var tint := Color.WHITE
var reach := 0.0
var aim_points: Array[Vector2] = []
var boss := false
var caster := false
var bolt := false
var stationary := false
var floor_kind := "stone"
var sidestep := false
var redirected_to := ""
var contact_hold := -1.0



func bind(body: BattleActor,action: String,index: int,preparation: float) -> void:
	actor = body
	role = body.sprite_id
	skill = action
	variant = index
	lead = preparation
	prior_idle = body.idle_on
	position = body.feet
	if not library.has(role):
		library[role] = Anatomy.new(role)
	art = library[role]
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	foot = Vector2(155,art.height*124/128)
	scale = Vector2(128.0/310,128.0/art.height)
	intensity = Settings.motion_level
	high = Settings.graphics=="high"
	boss = role in ["werewolf","necromancer"]
	heavy = skill in ["sundering_chop","aimed_shot","moon_frenzy","death_knell","tidal_wave","gaff_hook"]
	caster = role in ["wraith","marine_ghost","necromancer"] or skill in ["drowning_dirge","river_retch","haul_the_net"]
	bolt = role=="bandit_crossbow"
	reach = art.hand.distance_to(art.tip) if art.weapon else 23.0


func configure(style: String,points: Array[Vector2],at: float,end: float) -> void:
	mode = style
	contact = at
	duration = end
	aim_points = points
	stationary = mode!="strike" or caster or bolt or skill in ["roar","lantern_flash"]
	target = points[0] if not points.is_empty() else actor.feet+Vector2(120,-65)
	var line := target-(actor.feet-Vector2(0,65))
	scale.x = absf(scale.x)*(-1 if line.x<0 else 1)
	angle = clampf(atan2(line.y,absf(line.x)),-0.83,0.83)
	_keys()
	if not stationary:
		advance = (target-position)/scale+foot-_point(hit)
		if missed:
			advance.x -= 105


func _keys() -> void:
	# Hand X/Y and edge angle at full coil, contact and extension.
	var tracks := [
		[Vector3(76,69,-132),Vector3(257,128,0),Vector3(216,194,71)],
		[Vector3(121,6,-112),Vector3(242,100,23),Vector3(197,207,93)],
		[Vector3(98,202,114),Vector3(251,156,-18),Vector3(193,43,-112)],
		[Vector3(128,112,-21),Vector3(277,117,1),Vector3(283,131,12)]]
	var k := 1 if heavy else variant
	if art.kind=="rot":
		k = [0,3,1,2][variant]
	if art.kind=="tide":
		k = [0,3,2,1][variant]
	if role=="werewolf":
		k = [3,0,2,1][variant] if not heavy else 1
	elif role=="vampire":
		k = [0,2,1,3][variant]
	elif role=="thief":
		k = 3 if skill=="pilfer" else k
	elif role=="revenant":
		k = [1,3,0,2][variant]
	if mode=="break":
		k = 0
	var keys: Array = tracks[k]
	wind = keys[0]
	hit = keys[1]
	sweep = keys[2]
	if not art.weapon:
		wind.x += 32
		wind.z = [-65,-98,76,-16][k]
		hit.x += 24
		sweep.x += 12
	if art.kind=="tide":
		wind.x += 24
		hit.y += 15
		sweep.y += 14
	if art.kind=="bone" and k==3:
		wind = Vector3(137,101,-8)
	if role=="werewolf":
		hit.x += 32
		wind.y += 39
		sweep.y += 28
	if role=="vampire":
		wind.x += 24
		sweep.x -= 36
	if role=="brawler":
		hit.y -= 24
	if stationary:
		_gesture_keys()
	_angles()
	if missed or guarded:
		sweep = Vector3(139,80,-1.7) if guarded else Vector3(200,218,1.45)


func _angles() -> void:
	wind.z = deg_to_rad(wind.z)
	hit.z = deg_to_rad(hit.z)+angle
	sweep.z = deg_to_rad(sweep.z)


func _gesture_keys() -> void:
	wind = Vector3(158,14,-82)
	hit = Vector3(239,93,0)
	sweep = Vector3(215,138,25)
	if art.kind=="ritual":
		wind = Vector3(134+17*variant,58-14*variant,-123+variant*21)
		hit = Vector3(238,81,-26)
		sweep = Vector3(246,152,22)
	elif bolt:
		wind = Vector3(153,89,-8)
		hit = Vector3(182,88,0)
		sweep = Vector3(143,84,-10)
	elif art.kind=="spirit":
		wind.x += variant*18
		hit.y += (variant-1)*23
		sweep.z = 78 if variant%2 else -50
	if mode=="intro":
		wind = Vector3(117,169,61)
		hit = Vector3(243,5,-70) if role=="necromancer" else Vector3(88,146,153)
		sweep = Vector3(253,56,-23)
	elif mode=="windup" and not bolt:
		wind = Vector3(136,47,-130)
		hit = Vector3(141,14,-120)
		sweep = Vector3(172,29,-91)
	if mode=="drink":
		wind = Vector3(151,95,-5)
		hit = Vector3(179,49,-83)
		sweep = Vector3(189,84,22)
	if mode=="break":
		wind = Vector3(194,124,-20)
		hit = Vector3(81,100,-108)
		sweep = Vector3(94,187,94)


func _point(w: Vector3) -> Vector2:
	return Vector2(w.x,w.y)+Vector2.from_angle(w.z)*reach


func sample(ms: float) -> void:
	if cancelled:
		return
	if actor.dead or actor.gone or ms>=duration:
		release()
		return
	now = ms
	if actor.pose!=self:
		if actor.pose:
			actor.pose.release()
		prior_idle = actor.idle_on
		actor.pose = self
		actor.sprite.hide()
		actor.idle_on = false
		for g in actor.glows:
			g.rect.hide()
	actor.offset = _travel(_phase(ms))*scale
	queue_redraw()


func release() -> void:
	if cancelled:
		return
	cancelled = true
	if actor.pose==self:
		actor.pose = null
		actor.offset = Vector2.ZERO
		actor.sprite.visible = not actor.gone
		actor.idle_on = prior_idle and not actor.dead
		for g in actor.glows:
			g.rect.visible = not actor.dead
	hide()
	queue_free()


func _phase(ms: float) -> float:
	var span := contact+lead
	var start := -lead
	var ready := start+span*0.23
	var rush := contact-minf(span*0.41,165 if heavy else 131)
	if ms<ready:
		return 0.25*smoothstep(start,ready,ms)
	if ms<rush:
		return 0.25+0.75*smoothstep(ready,rush,ms)
	if ms<contact:
		var u := (ms-rush)/(contact-rush)
		return 1+pow(u,2.7 if art.kind in ["rot","blood"] else 1.8)
	var t := ms-contact
	if second:
		if t<140:
			return 2+sin(PI*clampf((t-32)/108,0,1))*0.72
		t -= 140
	var pause := 38.0 if missed else (94.0 if heavy else 62.0)
	if contact_hold>=0 and not missed: pause = contact_hold
	var follow := minf(165,(duration-contact-pause-(140 if second else 0))*0.45)
	if t<pause:
		return 2
	if t<pause+follow:
		return 2+Timeline.ease_out_quad((t-pause)/follow)
	return 3+smoothstep(contact+pause+follow+(140 if second else 0),duration,ms)


func _travel(p: float) -> Vector2:
	if stationary:
		if sidestep and bolt and p>3:
			return Vector2(-19,-18)*sin(PI*(p-3))*intensity
		return Vector2.ZERO
	var dip := Vector2(-14*intensity,0)
	if p<1:
		return dip*p
	if p<2:
		var t := pow(p-1,0.67)
		var leap := 88 if role=="werewolf" else (42 if role=="vampire" else 15)
		return dip.lerp(advance,t)-Vector2(0,sin(PI*t)*leap*intensity)
	var over := advance+Vector2(-21 if guarded else 12,0)
	if p<3:
		return advance.lerp(over,p-2)
	return over*(4-p)-Vector2(0,(33 if sidestep else 18)*sin(PI*(p-3))*intensity)


func _hand(p: float, sample_ms := INF) -> Vector3:
	var rest := Vector3(art.hand.x,art.hand.y,(art.tip-art.hand).angle() if art.weapon else 1.4)
	var keys := [rest,wind,hit,sweep,rest]
	var i := mini(3,int(p))
	var a: Vector3 = keys[i]
	var b: Vector3 = keys[i+1]
	var w := a.lerp(b,p-i)
	if i==0 or i==3:
		w.z = a.z+wrapf(b.z-a.z,-PI,PI)*(p-i)
	if bolt:
		var lift := smoothstep(0,1,p)*(1-smoothstep(2.6,4,p))
		var clock := now if is_inf(sample_ms) else sample_ms
		var kick := sin(PI*clampf((clock-contact+150)/135,0,1)) if mode=="strike" else 0.0
		w = Vector3(184-13*lift-22*kick,106-(21+variant*6)*lift-7*kick,lerp_angle(0.13,angle,lift)-0.15*kick)
	if art.kind in ["bone","rot","tide"]:
		w.x += sin(p*37)*3*maxf(0,1-absf(p-1))*intensity
	return w


func _edge(ms: float) -> Vector4:
	var phase := _phase(ms)
	var w := _hand(phase,ms)
	var tip := _travel(phase)-foot+_point(w)
	var axis := Vector2.from_angle(w.z)
	if absf(wind.z-hit.z)<0.6:
		axis = axis.orthogonal()
	return Vector4(tip.x,tip.y,axis.x,axis.y)


func _draw() -> void:
	if cancelled:
		return
	var p := _phase(now)
	if high and intensity>0 and (heavy or role=="vampire") and p>1 and p<3.45:
		tint = Color(art.shade,0.21*intensity*minf(1,3.45-p))
		_pose(_phase(now-55))
	tint = Color.WHITE
	_pose(p)
	_effects(p)
	var fade := maxf(1-smoothstep(-lead,-lead+45,now),smoothstep(duration-85,duration,now))
	if fade>0:
		draw_set_transform(root)
		draw_texture(actor.textures.base,Vector2.ZERO,Color(Color.WHITE,fade))


func _pose(p: float) -> void:
	root = _travel(p)-foot
	var coil := maxf(0,1-absf(p-1))
	var strike := minf(clampf(p-1,0,1),4-p)
	var over := maxf(0,1-absf(p-3))
	var lag := sin(p*PI*0.69)*sin(PI*p/4)*intensity
	var lean := -0.26*coil+0.30*strike+0.15*over
	var sink := (30 if variant==2 else 11)*coil+12*strike
	var tilt := -0.15*coil+0.1*over
	match art.kind:
		"bone":
			tilt += 0.3*lag+sin(33*p)*0.065*coil
		"rot":
			tilt += 0.47*coil-0.18*strike
			lean += 0.18*over-0.09*coil
			sink += 11*over
		"tide":
			lean = -0.33*coil+0.25*strike+0.14*over
			tilt -= 0.27*coil
			sink += 10*coil
		"beast":
			sink += 33*coil-19*strike
			lean += 0.19*coil
		"blood","spirit","ritual":
			lean *= 0.45
			sink = -18*coil-11*strike
			tilt += 0.28*coil
	if stationary:
		lean *= 0.65
		sink *= 0.6
	if mode=="break":
		lean = -0.36*strike
	if mode=="intro" and role=="werewolf":
		tilt -= 0.79*strike
		lean -= 0.36*strike
	var hip := art.hip+Vector2(14*strike-9*coil,sink)
	var torso := Transform2D(lean,hip-art.hip.rotated(lean))
	var neck := torso*art.neck
	var head := Transform2D(tilt+lean*0.38,Vector2.ZERO)
	head.origin = neck-head.basis_xform(art.neck)
	var w := _hand(p)
	var grip := Vector2(w.x,w.y)
	var far: Vector2 = torso*art.offhand
	var active := minf(p,4-p)
	if not art.weapon and not bolt:
		var both := variant in [1,2] or heavy
		var goal := Vector2(252 if both else 167,116 if both else 187)
		far = far.lerp(Vector2(214,17 if both else 147),coil)
		far = far.lerp(goal,strike)
	if bolt:
		far = grip+Vector2.from_angle(w.z)*46
		if p<1:
			far = Vector2(114,39).lerp(far,smoothstep(0,1,p))
	elif role=="necromancer":
		far = torso*art.offhand+Vector2(4,-66)*coil+Vector2(30,-24)*strike
		_part("staff",art.offhand,far,-0.25*coil+0.42*strike)
		if tint.a==1:
			_glow(far+Vector2(0,-81).rotated(-0.25*coil+0.42*strike),68,active)
	elif role=="vampire" and skill=="blood_feast":
		far = far.lerp(Vector2(232,27),coil)
	if actor.burn and tint.a==1:
		anchors = PackedVector2Array([(head*art.eye-foot)*scale,(torso*art.hip.lerp(art.neck,.5)-foot)*scale,
			(grip-foot)*scale,(far-foot)*scale])
	if art.mesh.has("cape"):
		_part("cape",art.neck,neck,lean+lag*0.31)
	if art.mesh.has("back0"):
		_leg("front",hip,21*strike,0)
		_leg("back",hip,-14*strike,-absf(sin(p*PI))*17*intensity)
	_arm("far",torso,far)
	if art.mesh.has("farhand"):
		_part("farhand",art.offhand,far,lean)
	if art.mesh.has("anchor"):
		_part("anchor",art.offhand,far,lag*0.6)
	if art.mesh.has("cloth"):
		_part("cloth",art.hip,hip,lean*0.4+lag*0.22)
	_piece("chest",torso)
	_piece("head",head)
	if art.mesh.has("jaw"):
		var hinge := art.eye+Vector2(-17,11)
		_part("jaw",hinge,head*hinge+Vector2(0,coil*5),head.get_rotation()+0.44*coil)
	if tint.a==1 and art.kind in ["bone","tide","rot","beast","ritual","blood","armor","spirit"]:
		_glow(head*art.eye,12+14*coil,0.45+coil*0.5)
	if art.mesh.has("shield"):
		_part("shield",art.offhand,far+Vector2(-10*strike,-14*coil),0.32*lag)
	_arm("arm",torso,grip)
	if tint.a==1 and not stationary and p>1 and p<3.7 and intensity>0:
		draw_set_transform_matrix(Transform2D.IDENTITY)
		var width := 63 if heavy else (43 if art.weapon else 29)
		Ribbon.draw(self,_edge,contact-minf(145,contact+lead),contact+(140 if second else 0)+218,
			now,166,width,art.shade.lightened(0.43),art.shade,intensity)
	if art.weapon:
		_part("blade",art.hand,grip,w.z-(art.tip-art.hand).angle())
	if bolt:
		_crossbow(grip,w,p)
	_part("hand",art.hand,grip,(w.z-1.4)*0.23 if art.weapon else w.z-1.4)
	if tint.a==1 and not bolt:
		_glow(_point(w),22+23*coil,active*(0.43+0.36*coil))


func _piece(key: String,xform: Transform2D) -> void:
	xform.origin += root
	draw_set_transform_matrix(xform)
	draw_polygon(art.mesh[key],PackedColorArray([tint]),art.uv[key],art.atlas)
	for overlay in art.patches.get(key,[]):
		draw_polygon(art.mesh[overlay],PackedColorArray([tint]),art.uv[overlay],art.atlas)


func _part(key: String,pivot: Vector2,at: Vector2,rotation_: float) -> void:
	_piece(key,Transform2D(rotation_,at-pivot.rotated(rotation_)))


func _link(key: String,a: Vector2,b: Vector2) -> void:
	var pair: Array = art.bones[key]
	var bind: Vector2 = pair[1]-pair[0]
	var axis := bind.normalized()
	var along := (b-a)/bind.length()
	var normal := -along.normalized().orthogonal()
	var basis := Transform2D(along*axis.x-normal*axis.y,along*axis.y+normal*axis.x,Vector2.ZERO)
	basis.origin = a-basis.basis_xform(pair[0])
	_piece(key,basis)


func _leg(key: String,hip: Vector2,stride: float,lift: float) -> void:
	var pair: Array = art.bones[key+"0"]
	var ankle: Vector2 = art.bones[key+"1"][1]
	var end := ankle+Vector2(stride,lift)
	var knee: Vector2 = pair[1]+(hip-art.hip)*0.5+Vector2(stride*0.7-lift,lift*0.45)
	_link(key+"0",pair[0]+hip-art.hip,knee)
	_link(key+"1",knee,end)
	_part(key+"foot",ankle,end,-lift*0.018)


func _arm(key: String,torso: Transform2D,palm: Vector2) -> void:
	var a: Vector2 = torso*art.bones[key+"0"][0]
	var delta := palm-a
	var bend := sqrt(maxf(0,56*56-delta.length_squared()*0.25))
	var elbow := a.lerp(palm,0.5)+Vector2(-0.67,0.76)*bend
	_link(key+"0",a,elbow)
	_link(key+"1",elbow,palm)


func _glow(point: Vector2,r: float,power: float) -> void:
	draw_set_transform(root)
	draw_texture_rect(World2Fx.halo(),Rect2(point-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(art.shade,power*intensity))
	draw_circle(point,3,Color(art.shade.lightened(0.7),power))


func _crossbow(grip: Vector2,w: Vector3,p: float) -> void:
	var local := Transform2D(w.z,root+grip)
	_part("bow",Vector2(178,106),grip,w.z-0.14)
	draw_set_transform_matrix(local)
	var t := now-contact+150
	var loading := mode=="reload"
	var tension := smoothstep(0.2,1.0,p)
	if mode=="strike" and t>=0:
		tension = cos(t*0.25)*exp(-t/34)*0.27*intensity
	var nock := Vector2(26-36*tension,0)
	for side: int in [-1,1]:
		var tip := Vector2(33-8*tension,side*46)
		var limb := PackedVector2Array([Vector2(77,0),Vector2(66,side*26),tip])
		draw_polyline(limb,Color("#37251f"),7,true)
		draw_polyline(limb,Color("#b39976"),3,true)
		draw_line(tip,nock,Color("#d6ccac"),1.6,true)
	if mode!="strike" or t<0:
		var draw := smoothstep(0.0,1.0,p)
		var start := nock.lerp(Vector2(-40,-63),1-draw)
		var end := start+Vector2(92,0).rotated(-1.3*(1-draw))
		draw_line(start,end,Color("#dec69c"),3,true)
		draw_circle(end,4,art.shade)
		if loading:
			draw_line(Vector2.ZERO,Vector2.from_angle(p*4)*19,art.shade,5,true)


func _effects(p: float) -> void:
	draw_set_transform(root)
	if intensity<=0:
		if mode=="strike" and (caster or bolt):
			_flight()
		return
	var amount := minf(1,minf(p,4-p))*intensity
	var charge := maxf(0,1-absf(p-1))
	var w := _hand(p)
	var hand := Vector2(w.x,w.y)
	var color := art.shade
	var empowered := caster or role=="vampire" or mode=="intro"
	if role in ["drowned","drowned_fisherman","marine_ghost"]:
		_water(hand,p,amount)
	if mode=="break":
		for side in [-1,1]:
			draw_line(art.eye+Vector2(-20,side*22),art.eye+Vector2(20,-side*22),Color(color,amount),4,true)
		return
	if skill=="gaff_hook" and mode=="strike" and not missed:
		var hook := _point(w)
		var cord := PackedVector2Array()
		for j in 13:
			var u := j/12.0
			cord.append(art.offhand.lerp(hook,u)+Vector2(0,42*sin(PI*u)*charge))
		draw_polyline(cord,Color("#978466",amount),4,true)
		draw_arc(hook-Vector2(14,0),14,-1.7,PI,14,Color("#c1dad8",amount),6,true)
	if heavy or mode=="windup":
		# Two chevrons distinguish heavy attacks even without colour.
		var strength := amount*(1-smoothstep(2,2.4,p))
		for i in 2:
			var a := Vector2(156,-24+i*14-9*charge)
			draw_polyline(PackedVector2Array([a+Vector2(-19,-11),a,a+Vector2(19,-11)]),
				Color("#ffcf85",strength),4,true)
	if empowered:
		var sigil := 72+39*charge+15*float(boss)
		_seal(foot,sigil,p,amount)
		if boss:
			_glow(foot-Vector2(0,140),310,amount*0.28)
		for i in (18 if high else 6):
			var u := fposmod(i*0.618+p*0.39,1)
			var orbit := Vector2.from_angle(i*2.39+p*1.6)*(100*(1-u)+8)
			var q := hand+orbit
			draw_line(q,q-orbit.orthogonal()*0.13,Color(color,amount*u),3,true)
			draw_circle(q,1+u*2,Color(color.lightened(0.47),amount))
	if mode=="strike":
		if caster or bolt:
			_flight()
		elif role=="vampire" and skill=="blood_feast" and now>=contact and not missed:
			var u := clampf((now-contact)/330,0,1)
			for i in roundi(12*Settings.blood_intensity/100.0):
				var v := clampf(u*1.4-i*0.05,0,1)
				var drop := ((target-position)/scale-root).lerp(art.eye,v)
				drop.y -= sin(v*PI)*(40+i*6)
				draw_circle(drop,4,Color(color,sin(v*PI)*intensity))
		elif art.weapon and charge>0:
			var tip := _point(w)
			draw_line(tip-Vector2(16,0),tip+Vector2(16,0),Color(Color.WHITE,charge*amount),2,true)
	if not stationary and now>=contact:
		_ground(p,amount)


func _water(hand: Vector2,p: float,power: float) -> void:
	for i in (16 if high else 6):
		var u := fposmod(i*0.731+now*0.002,1)
		var point := hand if i%2 else foot-Vector2(10,155)
		point += Vector2(sin(i*3.93)*u*72,u*u*147)
		draw_line(point,point-Vector2(1,10*u),Color(art.shade.lightened(0.35),power*(1-u)),3,true)
	draw_set_transform(root+foot,p*0.01,Vector2(1,0.28))
	for i in 2:
		var u := fposmod(p*0.58+i*0.5,1.0)
		draw_arc(Vector2.ZERO,29+91*u,p+i,p+i+4,32,Color(art.shade,power*(1-u)),5,true)
	draw_set_transform(root)


func _seal(center: Vector2,r: float,p: float,power: float) -> void:
	draw_set_transform(root+center,0,Vector2(1,0.32))
	var ink := Color(art.shade,power*0.8)
	draw_arc(Vector2.ZERO,r,0,TAU,56,ink,3,true)
	var count := 12 if boss else 7
	for i in count:
		var axis := Vector2.from_angle(i*TAU/count+p*0.51)
		var rune := PackedVector2Array([axis*(r-8),axis.rotated(0.09)*(r-24),axis*(r-31)])
		draw_polyline(rune,ink,3,true)
		if boss:
			draw_line(axis*r,axis.rotated(PI/3)*r,Color(ink,0.36*power),2,true)
	draw_set_transform(root)


func launch_point() -> Vector2:
	var release := contact-(150 if bolt else 132)
	var w := _hand(_phase(release), release)
	var start := Vector2(w.x,w.y)
	if bolt:
		start += Vector2.from_angle(w.z)*82
	if role=="marine_ghost":
		start = _point(w)
	return position+(start-foot)*scale


func _flight() -> void:
	var release := contact-(150 if bolt else 132)
	var u := (now-release)/(contact-release)
	var start := (launch_point()-position)/scale-root
	for dest in aim_points:
		var end := (dest-position)/scale-root
		if missed:
			end += Vector2(32,-116)
		if skill=="haul_the_net" and u>=0 and u<=1:
			for i in 5:
				var spread := (i-2)*28*u
				draw_line(start,end+Vector2(0,spread),Color("#b5c5b7",intensity*u),3,true)
				var knot := start.lerp(end,i*0.25)
				var side := Vector2(0,14*i*u)
				draw_line(knot-side,knot+side,Color("#88afa2",intensity*u),3,true)
		if aim_points.size()>1 and now<contact:
			_seal(end+Vector2(0,116),84,now*0.005,smoothstep(-lead,contact,now)*intensity)
		if u<0 or u>1:
			continue
		var axis := start.direction_to(end)
		var head := start.lerp(end,u)
		var light := art.shade.lightened(0.46)
		if bolt:
			var tail := head-axis*92
			draw_line(tail,head,Color("#cfb38a"),4,true)
			for side in [-1,1]:
				var n: Vector2 = axis.orthogonal()*side
				draw_line(head,head-axis*14+n*6,light,4,true)
				draw_line(tail,tail+axis*16+n*6,art.shade,5,true)
			draw_line(tail-axis*80,tail,Color(light,0.45*intensity),2,true)
			continue
		for i in (3 if high else 1):
			var path := PackedVector2Array()
			var colors := PackedColorArray()
			for j in 17:
				var k := j/16.0
				var offset := sin(k*TAU+i*2.1-u*9)*(1-k)*34
				path.append(head-axis*minf(240,start.distance_to(head))*(1-k)+axis.orthogonal()*offset)
				colors.append(Color(art.shade.lerp(light,k),k*intensity))
			draw_polyline_colors(path,colors,6 if i==0 else 3,true)
		_glow(head,80 if boss else 50,1)
		if intensity<=0:
			draw_circle(head,8,light)
		if role=="necromancer":
			draw_circle(head,13,light)
			for i in [-1,1]:
				draw_circle(head+Vector2(i*6,-2),4,Color("#182a22"))
				draw_line(head+Vector2(i*4,7),head+Vector2(i*4,16),light,6)


func _ground(p: float,power: float) -> void:
	var u := clampf((now-contact)/330,0,1)
	var palette := {"grass":"899856","water":"77cee4","stone":"d5c9b0","soil":"9c7951","wood":"bf8655"}
	var surface := "water" if art.kind=="tide" else floor_kind
	var c := Color(palette[surface],(1-u)*power)
	var ground := foot+Vector2(46,0)
	for i in (13 if high else 6):
		var d := Vector2(cos(i*2.39)*103,-16-fmod(i*13.8,43))
		var pos := ground+Vector2(d.x*u,d.y*4*u*(1-u))
		if surface in ["wood","grass"]:
			draw_line(pos,pos+Vector2.from_angle(i+p*5)*11,c,3,true)
		elif surface=="stone":
			draw_line(pos,pos+d*0.09,c,2,true)
			draw_circle(pos,2.5,c)
		else:
			draw_circle(pos,3 if surface=="water" else 7,Color(c,c.a*0.6))
