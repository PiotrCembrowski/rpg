extends Node2D
## Stage-space choreography. The bind pose faces right in a 310 x 312 cell.
## Only BattleActor.offset moves. Neither combat slots nor target ranges change.
const Plates = preload("plates.gd")
const Ribbon = preload("ribbon.gd")
const TUNE = preload("feedback.tres")
const FOOT := Vector2(155,302.25)
const SIZE := Vector2(128.0/310,128.0/312)
const HIP := Vector2(157,157)
const SILVER := Color("#dce7f2")
const BLUE := Color("#859eb7")
const GOLD := Color("#fff2b0")
const AMBER := Color("#d6a33a")
# Wind, contact and follow-through. Each key sets the grip and edge angle.
const CUTS := {
	"aldric":[
		[Vector3(76,99,-116),Vector3(258,126,5),Vector3(210,186,66)],
		[Vector3(88,208,112),Vector3(238,143,-19),Vector3(206,65,-106)],
		[Vector3(120,12,-133),Vector3(249,108,25),Vector3(188,190,88)],
		[Vector3(184,198,151),Vector3(249,137,-9),Vector3(90,83,-153)],
		[Vector3(107,8,-148),Vector3(253,95,24),Vector3(184,212,100)]],
	"garron":[
		[Vector3(147,154,-39),Vector3(284,137,0),Vector3(292,140,6)],
		[Vector3(173,190,42),Vector3(272,155,-13),Vector3(249,88,-51)],
		[Vector3(164,66,-120),Vector3(273,109,18),Vector3(238,172,46)],
		[Vector3(133,118,-19),Vector3(282,110,-6),Vector3(293,104,-4)],
		[Vector3(129,153,-40),Vector3(307,126,-2),Vector3(317,130,0)]],
	"malachai":[
		[Vector3(148,39,-140),Vector3(268,112,25),Vector3(228,186,76)],
		[Vector3(193,194,88),Vector3(257,142,-12),Vector3(206,76,-77)],
		[Vector3(115,89,-106),Vector3(257,120,7),Vector3(210,171,57)],
		[Vector3(191,26,-129),Vector3(250,117,39),Vector3(228,201,87)]]
}
static var library := {}
var role: String
var skill: String
var plates: Plates
var joints: Array
var variant: int
var actor: BattleActor
var aim: Vector2
var facing: float
var dir: Vector2
var contact: float
var duration: float
var stop: float
var follow: float
var elapsed := 0.0
var critical: bool
var finish: bool
var upgraded: bool
var holy: bool
var heavy: bool
var melee: bool
var palette: Array[Color] = [SILVER,BLUE]
var reach := 92.0
var advance := Vector2.ZERO
var root := Vector2.ZERO
var tint := Color.WHITE
var shots: Array[Vector2] = []
var intensity := 1.0
var cancel := false
var prior_idle: bool
var owner_state: Combatant


func setup(body: BattleActor, action: String, target: Vector2, index: int, hit: float,
		end: float, hold: float, crit: bool, final: bool, enchanted: bool) -> void:
	actor = body
	prior_idle = actor.idle_on
	role = body.sprite_id
	skill = action
	aim = target
	contact = hit
	duration = end
	stop = hold
	critical = crit
	finish = final
	upgraded = enchanted
	heavy = action in ["oath_strike","reach_thrust","wrath_of_heaven"]
	holy = role=="malachai" or action in ["oath_strike","lords_command"]
	melee = role in CUTS and action in ["attack","oath_strike","reach_thrust"]
	variant = 4 if melee and heavy else index
	follow = minf((end-hit-hold)*0.43,210 if heavy else 150)
	if not library.has(role):
		library[role] = Plates.new(role)
	plates = library[role]
	joints = Plates.JOINTS[role]
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	dir = (target-body.feet).normalized()
	facing = 1.0 if dir.x>0.01 else -1.0
	scale = SIZE*Vector2(facing,1)
	position = body.feet
	intensity = Settings.motion_level
	if holy:
		palette = [GOLD,AMBER]
	elif heavy or critical or (role=="aldric" and variant==2):
		palette = [Color("#ffe3aa"),Color("#c68a43")]
	elif upgraded:
		palette = [Color("#fff6cf"),Color("#e2af55")]
	elif skill=="pinning_shot":
		palette = [Color("#cdfcff"),Color("#4fb3cc")]
	if melee:
		reach = {"aldric":144.0,"garron":166.0,"malachai":81.0}[role]
		var grip := _weapon(2)
		# Place the cutting edge (not the pommel) at the resolved target.
		var edge := Vector2(grip.x,grip.y)+Vector2.from_angle(grip.z)*reach*(0.78 if role=="aldric" else 1.0)
		advance = (aim-position)/scale-(edge-FOOT)



func sample(ms: float) -> void:
	if cancel:
		return
	if actor.dead or ms>=duration or (owner_state and owner_state.has_status("stunned")):
		release()
		return
	elapsed = ms
	actor.idle_on = false
	actor.sprite.visible = false
	actor.pose = self
	actor.offset = _travel(_phase(ms))*scale
	for g in actor.glows:
		g.rect.visible = false
	queue_redraw()


func release() -> void:
	if cancel:
		return
	cancel = true
	actor.offset = Vector2.ZERO
	actor.pose = null
	actor.sprite.visible = not actor.gone
	actor.idle_on = prior_idle and not actor.dead
	for g in actor.glows:
		g.rect.visible = not actor.dead
	hide()
	queue_free()


func _phase(ms: float) -> float:
	var wind := contact*(0.57 if heavy else 0.47)
	if ms<wind:
		return smoothstep(0,wind,ms)
	if ms<contact:
		var t := (ms-wind)/(contact-wind)
		return 1+t*t
	if ms<contact+stop:
		return 2
	var tail := ms-contact-stop
	if tail<follow:
		return 2+Timeline.ease_out_quad(tail/follow)
	return 3+smoothstep(follow,duration-contact-stop,tail)


func _travel(p: float) -> Vector2:
	if not melee:
		return Vector2.ZERO
	var wind := Vector2(-16,0)*intensity
	var over := advance+Vector2(12 if heavy else 6,0)
	if p<1:
		return wind*p
	if p<2:
		var rush := BattleTimelines._dash_s(sqrt(p-1))
		return wind.lerp(advance,rush)-Vector2(0,14*sin(PI*rush)*intensity)
	if p<3:
		return advance.lerp(over,p-2)
	return over*(4-p)


func _weapon(p: float) -> Vector3:
	var h: Vector2 = joints[2 if role=="aldric" else 3]
	var ready := Vector3(h.x,h.y,65 if role=="aldric" else -90)
	var keys: Array = CUTS[role][variant]
	var wind: Vector3 = keys[0]
	var touch: Vector3 = keys[1]
	var sweep: Vector3 = keys[2]
	var incline := clampf(atan2(dir.y,absf(dir.x))*0.5,-0.65,0.65)
	touch.z += rad_to_deg(incline)
	if critical or finish:
		sweep.z += signf(sweep.z-touch.z)*14
	var frames := [ready,wind,touch,sweep,ready]
	var i := mini(3,int(p))
	var a: Vector3 = frames[i]
	var b: Vector3 = frames[i+1]
	var w := a.lerp(b,p-i)
	# Retract the grip on recovery without spinning the blade through the head.
	if i==0 or i==3:
		w.z = a.z+wrapf(b.z-a.z,-180.0,180.0)*(p-i)
	w.z = deg_to_rad(w.z)
	return w


func _edge(ms: float) -> Vector4:
	var p := _phase(ms)
	var w := _weapon(p)
	var axis := Vector2.from_angle(w.z)
	var tip := root+Vector2(w.x,w.y)+axis*reach
	if role=="garron" and variant in [0,3,4]:
		axis = axis.orthogonal()
	return Vector4(tip.x,tip.y,axis.x,axis.y)


func _draw() -> void:
	if cancel:
		return
	var p := _phase(elapsed)
	if melee and (heavy or critical or finish) and intensity>0 and p>1 and p<3.6 and Settings.graphics=="high":
		tint = Color(palette[1],0.24*intensity*minf(1,3.6-p))
		_pose(_phase(maxf(0,elapsed-66)))
	tint = Color.WHITE
	# Ease the articulated figure back into its original painted silhouette.
	var rest := maxf(1-smoothstep(0,30,elapsed),smoothstep(duration-105,duration,elapsed))
	tint.a = 1-rest
	_pose(p)
	if rest>0:
		draw_set_transform(root)
		draw_texture(actor.textures.base,Vector2.ZERO,Color(Color.WHITE,rest))


func _pose(p: float) -> void:
	root = _travel(p)-FOOT
	var coil := maxf(0,1-absf(p-1))
	var strike := minf(clampf(p-1,0,1),4-p)
	var finish_pose := maxf(0,1-absf(p-3))
	var lean := -0.22*coil+0.29*strike+0.12*finish_pose
	var sink := 14*coil+8*strike+10*finish_pose
	if melee and variant==1:
		sink += 18*coil-11*strike
	if not melee:
		lean *= 0.46
		sink *= 0.42
		if role=="elira":
			sink += [0,20,-7,11][variant]*sin(PI*p/4)
	var hip := HIP+Vector2(17*strike-8*coil,sink)
	var torso := Transform2D(lean,hip-HIP.rotated(lean))
	var shoulder: Vector2 = torso*joints[0]
	var neck: Vector2 = torso*joints[4]
	var lag := sin(p*PI*0.68)*sin(PI*p/4)*intensity
	var stride := (22*strike+7*coil) if melee else 6*strike
	var back := Vector2(119-stride,302-19*absf(sin(p*PI))*intensity)
	var front := Vector2(201+stride,302)
	# A strike into the back rank passes behind the torso on its upswing.
	var behind := melee and dir.y < -0.75 and _weapon(p).y<135
	if behind:
		_swing(p,torso,shoulder)
	# Trailing fabric, two planted legs, cuirass, head, near arm and hand.
	if plates.points.has("cape"):
		_part("cape",Vector2(145,64),torso*Vector2(145,64),lean*0.35+0.31*lag)
	_bone("boot",Vector2(185,196),Vector2(201,302),hip+Vector2(28,39),front)
	_bone("leg",Vector2(137,188),Vector2(119,302),hip+Vector2(-20,31),back)
	_part("body",HIP,hip,lean)
	_part("lining",HIP,hip,lean)
	_part("head",joints[4],neck,lean*0.2+0.09*lag+dir.y*0.24*strike)
	if role=="aldric":
		_part("shield",joints[3],torso*joints[3]+Vector2(-19*strike,-18*coil),-0.31*coil+0.32*strike)
	if melee:
		if not behind:
			_swing(p,torso,shoulder)
	else:
		_gesture(p,torso,shoulder)


func _swing(p: float,torso: Transform2D,shoulder: Vector2) -> void:
	var recovery := smoothstep(3,4,p)
	var w := _weapon(p)
	var grip := Vector2(w.x,w.y)
	var axis := Vector2.from_angle(w.z)
	var near := grip
	if role!="aldric":
		var support := grip-axis*(111 if role=="garron" else 87)
		near = (torso*joints[2]).lerp(support,minf(1,p*1.6)*(1-recovery))
		_far_arm(torso,grip)
	if tint.a==1 and p>1:
		draw_set_transform_matrix(Transform2D.IDENTITY)
		var width := (67 if heavy or critical or finish else 42)*TUNE.ribbon_width
		Ribbon.draw(self,_edge,contact*0.56,contact+stop+follow,elapsed,170+stop,width,palette[0],palette[1],intensity)
	_weapon_art(grip,axis,p)
	if role!="aldric":
		_part("grip",joints[3],grip,w.z*0.2)
	_arm(shoulder,near)



func _part(key: String,pivot: Vector2,at: Vector2,angle: float,stretch := Vector2.ONE) -> void:
	var basis := Transform2D(angle,stretch,0,Vector2.ZERO)
	basis.origin = root+at-basis.basis_xform(pivot)
	draw_set_transform_matrix(basis)
	draw_polygon(plates.points[key],PackedColorArray([tint]),plates.uv[key],plates.texture)


func _bone(key: String,a: Vector2,b: Vector2,start: Vector2,end: Vector2) -> void:
	var delta := end-start
	var d := b-a
	if delta.length_squared()<1:
		return
	var axis := d.normalized()
	var m := delta/d.length()
	var normal := -m.normalized().orthogonal()
	var basis := Transform2D(m*axis.x-normal*axis.y,m*axis.y+normal*axis.x,Vector2.ZERO)
	basis.origin = root+start-basis.basis_xform(a)
	draw_set_transform_matrix(basis)
	draw_polygon(plates.points[key],PackedColorArray([tint]),plates.uv[key],plates.texture)


func _arm(shoulder: Vector2,hand: Vector2) -> void:
	var delta := hand-shoulder
	var bend := sqrt(maxf(0,52*52-delta.length_squared()*0.25))
	var elbow := shoulder.lerp(hand,0.5)-delta.normalized().orthogonal()*bend
	if role=="elira":
		elbow = shoulder.lerp(hand,0.5)+Vector2(-bend,bend*0.2)
	_bone("upper",joints[0],joints[1],shoulder,elbow)
	_bone("lower",joints[1],joints[2],elbow,hand)
	_part("hand",joints[2],hand,(hand-elbow).angle()-1.45)


func _far_arm(torso: Transform2D,grip: Vector2) -> void:
	var socket := torso*Vector2(181,88)
	var elbow := socket.lerp(grip,0.55)+Vector2(-6,18)
	_bone("upper",joints[0],joints[1],socket,elbow)
	_bone("lower",joints[1],joints[2],elbow,grip)


func _weapon_art(grip: Vector2,axis: Vector2,p: float) -> void:
	draw_set_transform(root)
	var tip := grip+axis*reach
	if role=="aldric":
		_part("blade",Vector2(133,166),grip,axis.angle()-1.156)
	else:
		var tail := grip-axis*(184 if role=="garron" else 188)
		draw_line(tail,tip,Color("#241b18")*tint,10)
		draw_line(tail,tip,Color("#987857")*tint,5)
		draw_line(tail,tail+axis*16,SILVER*tint,6)
		var pivot := Vector2(219,108) if role=="garron" else Vector2(215,92)
		_part("blade",pivot,tip-axis*pivot.y,axis.angle()+PI/2)
	if tint.a<1:
		return
	draw_set_transform(root)
	var power := sin(PI*p/4)*(0.8 if upgraded or heavy else 0.38)
	var edge := axis.orthogonal()*4
	if role!="malachai":
		draw_line(grip+axis*25+edge,tip,Color(palette[0],power),2.2,true)
	var size := Vector2.ONE*(55 if heavy or holy else 30)
	draw_texture_rect(World2Fx.halo(),Rect2(tip-size,size*2),false,Color(palette[0],power*intensity))


## Local hand path shared with the airborne flask. Its 400 ms arrival
## coincides with BattleTimelines applying the resolved action.
func flask_hand(ms: float) -> Vector2:
	var h: Vector2 = joints[2]
	var gather := h+Vector2(-12,10)
	var lift := Vector2(180,63)
	var release := Vector2(253,89)
	if ms<70: return h.lerp(gather,smoothstep(0,70,ms))
	if ms<192: return gather.lerp(lift,smoothstep(70,192,ms))
	if ms<240: return lift.lerp(release,smoothstep(192,240,ms))
	return release.lerp(h,smoothstep(280,810,ms))


func _gesture(p: float,torso: Transform2D,shoulder: Vector2) -> void:
	if skill in ["smite","item:holy_water","item:greater_holy_water"]:
		var other: Vector2 = torso*joints[3]
		if role=="elira":
			_draw_bow(torso,other,.57,other-Vector2.from_angle(.57)*30,0)
		elif role!="aldric":
			reach = 108 if role=="garron" else 92
			_far_arm(torso,other)
			_weapon_art(other,Vector2.UP.rotated(-.12),p)
			_part("grip",joints[3],other,0)
		_arm(shoulder,flask_hand(elapsed))
		return
	if role=="elira":
		_bow(torso,shoulder)
		return
	var lift := smoothstep(0,1.3,p)*(1-smoothstep(2.5,4,p))
	var cast := smoothstep(1.3,2,p)*(1-smoothstep(2,3.8,p))
	if role=="aldric":
		var h: Vector2 = torso*joints[2]+Vector2(70,-114)*lift
		_weapon_art(h,Vector2.from_angle(lerpf(1.156,-1.69,lift)+cast*0.5),p)
		_arm(shoulder,h)
		return
	var offensive := skill in ["smite","exorcism","wrath_of_heaven"]
	var grip: Vector2 = torso*joints[3]+Vector2(2,-61)*lift+Vector2(38,28)*cast
	var palm: Vector2 = torso*joints[2]+Vector2(37,-75)*lift
	palm += (Vector2(65,13) if offensive else Vector2(6,-51))*cast
	match skill:
		"prayer":
			palm = palm.lerp(Vector2(169,89),lift)
			grip += Vector2(-15,46)*lift
		"sanctuary":
			palm += Vector2(48,103)*cast
			grip.y += 95*cast
		"divine_protection":
			palm += Vector2(72,34)*cast
		"last_sacrament":
			palm += Vector2(-40,55)*cast
		"exorcism":
			grip += Vector2(-64,-14)*lift
			palm += Vector2(13,-57)*cast
		"wrath_of_heaven":
			palm += Vector2(-82,-54)*lift*(1-cast)
			grip += Vector2(16,-26)*lift
		"absolution":
			palm += Vector2(64,78)*cast
	_far_arm(torso,grip)
	_weapon_art(grip,Vector2.UP.rotated(-0.2*lift+cast*(0.83 if offensive else 0.21)),p)
	_part("grip",joints[3],grip,0)
	_arm(shoulder,palm)
	draw_set_transform(root)
	var r := 54*lift
	draw_texture_rect(World2Fx.halo(),Rect2(palm-Vector2.ONE*r,Vector2.ONE*2*r),false,Color(GOLD,lift*intensity))
	for i in 9:
		var dot := palm+Vector2.from_angle(i*TAU/9+p*2)*(39-22*lift+60*cast)
		draw_circle(dot,2,Color(GOLD,lift*intensity))


# Use the same nocked arrowhead in the draw pose and the projectile timeline.
func launch(index: int) -> Vector2:
	var hand := position+(Vector2(254,94+[-3,18,-16,10][variant])-FOOT)*scale
	return hand+hand.direction_to(shots[index])*9


func _bow(torso: Transform2D,shoulder: Vector2) -> void:
	var index := clampi(int((elapsed-85)/70),0,shots.size()-1)
	var time := elapsed-120-70*index
	var lift := smoothstep(0,88,elapsed)*(1-smoothstep(130,520,time))
	var axis := ((shots[index]-launch(index))/scale).normalized()
	var angle := lerp_angle(0.57,axis.angle(),lift)
	var kick := exp(-maxf(0,time)/80)*smoothstep(0,25,time)
	var grip: Vector2 = (torso*joints[3]).lerp(Vector2(254,94+[-3,18,-16,10][variant]),lift)
	grip += Vector2(-10,-16)*kick
	var draw := smoothstep(-38,-6,time)*(1-smoothstep(0,18,time))
	var vibration := sin(maxf(0,time)*0.28)*kick*8*intensity
	var nock := grip+Vector2(-30-42*draw+vibration,0).rotated(angle)
	var wrist: Vector2 = (torso*joints[2]).lerp(Vector2(98,43),smoothstep(0,36,elapsed))
	wrist = wrist.lerp(nock,smoothstep(36,80,elapsed))
	wrist -= Vector2(77,-5)*kick
	wrist = wrist.lerp(torso*joints[2],1-lift)
	_draw_bow(torso,grip,angle,nock,draw)
	if time<0 and elapsed>32:
		var point := wrist+Vector2.from_angle(lerp_angle(-1.9,angle,smoothstep(32,79,elapsed)))*94
		draw_line(wrist,point,Color("#dfc397"),3,true)
		draw_circle(point,4,palette[0])
	_arm(shoulder,wrist)


func _draw_bow(torso: Transform2D,grip: Vector2,angle: float,nock: Vector2,draw: float) -> void:
	_far_arm(torso,grip)
	draw_set_transform(root+grip,angle)
	for side: int in [-1,1]:
		var tip := Vector2(-34-9*draw,side*(99-7*draw))
		var limb := PackedVector2Array()
		for j in 17:
			var u := j/16.0
			limb.append(Vector2(tip.x*smoothstep(0.21,1,u)+sin(PI*u)*4,tip.y*u))
		draw_polyline(limb,Color("#37221b"),8,true)
		draw_polyline(limb,Color("#c19865"),4,true)
		draw_line(tip,(nock-grip).rotated(-angle),Color("#efdbae"),1.7,true)
		draw_circle(tip,3,palette[0])
	_part("grip",joints[3],grip,angle)
	draw_set_transform(root)
