extends Node2D
## Bounded per-combatant emitter. Geometry is sampled from age and seed so
## a replay consumes neither the combat RNG nor a node per particle.
const TUNE = preload("feedback.tres")
const PALETTE := {
	"flesh":"8b1724","rot":"541b24","bone":"d8cead","water":"49bcd0",
	"blood":"c52247","metal":"ffce77","leather":"896347","wood":"ae8051",
	"spirit":"77dcd0","stone":"928b83","ward":"ffe28d","shield":"bedaff",
	"fur":"b69873","holy":"ffd76a","dark":"b08aff","fire":"ff883a",
	"poison":"98cf58","ice":"acdeff","lightning":"ded2ff","dust":"ae9980"
}
const MATERIAL := {
	"aldric":"metal","garron":"metal","elira":"leather","revenant":"metal",
	"bandit":"leather","bandit_crossbow":"leather","skeleton":"bone","ghoul":"rot",
	"zombie":"rot","drowned":"water","drowned_fisherman":"water","werewolf":"fur",
	"wraith":"spirit","marine_ghost":"water","necromancer":"spirit","vampire":"blood"
}
const WEAPON := {
	"aldric":"sword","elira":"arrow","garron":"spear","malachai":"mace",
	"thief":"dagger","bandit_crossbow":"crossbow","hooligan":"mace","brawler":"dagger",
	"werewolf":"claws","zombie":"claws","ghoul":"claws","vampire":"claws",
	"drowned":"unarmed","drowned_fisherman":"spear","wraith":"spell",
	"necromancer":"spell","marine_ghost":"spell"
}
const SKILLS := {
	"oath_strike":"greatsword","sundering_chop":"greatsword","blood_feast":"bite",
	"death_knell":"spell","drowning_dirge":"spell","river_retch":"spell","haul_the_net":"spell"
}
const ELEMENT := {
	"burning":"fire","poison":"poison","blood_feast":"blood","shadow_bolt":"dark",
	"soul_drain":"dark","death_knell":"dark","undertow":"water","tidal_wave":"water",
	"river_retch":"water","drowning_dirge":"water","haul_the_net":"water"
}
const BLOOD := ["rot","flesh","blood"]
var bursts: Array[Dictionary] = []
var serial := 0


static func describe(target: Combatant, e: Dictionary, context: Dictionary, before: int) -> Dictionary:
	var by: String = e.get("by","")
	var action: String = context.get("skill","")
	var tick := by in BattleState.DOT_STATUSES or by in BattleState.END_DOT_STATUSES
	var amount: int = mini(int(e.get("amount",0)),maxi(0,before-int(e.get("hp",0))))
	var tier := TUNE.severity(float(amount)/maxi(1,target.max_hp))
	var fatal: bool = e.get("killed",false)
	var crit: bool = e.get("crit",false)
	var weapon: String = SKILLS.get(action,WEAPON.get(context.get("role",""),"sword"))
	var surface: String = MATERIAL.get(target.def_id,"flesh")
	var element: String = ELEMENT.get(by if tick else action,"")
	if e.get("holy",false): element = "holy"
	if e.get("element","") in PALETTE: element = e.element
	var outcome := "hit"
	if e.t=="miss":
		outcome = "miss"
	elif e.t=="no_effect":
		outcome = "immune"
	elif by=="sacrament" or amount<=0 or target.has_status("divine_protection"):
		outcome = "ward"
	elif not tick and (target.has_status("guard") or context.get("redirect","")==target.id):
		outcome = "block"
	if outcome!="hit":
		surface = "shield" if outcome=="block" else "ward"
		element = ""
	if Settings.blood_intensity==0:
		if surface in BLOOD: surface = "dust"
		if element=="blood": element = ""
	var color := Color(PALETTE.get(element,PALETTE[surface]))
	return {"tier":tier,"crit":crit,"fatal":fatal,"weapon":weapon,"surface":surface,
		"tick":tick,"element":element,"outcome":outcome,"color":color,"role":target.def_id,
		"pause":TUNE.pause(tier,crit,fatal) if not tick and outcome in ["hit","block"] else 0.0}


func _ready() -> void:
	set_process(false)


func emit_hit(hit: Dictionary) -> void:
	if Settings.motion_level==0: return
	if bursts.size()>=4: bursts.pop_front()
	serial += 1
	var b := hit.duplicate()
	b.age = 0.0
	b.seed = serial*2.39
	b.life = 420.0 if b.tick or b.outcome!="hit" else 610.0+62*b.tier
	b.power = 0.34 if b.tick else (0.53+b.tier*0.19+0.38*float(b.crit))
	b.count = int((9+13*b.power)*Settings.motion_level*(1 if Settings.graphics=="high" else 0.5))
	if b.tick: b.count = mini(6,b.count)
	bursts.append(b)
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	if bursts.is_empty(): return
	for i in range(bursts.size()-1,-1,-1):
		var b := bursts[i]
		b.age += delta*1000*Settings.battle_speed_mult()
		if b.age>=b.life: bursts.remove_at(i)
	if bursts.is_empty(): set_process(false)
	queue_redraw()


func _draw() -> void:
	for b in bursts:
		if not Rect2(-88,-88,816,536).has_point(b.point): continue
		var u: float = b.age/b.life
		var p: Vector2 = b.point
		var axis: Vector2 = b.axis
		var a := (1-u)*Settings.motion_level
		var r: float = 11+40*b.power*sqrt(u)
		var c: Color = b.color
		var hot := Color("#fff4d0") if b.crit else c.lightened(0.55)
		if b.outcome=="miss":
			for i in 2:
				var pos := p+axis*(u*62-26)+axis.orthogonal()*(i*6-27)
				draw_line(pos-axis*24,pos,Color("#dbe9ef",a*0.42),1,true)
			continue
		if b.outcome in ["immune","ward","block"]:
			draw_arc(p,r,0,TAU,40,Color(c,a),1.6,true)
			draw_arc(p,r*0.81,axis.angle()+2,axis.angle()+4,20,Color(hot,a),3,true)
			if b.outcome!="block": continue
		if Settings.damage_flashes and TUNE.enable_damage_flash and not b.tick:
			var size: Vector2 = Vector2.ONE*(36+41*b.power)
			draw_texture_rect(World2Fx.halo(),Rect2(p-size,size*2),false,Color(hot,pow(1-u,9)*a*TUNE.flash_strength))
		if b.outcome=="hit" and not b.tick:
			_contact(b,p,axis,r,Color(hot,a*maxf(0,1-3*u)))
		_magic(b,p,r,u,a)
		_debris(b,p,axis,u,a)


func _contact(b: Dictionary,p: Vector2,d: Vector2,r: float,c: Color) -> void:
	if c.a<=0: return
	match b.weapon:
		"sword","greatsword","axe","claws":
			var count := 3 if b.weapon=="claws" else 1
			for i in count:
				var offset := d*(i-0.5*(count-1))*6
				var angle := d.angle()-0.45
				draw_arc(p+offset-d.rotated(-0.45)*r,r,angle-0.92,angle+0.92,18,c,3 if b.weapon=="greatsword" else 1.5,true)
		"arrow","spear","crossbow","dagger":
			var l := r*(0.62 if b.weapon=="dagger" else 1.3)
			draw_colored_polygon(PackedVector2Array([p-d*l,p+d.orthogonal()*2,p+d*l,p-d.orthogonal()*2]),c)
		"mace","hammer","shield","unarmed":
			draw_arc(p,r,0,TAU,36,c,2,true)
		"bite":
			for i: int in [-1,1]:
				draw_arc(p+d*i*4,r*0.55,d.angle()+i*1.57-1,d.angle()+i*1.57+1,12,c,2,true)


func _magic(b: Dictionary,p: Vector2,r: float,u: float,a: float) -> void:
	var c := Color(b.color,a)
	var wet: bool = b.surface=="water" or b.water
	if wet:
		draw_set_transform(b.floor,0,Vector2(1,0.24))
		draw_arc(Vector2.ZERO,14+51*u,0,TAU,42,Color("#65d9df",a*0.8),1.7,true)
		draw_set_transform(Vector2.ZERO)
	if b.surface=="bone" and (b.crit or b.tier>=3):
		for i in 3:
			var start := p+Vector2(0,9*i-9)
			var smoke := PackedVector2Array()
			for j in 13:
				var k := j/12.0
				smoke.append(start+Vector2(b.axis.x*k*r,-k*r*0.71+sin(k*7+u*5+i)*6))
			draw_polyline(smoke,Color("#a1ffda",a*0.71),1.2,true)
	if b.surface=="water" or b.surface=="blood" or b.element=="blood":
		var col := Color(PALETTE[b.surface],a)
		if b.surface=="blood": col.a *= Settings.blood_intensity/100.0
		draw_arc(p,r,-2+u*5,1.9+u*5,32,col,2.4*a+0.2,true)
	if b.element=="holy":
		for i in 8:
			var d := Vector2.from_angle(PI*i/4+u)
			draw_line(p+d*r,p+d.rotated(PI/2)*r,c,1,true)
		draw_arc(p,r,0,TAU,40,c,1,true)
	if b.element in ["dark","fire","lightning","ice"]:
		for i in 5:
			var d := Vector2.from_angle(i*2.39+b.seed)
			draw_polyline(PackedVector2Array([p,p+d*r*0.37,p+d.rotated(0.55)*r*0.6,p+d*r]),c,1.4,true)
	if b.surface in ["spirit","rot","blood","water"] or b.element in ["dark","fire","poison","holy","ice"]:
		var mist := Color(b.color,0.3*a)
		if b.surface=="rot": mist = Color("#98ae53",0.26*a)
		if b.element=="holy" and b.role=="vampire": mist = Color("#160f21",0.87*a)
		for i in (5 if Settings.graphics=="high" else 2):
			var q := p+Vector2(sin(i*2.4+u*4)*19,-u*(23+7*i))
			draw_texture_rect(World2Fx.halo(),Rect2(q-Vector2.ONE*21,Vector2.ONE*42),false,mist)


func _debris(b: Dictionary,p: Vector2,axis: Vector2,u: float,a: float) -> void:
	var base := Color(PALETTE[b.surface])
	var gore: bool = b.surface in BLOOD
	for i in b.count:
		var seed: float = i*2.39996+b.seed
		var v := (u-(0.16 if i%3==0 else 0.0))*1.36
		if v<0 or v>1: continue
		if gore and i*100>=b.count*Settings.blood_intensity: continue
		var rays: bool = b.crit or b.weapon in ["hammer","mace","shield"]
		var spread := 0.35 if b.weapon in ["arrow","dagger","crossbow","spear"] else 1.35
		var d := axis.rotated(seed if rays else sin(seed)*spread)
		var speed: float = (42+31*cos(seed*1.7))*b.power
		var q := p+d*speed*(1-pow(1-v,3))
		if b.tier>=3 and not b.water and i%5==1 and b.surface in ["leather","metal","fur","flesh"]:
			q = b.floor+Vector2(d.x*speed*v,-18*sin(v*PI))
			draw_circle(q,2.4,Color("#b09b7e",a*0.56))
			continue
		var radius := 0.8+1.35*absf(sin(seed*8))
		var c := base.lightened(0.13*absf(cos(seed)))
		if i%2==0 and b.element!="": c = b.color
		if b.surface=="bone" and i%3==0: c = Color("#9cd6ba") if b.crit else Color("#99643c")
		var floaty: bool = b.surface in ["spirit","blood"] or b.element in ["poison","dark","holy","fire"]
		q.y += -37*v if floaty else 94*v*v-41*v
		if b.element=="holy" and b.role=="vampire": c = c.lerp(Color("#110c14"),v)
		c.a = a*(1-v*v)
		if q.y>=b.floor.y:
			q.y = b.floor.y
			draw_line(q-Vector2(2,0),q+Vector2(2,0),c,1.2,true)
		elif b.surface in ["metal","shield","spirit"] or b.element in ["fire","lightning"]:
			draw_line(q-d*radius*4,q,c,1.4,true)
		elif b.surface in ["bone","wood","leather","stone","fur"] or b.element=="ice":
			var edge := d.rotated(v*7)*radius
			draw_colored_polygon(PackedVector2Array([q-edge,q+edge*1.65,q+edge.orthogonal()]),c)
		else:
			draw_circle(q,radius,c)
