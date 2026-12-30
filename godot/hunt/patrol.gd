class_name HuntPatrol
extends BakedActor

enum Mode { IDLE, PATROL, SUSPICIOUS, CHASE, COMBAT, RETURN, DEAD }
static var figures: Dictionary[String,Texture2D] = {}
var mode := Mode.IDLE
var zone: HuntTerritory
var home: Vector2
var radius: float
var hostile: bool
var wait: float
var phase: float
var route := PackedVector2Array()
var gait := 0.0
var forget := 0.0
var wading := false
var flanking := 0.0
var last_seen: Vector2


func _init(uid: String, area: HuntTerritory, role: String, origin: Vector2, threat: bool, index: int) -> void:
	super(uid,preload("res://assets/sprites/npc/npc_watchman.png"))
	zone = area
	preset = role
	home = origin
	hostile = threat
	phase = index*2.15
	wait = 0.6 + index*0.8
	flanking = [0.0,-0.46,0.46][index%3]
	if not hostile:
		Paint.dress(mat,role,Vector2(size()))
		return
	radius = float(area.sight.get(uid,area.sight[role]))
	if not figures.has(role):
		var art: AtlasTexture = Paint.figure(role)
		var frame := art.atlas.get_image().get_region(art.region)
		frame.resize(64,64,Image.INTERPOLATE_LANCZOS)
		figures[role] = ImageTexture.create_from_image(frame)
	sprite.texture = figures[role]
	mat.set_shader_parameter("undead",true)
	mat.set_shader_parameter("soaked",role == "drowned")
	wading = uid == "bank_drowned_01"


func feet() -> Vector2:
	return Vector2(sim.x,sim.y)


func plan(grid: BakedRules.WalkGrid, dest: Vector2) -> void:
	route = grid.find_path(feet(),dest,BakedRules.BODY_RADIUS)
	for p in route:
		if p.distance_to(zone.center) > zone.leash:
			route.clear()
			break


func alert(p: Vector2) -> void:
	if mode in [Mode.IDLE,Mode.PATROL]:
		mode = Mode.SUSPICIOUS
		wait = 0.62
		route.clear()
	if mode in [Mode.SUSPICIOUS,Mode.CHASE]:
		last_seen = p
		forget = 1.8


func tick(grid: BakedRules.WalkGrid, dt: float, hero: Vector2, blockers: Array[Vector2]) -> void:
	if mode in [Mode.COMBAT,Mode.DEAD]:
		return
	phase += dt
	wait -= dt
	forget -= dt
	var speed := 14.0
	if mode in [Mode.SUSPICIOUS,Mode.CHASE] and (forget <= 0 or hero.distance_to(zone.center)>zone.leash):
		mode = Mode.RETURN
		wait = 0
		route.clear()
	match mode:
		Mode.IDLE:
			if wait <= 0:
				mode = Mode.PATROL
				var reach := 5.0 if wading else zone.patrol_radius
				plan(grid,home+Vector2.from_angle(phase*1.72)*reach)
		Mode.PATROL, Mode.RETURN:
			if mode == Mode.RETURN:
				speed = 42
				if wait <= 0:
					plan(grid,home)
					wait = 0.6
			if route.is_empty() and (mode != Mode.RETURN or feet().distance_to(home)<9):
				mode = Mode.IDLE
				wait = 1.5+sin(phase)
		Mode.SUSPICIOUS:
			flip = BakedScene.screen_dir(hero-feet()).x < 0
			if wait <= 0:
				mode = Mode.CHASE
		Mode.CHASE:
			speed = 58
			if wait <= 0:
				var to := last_seen
				if preset == "skeleton" and feet().distance_to(to)>54:
					to += (feet()-to).rotated(flanking*2).normalized()*27
				plan(grid,to)
				wait = 0.32
	if preset == "zombie":
		speed *= 0.61+0.22*sin(phase*5)
	if preset == "drowned":
		speed *= (1.35 if wade_rows else 0.9)+maxf(0,sin(phase*4))*0.85
	var at := feet()
	if not route.is_empty():
		var step := at.move_toward(route[0],minf(4,speed*dt))-at
		var p := grid.move_circle(at,step,BakedRules.BODY_RADIUS,blockers)
		if p.distance_to(zone.center)>zone.leash:
			p = at
		if p.distance_to(route[0])<1.0 or p == at:
			route.remove_at(0)
		if p != at:
			sim = Vector3(p.x,p.y,grid.floor_at(p.x,p.y))
			flip = BakedScene.screen_dir(p-at).x < 0
			gait += at.distance_to(p)*0.44
	walking = at != feet()
	lift = roundi(absf(sin(gait))*2) if walking else int(sin(phase*3)>0)
	if hostile:
		mat.set_shader_parameter("stride",sin(gait) if walking else 0.0)
		wade_rows = clampi(16-int(feet().distance_to(home)),0,16) if wading else 0
