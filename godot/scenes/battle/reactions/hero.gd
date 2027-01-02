extends "../strikes/rig.gd"
## Use the same hand, shaft and armour registrations as the offensive rig.
func _draw() -> void:
	var r := get_parent() as Node2D
	root = -FOOT
	var x: float = r.force.x
	var y: float = r.force.y
	var w: float = r.weight
	var lag: float = r.drag
	var tired: float = r.fatigue*(0.8+0.2*r.breath)
	var compression := 1.4 if r.weapon in ["hammer","mace","shield","unarmed"] else 1.0
	var lean := x*0.37+y*0.17+0.13*tired
	match role:
		"aldric":
			lean -= 0.13*lag
		"elira":
			lean += 0.15*lag
			compression *= 1.28
		"garron":
			lean *= 0.73
		"malachai":
			lean += 0.18*lag
			compression *= 0.74
	var hip := HIP+Vector2(21*x,compression*17*w+y*16+6*tired)
	var torso := Transform2D(lean,hip-HIP.rotated(lean))
	var neck: Vector2 = torso*joints[4]
	var shoulder: Vector2 = torso*joints[0]+Vector2(-10*x,9*w)
	if plates.points.has("cape"):
		_part("cape",Vector2(145,64),torso*Vector2(145,64),lean*0.4-0.51*lag)
	_bone("boot",Vector2(185,196),Vector2(201,302),hip+Vector2(28,39),Vector2(201+9*w,302))
	_bone("leg",Vector2(137,188),Vector2(119,302),hip+Vector2(-20,31),Vector2(119-13*w,302-7*absf(lag)))
	_part("body",HIP,hip,lean)
	_part("lining",HIP,hip,lean)
	_part("head",joints[4],neck,lean+0.37*r.snap*r.axis.x+0.28*y+0.12*tired)
	var grip: Vector2 = torso*joints[3]+Vector2(-21*x,28*lag+15*tired)
	var wrist: Vector2 = torso*joints[2]+Vector2(-42*x,-16*w+16*lag+7*tired)
	if r.critical and role!="aldric":
		wrist = wrist.lerp(torso*Vector2(167,117),clampf(w*0.88,0,1))
	if role=="aldric":
		var brace: float = r.snap if r.guarded else 0.0
		_part("shield",joints[3],grip+Vector2(-18,-45)*brace,0.24*lag+0.12*brace*sin(r.age*0.18))
		_weapon_art(wrist,Vector2.from_angle(1.156-0.58*lag-0.28*w+0.07*tired),0)
	elif role=="elira":
		# The resting bow uses the same string and limbs as the draw.
		var angle := 0.57+lean-0.48*lag
		_draw_bow(torso,grip,angle,grip-Vector2.from_angle(angle)*30,0)
	else:
		reach = 108 if role=="garron" else 92
		_far_arm(torso,grip)
		_weapon_art(grip,Vector2.UP.rotated(lean-0.42*lag+0.15*tired),0)
		_part("grip",joints[3],grip,lean)
	_arm(shoulder,wrist)
