class_name HuntStreets
extends Node2D

var town: BakedScene
var actors: Array[HuntPatrol] = []
var grace := 0.0
var clock := 0.0
var sounds := 0.0
var fighting := false
var mist := {}
var focus := ""
var fx: Node2D


func setup(scene: BakedScene, target: Dictionary) -> void:
	town = scene
	grace = 6.0 if target.get("retreat",false) else 0.8
	for z: HuntTerritory in CityHunt.ZONES.values():
		var ids := z.survivors(GameState)
		mist[z.id] = 1.0 if ids or target.get("just_cleared","") == z.id else 0.0
		if ids.is_empty():
			spawn(z.id+"_resident",z,z.peaceful_role,z.center,false,0)
			continue
		for uid: String in ids:
			var entry: Array = z.residents[uid]
			spawn(uid,z,entry[0],entry[1],true,z.residents.keys().find(uid))
	fx = preload("res://hunt/districts.gd").new()
	fx.streets = self
	fx.z_index = 256
	town.world_root.add_child(fx)


func spawn(uid: String,z: HuntTerritory,role: String,p: Vector2,hostile: bool,index: int) -> void:
	p = town.grid.nearest_free(p,town.body_radius)
	var a := HuntPatrol.new(uid,z,role,p,hostile,index)
	a.sim = Vector3(p.x,p.y,town.grid.floor_at(p.x,p.y))
	actors.append(a)
	town.actors_root.add_child(a)


func navigate(id: String) -> void:
	town._cancel_order()
	focus = id
	if id == "captain":
		for npc in town.npcs:
			if npc.preset == "watchman":
				town.click_at(BakedRules.project(town.proj,npc.sim)-Vector2(0,20))
				return
	elif CityHunt.ZONES.has(id):
		for a in actors:
			if a.zone.id == id and a.hostile and town.order_move(a.feet()):
				grace = 0
				return


func tick(delta: float) -> void:
	if fighting:
		return
	clock += delta
	grace -= delta
	sounds -= delta
	var hero := Vector2(town.hero.sim.x,town.hero.sim.y)
	var danger := grace <= 0 and not Debug.encounters_off and GameState.busy_reason.is_empty()
	var blockers := town._blockers()
	blockers.append(hero)
	for a in actors:
		if a.mode == HuntPatrol.Mode.DEAD or hero.distance_to(a.home)>600:
			continue
		if a.hostile and GameState.flags.get("ashford_fallen",{}).has(a.id):
			a.mode = HuntPatrol.Mode.DEAD
			a.hide()
			continue
		if not a.hostile:
			mist[a.zone.id] = maxf(0,mist[a.zone.id]-delta*0.32)
		var d := a.feet().distance_to(hero)
		if danger and a.hostile and hero.distance_to(a.zone.center)<=a.zone.leash:
			if d <= a.radius and town.grid.segment_free(a.feet(),hero,2):
				for ally in actors:
					if ally.zone == a.zone and ally.feet().distance_to(a.feet())<=a.zone.assist_range:
						ally.alert(hero)
				if d < 24 and a.mode == HuntPatrol.Mode.CHASE:
					fighting = true
					for ally in actors:
						if ally.zone == a.zone:
							ally.mode = HuntPatrol.Mode.COMBAT
					town._cancel_order()
					Router.go(CityHunt.battle(a.zone,town.hero.sim))
					return
		if sounds <= 0 and a.hostile and d < 169 and (a.walking or a.preset != "skeleton"):
			Audio.sfx("ashford_"+a.preset)
			sounds = 2.4
		var old := a.feet()
		blockers.erase(old)
		a.tick(town.grid,delta,hero,blockers)
		blockers.append(a.feet())
	fx.queue_redraw()
	queue_redraw()


func project(p: Vector2) -> Vector2:
	return BakedRules.project(town.proj,Vector3(p.x,p.y,town.ground_z))


func _draw() -> void:
	preload("res://hunt/districts.gd").ground(self)


## Match the screen-space crypt and bench footprints before constructing A*.
static func reserve_props(grid: BakedRules.WalkGrid) -> void:
	for key: String in ["graves","park"]:
		var z: HuntTerritory = CityHunt.ZONES[key]
		var at := grid.cell_of(z.center)
		for y in range(at.y-21,at.y+22):
			for x in range(at.x-21,at.x+22):
				var d := (Vector2(x,y)+Vector2(0.5,0.5))*grid.cell-z.center
				var p := Vector2(d.x-d.y,(d.x+d.y)*0.5)
				var blocked := Rect2(-14,-67,52,16).has_point(p) if key == "graves" else false
				if key == "park":
					for sign_x: int in [-1,1]:
						var u := p.x-110*sign_x
						if u >= -3 and u < 37 and absf(p.y-26-u*0.47)<6:
							blocked = true
				if blocked and grid.walkable_cell(x,y):
					grid.walk[y*grid.cols+x] = 0


## Plan around people as well as masonry. Mark the occupied tiles for both
## the A* search and line-of-sight smoothing, then restore the shared grid.
func path_around_people(origin: Vector2, dest: Vector2) -> PackedVector2Array:
	var grid := town.grid
	var nav := grid.nav_grid(town.body_radius)
	var tiles: Array[Vector2i] = []
	var nodes: Array[Vector2i] = []
	for p in town._blockers():
		if p.distance_to(dest)<22 or p.distance_to(origin)<22:
			continue
		var cell := grid.cell_of(p)
		for y in range(cell.y-3,cell.y+4):
			for x in range(cell.x-3,cell.x+4):
				var center := (Vector2(x,y)+Vector2(0.5,0.5))*grid.cell
				var distance := center.distance_to(p)
				if distance>22 or not grid.walkable_cell(x,y):
					continue
				var v := Vector2i(x,y)
				if not nav.is_point_solid(v):
					nav.set_point_solid(v)
					nodes.append(v)
				if distance<11:
					grid.walk[y*grid.cols+x] = 0
					tiles.append(v)
	var route := grid.find_path(origin,dest,town.body_radius)
	for tile in tiles:
		grid.walk[tile.y*grid.cols+tile.x] = 1
	for v in nodes:
		nav.set_point_solid(v,false)
	return route
