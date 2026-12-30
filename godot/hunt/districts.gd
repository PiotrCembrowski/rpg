extends Node2D
## Ground details are under the actor layer. Drifting vapour and sparks go above.
var streets: HuntStreets
const OAK := Color("#69452f")
const EDGE := Color("#a87c50")
const BONE := Color("#beb295")
const SHADE := Color("#151116")
const TEAL := Color("#80dfd9")


static func ground(s: HuntStreets) -> void:
	for z: HuntTerritory in CityHunt.ZONES.values():
		var p := s.project(z.center)
		if p.distance_to(s.town.cam_pos)>550:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = z.id.hash()
		var troubled: bool = s.mist[z.id]>0
		if troubled and z.id in ["gate","graves","trail"]:
			for i in 13:
				var a := p+Vector2(rng.randf_range(-113,110),rng.randf_range(-45,46))
				var b := a+Vector2.from_angle(i)*6
				s.draw_line(a,b,BONE)
				s.draw_circle(a,1,BONE)
				s.draw_circle(b,1,BONE)
		match z.id:
			"gate","graves":
				var grave := p+Vector2(12,21)
				for i in 95:
					s.draw_circle(grave+Vector2(rng.randf_range(-20,20),rng.randf_range(-6,6)),3,Color("#37261e") if i%2 else Color("#211a18"))
				if z.id == "graves":
					for i in 6:
						var plank := grave+Vector2(i*6-18,3)
						s.draw_line(plank,plank+Vector2(7,-9-i%3*3),OAK,5)
					s.draw_line(grave-Vector2(18,0),grave+Vector2(14,0),EDGE,2)
					_crypt(s,p+Vector2(12,-54))
				for i in 5:
					var light := p+Vector2(-55+i*5,12+i%2*4)
					s.draw_line(light,light-Vector2(0,5),BONE,2)
					light.y -= 6
					s.draw_circle(light,1.3,Color("#ffdb84"))
					s.draw_texture_rect(World2Fx.halo(),Rect2(light-Vector2(12,12),Vector2(24,24)),false,Color(1,0.55,0.15,0.45+sin(s.clock*9+i)*0.14))
			"bank":
				var boat := p+Vector2(96,-43)
				s.draw_colored_polygon(PackedVector2Array([boat+Vector2(-37,1),boat+Vector2(18,-12),boat+Vector2(38,-6),boat+Vector2(20,6),boat+Vector2(-20,11)]),OAK)
				s.draw_line(boat+Vector2(-31,1),boat+Vector2(29,-5),SHADE,8)
				for i in 3:
					var seat := boat+Vector2(15*i-22,5-2*i)
					s.draw_line(seat,seat+Vector2(8,-11),EDGE,3)
				s.draw_line(boat-Vector2(14,14),boat+Vector2(23,14),EDGE,2)
			"trail":
				s.draw_line(p,p+Vector2(-21,7),Color("#8c8981"),3)
				s.draw_line(p+Vector2(-3,-6),p+Vector2(2,7),EDGE,2)
				s.draw_circle(p+Vector2(14,2),9,SHADE)
				s.draw_circle(p+Vector2(14,2),7,OAK)
				s.draw_circle(p+Vector2(14,2),3,BONE)
			"park":
				for i in 72:
					var leaf := p+Vector2(rng.randf_range(-135,132),rng.randf_range(-58,70))
					s.draw_line(leaf,leaf+Vector2(3,1),EDGE if i%2 else OAK,2)
				for side in [-1,1]:
					var bench := p+Vector2(110*side,26)
					for i in 5:
						var a := bench+Vector2(i*9,i*4)
						s.draw_line(a,a-Vector2(0,15 if i!=2 else 6),OAK,4)
					s.draw_line(bench-Vector2(0,10),bench+Vector2(34,6),EDGE,2)
					s.draw_line(bench,bench+Vector2(34,16),OAK,5)
				if troubled:
					s.draw_rect(Rect2(p+Vector2(87,28),Vector2(13,9)),OAK)
					s.draw_circle(p+Vector2(94,32),2,EDGE)


static func _crypt(s: Node2D,p: Vector2) -> void:
	s.draw_rect(Rect2(p-Vector2(25,34),Vector2(50,34)),Color("#36343e"))
	for i in 6:
		for j in 4:
			s.draw_rect(Rect2(p+Vector2(-26+13*j,-6*i-5),Vector2(12,5)),Color("#535059") if (i+j)%3 else Color("#46464e"))
	s.draw_colored_polygon(PackedVector2Array([p+Vector2(-32,-36),p+Vector2(0,-55),p+Vector2(32,-36)]),Color("#25232c"))
	s.draw_line(p-Vector2(30,35),p-Vector2(0,55),BONE,2)
	s.draw_circle(p-Vector2(0,20),10,SHADE)
	s.draw_rect(Rect2(p-Vector2(10,20),Vector2(20,20)),SHADE)
	for i in 5:
		s.draw_line(p+Vector2(i*4-8,0),p+Vector2(i*4-8,-25),OAK)


func _draw() -> void:
	var t := streets.clock*Settings.motion_level
	for z: HuntTerritory in CityHunt.ZONES.values():
		var p := streets.project(z.center)
		if p.distance_to(streets.town.cam_pos)>510:
			continue
		var strength: float = streets.mist[z.id]
		for i in 12:
			var a := p+Vector2(125*sin(i*7+t*0.19),48*cos(i*4.2+t*0.24))
			draw_texture_rect(World2Fx.halo(),Rect2(a-Vector2(94,14),Vector2(188,28)),false,Color(0.62,0.81,0.86,0.12*strength))
			if strength>0:
				draw_circle(a-Vector2(8,fmod(i*13+t*6,45)),0.85,Color(TEAL,strength*0.73))
		if z.id == "graves":
			draw_texture_rect(World2Fx.halo(),Rect2(p-Vector2(40,119),Vector2(100,90)),false,Color(TEAL,strength*0.38))
	for a in streets.actors:
		var p := streets.project(a.feet())
		if p.distance_to(streets.town.cam_pos)>450:
			continue
		if a.mode == HuntPatrol.Mode.SUSPICIOUS:
			draw_string(ThemeDB.fallback_font,p-Vector2(3,65),"!",0,-1,13,Color("#ffa34f"))
		if a.preset == "drowned":
			var k := fmod(a.phase*0.8,1.0)
			draw_set_transform(p-Vector2(0,maxi(0,a.wade_rows-4)),0,Vector2(1,0.28))
			draw_arc(Vector2.ZERO,9+k*16,0,TAU,32,Color(TEAL,(1-k)*0.8),2)
			draw_set_transform(Vector2.ZERO)
			draw_line(p+Vector2(12,k*25-35),p+Vector2(12,k*25-32),TEAL)
	if not GameState.flag("ashford_safe"):
		var p := streets.project(CityHunt.CAPTAIN)-Vector2(0,69+sin(t*3))
		if CityHunt.safe(GameState):
			draw_string(ThemeDB.fallback_font,p-Vector2(5,4),"?",0,-1,16,Color("#ffd076"))
		elif not GameState.flag("ashford_accepted") or streets.focus=="captain":
			draw_colored_polygon(PackedVector2Array([p-Vector2(5,0),p-Vector2(0,8),p+Vector2(5,0),p+Vector2(0,8)]),Color("#ffcd68"))
