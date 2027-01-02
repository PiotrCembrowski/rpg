extends "../enemies/assault.gd"
## Receiver poses share the exact atlas registration with the attack rig.
func _draw() -> void:
	var r := get_parent() as Node2D
	root = -foot
	var w: float = r.weight
	var x: float = r.force.x
	var y: float = r.force.y
	var lag: float = r.drag
	var snap: float = r.snap
	var lean := 0.36*x+0.17*y
	var tilt: float = lean+0.4*snap*r.axis.x+0.21*y
	var drop := 16*w+21*y
	var swing := 0.54*lag
	var near := Vector2(-30*x,34*lag)
	var off := Vector2(23*x,-26*w)
	var rattle := sin(r.age*0.135)*snap
	match art.kind:
		"bone","armor":
			lean *= 1.55 if art.kind=="bone" else 0.94
			tilt += rattle*0.33-0.60*lag
			swing += 0.28*rattle-0.48*x
			near.x -= 36*x
		"rot":
			lean += lag*0.5
			tilt += 0.93*lag
			off += Vector2(-49*x,66*w)
			near.y -= 69*lag
			drop += (39 if role=="ghoul" else 22)*w
		"tide":
			lean += x*0.18
			tilt -= 0.52*lag
			off.y += (72 if role=="drowned_fisherman" else 41)*lag
		"beast":
			drop += 43*w
			tilt -= 0.4*snap
			near += Vector2(22*w,-38*w)
			off += Vector2(-23*w,42*w)
		"blood":
			lean *= 0.82
			drop -= 33*w
			if r.element=="holy":
				near = (art.eye-art.hand)*minf(1,w*1.5)
				off = (art.eye-art.offhand+Vector2(12,18))*minf(1,w*1.45)
		"ritual","spirit":
			drop -= (33 if role=="wraith" else 48)*w
			off.y -= 51*lag
			near.x -= 39*x
		"knife","fist","steel","bolt":
			near.y += 22*w
			off.y -= 46*lag
			if role in ["brawler","hooligan"]: lean += 0.31*lag
			if role=="thief": drop += 22*w
			if bolt: swing -= 0.48*w
	if r.element=="holy" and actor.burn:
		match art.kind:
			"bone","armor":
				lean -= .35*w
				tilt -= .69*w
				off += Vector2(18,-30)*w
			"rot":
				near = (art.hip.lerp(art.neck,.5)-art.hand)*w
				off = (art.neck-art.offhand)*w
				tilt -= .68*w
			"tide","blood":
				tilt -= .61*w
				lean -= .23*w
			"spirit","ritual":
				drop -= 33*w
				near += Vector2(-14,38)*w
	var hip := art.hip+Vector2(19*x,drop)
	var torso := Transform2D(lean,hip-art.hip.rotated(lean))
	var neck := torso*art.neck
	var head := Transform2D(tilt,neck-art.neck.rotated(tilt))
	var grip := torso*art.hand+near
	var far := torso*art.offhand+off
	if actor.burn:
		anchors = PackedVector2Array([(head*art.eye-foot)*scale,(torso*art.hip.lerp(art.neck,.5)-foot)*scale,
			(grip-foot)*scale,(far-foot)*scale])
	if bolt: far = grip+Vector2.RIGHT.rotated(swing)*45
	if role=="vampire" and (r.critical or r.tier>=3) and high:
		tint = Color(0.16,0.07,0.19,0.47*w)
		_part("cape",art.neck,neck-Vector2(44*x,0),lean-lag)
		tint = Color.WHITE
	if art.mesh.has("cape"):
		_part("cape",art.neck,neck,lean-0.64*lag)
	if art.mesh.has("back0"):
		_leg("front",hip,13*w,0)
		_leg("back",hip,-18*w,-9*absf(lag))
	_arm("far",torso,far)
	if art.mesh.has("farhand"): _part("farhand",art.offhand,far,lean)
	if art.mesh.has("anchor"): _part("anchor",art.offhand,far,swing)
	if art.mesh.has("staff"): _part("staff",art.offhand,far,lean-swing)
	if art.mesh.has("cloth"): _part("cloth",art.hip,hip,lean*0.38-0.37*lag)
	_piece("chest",torso)
	_piece("head",head)
	if art.mesh.has("jaw"):
		var hinge := art.eye+Vector2(-17,11)
		_part("jaw",hinge,head*hinge,tilt+(0.98 if actor.burn else 0.46)*w+0.17*rattle)
	if art.mesh.has("shield"): _part("shield",art.offhand,far,lean+rattle*0.18)
	_arm("arm",torso,grip)
	if art.weapon: _part("blade",art.hand,grip,lean-swing)
	if bolt: _part("bow",Vector2(178,106),grip,swing)
	_part("hand",art.hand,grip,lean-swing)
	if art.kind in ["bone","armor","tide","blood","ritual"] and Settings.damage_flashes:
		_glow(head*art.eye,20,clampf(w+rattle,0,1)*(0.0 if r.critical and art.kind=="bone" and r.age<100 else 1.0))
