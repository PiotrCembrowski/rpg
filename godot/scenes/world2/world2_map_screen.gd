class_name World2MapScreen
extends Control
## A non-modal view of the live world. Labels, route and hero share the
## camera transform. The HUD stays independent of pan and zoom.
const ROUTE_POINTS := 40
const K := KingdomChart.SCALE
# Label centre, type size and minimum zoom. Named places have separate hit
# regions for the entrance, their architecture and the text.
const LABELS := {
	"ashford":[451,205,43,0], "saint_jude":[440,91,29,0],
	"morlaine":[1026,181,31,0], "stonebridge":[680,92,28,0],
	"splitwood":[649,49,32,0], "watchers_keep":[304,329,32,0],
	"ironspine":[550,319,32,0], "greenholt":[452,481,33,0],
	"fallen_shrine":[224,487,30,0], "drowned_ruins":[921,378,33,0],
	"sorrowing_marsh":[900,537,32,0], "frostcrown":[171,241,33,0],
	"lake":[695,178,42,0], "fishers_dock":[675,260,26,0.36],
	"travellers_camp":[553,177,25,0.41], "undercroft":[303,164,26,0.4],
	"old_mill":[549,513,25,0.34]
}
var scene: WorldScene
var w2: Dictionary
var frame: World2Hud
var labels: Dictionary[String,Label] = {}
var banners: Dictionary[String,Control] = {}
var icons: Dictionary[String,Control] = {}
var locations: Dictionary = {}
var route := PackedVector2Array()
var guide := PackedVector2Array()
var goal := ""
var last_start := Vector2.INF
var refresh_after := 0.0
var last_checked := Vector2.INF
var hovered := ""
var tween_t := 0.0
var dirty := true
var shops := {}
var heal_age := 2.0
var heal_total := 0
var vitality := 0.0
var maximum := 1
var health_level := 0
var displayed := 0.0


func _init(s: WorldScene) -> void:
	scene = s
	w2 = s.data
	name = "Atlas"
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _ready() -> void:
	var font: Font = load("res://assets/fonts/CrimsonItalic.ttf")
	for id: String in LABELS:
		var spec: Array = LABELS[id]
		var l := World2Rules.location(w2,id)
		if not l.is_empty():
			locations[id] = l
		var text: String = l.get("name","Lake Veridian" if id == "lake" else "Frostcrown Ridge")
		if id == "saint_jude":
			text = "Saint Jude’s Church\n& Graveyard"
		var label := World2Hud.inscription(self,text,Rect2(),font,spec[2])
		label.name = id
		label.add_theme_constant_override("line_spacing",-8)
		label.add_theme_constant_override("outline_size",8)
		label.reset_size()
		labels[id] = label
	frame = World2Hud.new()
	frame.scene = scene
	add_child(frame)
	for site: String in WorldScene.SHOPS:
		var vendor := Apothecary.at(WorldScene.SHOPS[site])
		shops[site] = vendor.pin(self,Vector2.ZERO,scene.track_world_shop.bind(site))
		move_child(shops[site],frame.get_index())
	_read_health()
	displayed = vitality
	GameState.changed.connect(_invalidate)
	_refresh_targets()
	_update_guide(0.0)
	_layout()


func _read_health() -> void:
	if health_level != GameState.party.aldric.level:
		health_level = GameState.party.aldric.level
		maximum = BattleState.for_party(GameState.party).get_c("aldric").max_hp
	var hp := int(GameState.party.aldric.hp)
	vitality = float(maximum if hp < 0 else hp)


func show_recovery(gains: Dictionary) -> void:
	# A single short burst represents the largest gain per companion, never the party sum.
	heal_total = (heal_total if heal_age < 0.55 else 0) + int(gains.values().max())
	if heal_age >= 0.55:
		heal_age = 0


func _invalidate() -> void:
	_read_health()
	dirty = true


func close() -> void:
	queue_free()


static func objective_location_of(data: Dictionary) -> Dictionary:
	for q: String in data.objective:
		var step := QuestLogic.current_step(GameState,q)
		var id: String = data.objective[q].get(step.get("id",""),"")
		if id != "":
			return World2Rules.location(data,id)
	return {}


func objective_location() -> Dictionary:
	return objective_location_of(w2)


func _refresh_targets() -> void:
	dirty = false
	var next: String = objective_location().get("id","")
	if goal != next:
		goal = next
		last_start = Vector2.INF
		last_checked = Vector2.INF
		guide.clear()
		route.clear()
	frame.objective.text = QuestLogic.objective(GameState).get("objective","Explore the lands around Ashford.")
	var wanted := {}
	for q: Dictionary in Data.quests():
		if q.kind != "side":
			continue
		var step := QuestLogic.current_step(GameState,q.id)
		var marker: Dictionary = step.get("marker",{})
		if marker.has("world"):
			wanted[marker.world] = "side_quest"
		elif marker.get("scene") == "ashford":
			wanted["ashford"] = "side_quest"
	for id: String in locations:
		if GameState.is_discovered(id):
			banners[id] = labels[id]
		if GameState.is_discovered(id) and not wanted.has(id):
			var site: Dictionary = locations[id]
			if site.get("shop",false):
				wanted[id] = "shop"
			elif site.get("rest",false):
				wanted[id] = "rest"
			elif site.get("icon","") in ["dungeon","ancient"]:
				wanted[id] = site.icon
		if id == goal:
			wanted[id] = "main_quest"
		if icons.has(id) and icons[id].get_meta("kind") != wanted.get(id):
			icons[id].queue_free()
			icons.erase(id)
		if wanted.has(id) and not icons.has(id):
			var icon := World2Hud.AtlasIcon.new(wanted[id],44 if id == goal else 27)
			icon.name = "Marker_" + id
			icon.set_meta("kind",wanted[id])
			add_child(icon)
			move_child(icon,frame.get_index())
			icons[id] = icon


func map_to_ui(p: Vector2) -> Vector2:
	return scene.stage.stage_to_ui(scene.bg_to_stage(p))


func _anchor(id: String) -> Vector2:
	var c: Array = locations[id].trigger.center
	return map_to_ui(World2Rules.project(Vector3(c[0],c[1],c[2])))


func _layout() -> void:
	var bounds := Rect2(15,15,1890,1050)
	var occupied: Array[Rect2] = [World2Hud.OBJECTIVE.grow(6),World2Hud.KEYBAR.grow(10),
		Rect2(1470,15,430,94),Rect2(1540,990,365,76)]
	if frame.legend.visible:
		occupied.append(frame.legend.get_rect().grow(5))
	if frame.detail.visible:
		occupied.append(frame.detail.get_rect().grow(5))
	var hero := map_to_ui(World2Rules.project(scene.hero.sim))
	occupied.append(Rect2(hero-Vector2(24,49),Vector2(48,55)))
	for id: String in labels:
		var l := labels[id]
		var spec: Array = LABELS[id]
		var anchor := map_to_ui(Vector2(spec[0],spec[1])*K)
		l.visible = scene.zoom >= float(spec[3]) and bounds.has_point(anchor)
		if not l.visible:
			continue
		l.position = (anchor-l.size/2).round()
		l.position.x = clampf(l.position.x,18,1902-l.size.x)
		var r := l.get_rect()
		for obstacle: Rect2 in occupied:
			if r.intersects(obstacle):
				l.visible = false
				break
		if l.visible:
			occupied.append(r.grow(4))
			l.modulate = l.modulate.lerp(Color("#ffd271") if hovered == id or id == scene.selected else Color.WHITE,0.27)
	for site: String in shops:
		var pin: TextureButton = shops[site]
		var point := _anchor(site)+Vector2(46,-48)
		pin.position = point-pin.size/2
		pin.visible = Campaign.accessible(WorldScene.SHOPS[site]) and bounds.has_point(point) and not scene._modal_open()
	for id: String in icons:
		var icon := icons[id]
		var pos := _anchor(id)
		if id == "splitwood":
			pos.y += 39
		if pos.distance_to(hero)<48:
			pos += Vector2(32,-40)
		icon.position = pos + Vector2(0,3*sin(tween_t*2.7))
		icon.visible = bounds.has_point(pos)


func location_at(p: Vector2) -> String:
	for id: String in locations:
		if labels[id].visible and labels[id].get_rect().grow(4).has_point(p):
			return id
		if icons.has(id) and icons[id].position.distance_to(p) < 22:
			return id
	var best := ""
	var radius := 30.0
	for id: String in locations:
		var distance := _anchor(id).distance_to(p)
		if distance < radius:
			radius = distance
			best = id
	if best != "":
		return best
	var at := scene.stage_to_bg(scene.stage.ui_to_stage(p))/K
	for id: String in KingdomChart.SITES:
		var s: Array = KingdomChart.SITES[id]
		if Rect2(s[1]-s[3]*0.4,s[2]-s[4]*0.75,s[3]*0.8,s[4]*0.75).has_point(at):
			return id
	return ""


func _process(delta: float) -> void:
	heal_age += delta
	displayed = move_toward(displayed, vitality, maxf(10,absf(vitality-displayed)*10)*delta)
	if dirty:
		_refresh_targets()
	if not Fx.capture_mode and not scene.frozen:
		tween_t += delta*Settings.motion_level
	_update_guide(delta)
	_layout()
	hovered = location_at(get_local_mouse_position()) if not scene._modal_open() else ""
	var id := scene.selected if not scene.path.is_empty() else goal
	var destination: String = locations.get(id,{}).get("name","Waypoint")
	var points := scene.path if not scene.path.is_empty() else guide
	frame.refresh(BakedRules.WalkGrid.path_length(scene.ground(),points),destination,hovered)
	if scene.pharmacy != "":
		var vendor := Apothecary.at(WorldScene.SHOPS[scene.pharmacy])
		frame.detail.visible = true
		frame.place_name.text = vendor.title
		frame.description.text = vendor.merchant+"   ·   Open"
		frame.action.text = "[ E ]  Enter" if scene.trigger.get("id","") == scene.pharmacy else "Tracking shop   ·   Right click to cancel"
	queue_redraw()


## Cache the remaining ground path. Drop consumed waypoints and cheaply
## rejoin a visible leg while steering. Never connect across a blocked bend.
func _update_guide(delta: float) -> void:
	if goal == "" or not scene.path.is_empty():
		return
	refresh_after -= delta
	var at := scene.ground()
	if scene.trigger.get("id","") == goal:
		guide.clear()
		route.clear()
		return
	if last_checked == at and (not guide.is_empty() or refresh_after > 0):
		return
	last_checked = at
	while guide.size() > 1 and guide[0].distance_to(at) <= 3.0:
		guide.remove_at(0)
	# Rejoin the existing road instead of running a cross-country A* search
	# every second. If we leave the corridor, search again from the new bank.
	if not guide.is_empty() and at.distance_to(last_start) < 180:
		if scene.grid.segment_free(at,guide[0],scene.body_radius):
			if guide.size() > 1 and at.distance_to(guide[1]) < guide[0].distance_to(guide[1]) and scene.grid.segment_free(at,guide[1],scene.body_radius):
				guide.remove_at(0)
			return
	if refresh_after > 0 and last_start != Vector2.INF:
		guide.clear()
		return
	refresh_after = 0.45
	last_start = at
	var end := scene.arrival_point(locations[goal])
	guide = scene.grid.weighted_path(at,end,scene.body_radius)
	route.clear()
	# Summary samples for the sidebar and automation. Render the full bends below.
	var full := PackedVector2Array([at])
	full.append_array(guide)
	for p: Vector2 in resample(full,ROUTE_POINTS):
		route.append(_project(p))


func _project(p: Vector2) -> Vector2:
	return World2Rules.project(Vector3(p.x,p.y,scene.grid.floor_at(p.x,p.y)))


func travel_hours(l: Dictionary) -> float:
	var a := scene.ground()
	var points := scene.grid.weighted_path(a,scene.arrival_point(l),scene.body_radius)
	return BakedRules.WalkGrid.path_length(a,points)*float(w2.time.hoursPerUnit) if not points.is_empty() else -1.0


func _draw() -> void:
	if not Fx.capture_mode and not scene.art_only and not scene._modal_open():
		var bar := Rect2(222,980,234,10)
		draw_rect(Rect2(210,932,258,72), Color("#090e13e0"))
		draw_string(Palette.regular(),Vector2(224,968),"Aldric   %d / %d HP" % [vitality,maximum],HORIZONTAL_ALIGNMENT_CENTER,230,24,World2Hud.GOLD)
		draw_rect(bar, Color("#4b2424"))
		draw_rect(Rect2(bar.position,Vector2(bar.size.x*displayed/maximum,10)),Color("#c54545"))
		if heal_age < 1.0:
			var p := map_to_ui(World2Rules.project(scene.hero.sim)) - Vector2(0,78+20*heal_age*Settings.motion_level)
			var green := Color(.54,1,.65,clampf((1-heal_age)*3,0,1))
			var label := "+%d HP" % heal_total
			draw_string_outline(Palette.bold(),p-Vector2(85,0),label,HORIZONTAL_ALIGNMENT_CENTER,170,28,6,Color(0,0,0,green.a))
			draw_string(Palette.bold(),p-Vector2(85,0),label,HORIZONTAL_ALIGNMENT_CENTER,170,28,green)
			if Settings.motion_level > 0:
				for i: int in 6:
					draw_circle(p+Vector2(32*sin(4*i),55+cos(i)*14-32*heal_age),2.3,green)
	if not scene.route_visible:
		return
	var way := scene.path if not scene.path.is_empty() else guide
	var a := scene.ground()
	var prev := map_to_ui(World2Rules.project(scene.hero.sim))
	var phase := 19.0+fposmod(tween_t*10.0,13.0)
	var screen := Rect2(Vector2.ZERO,Vector2(1920,1080))
	var dashes := PackedVector2Array()
	for b: Vector2 in way:
		var n := maxi(1,ceili(a.distance_to(b)/9.0))
		for j: int in range(1,n+1):
			var q := map_to_ui(_project(a.lerp(b,float(j)/n)))
			var length := prev.distance_to(q)
			var dir := prev.direction_to(q)
			while phase < length:
				var pos := prev+dir*phase
				if screen.has_point(pos):
					dashes.append(pos)
					dashes.append(pos+dir*6.0)
				phase += 13.0
			phase -= length
			prev = q
		a = b
	if not dashes.is_empty():
		draw_multiline(dashes,Color("#4c2714c2"),6,true)
		draw_multiline(dashes,Color("#ffcf62"),3,true)
	if scene.marker != Vector3.INF:
		Panel9.diamond(self,map_to_ui(World2Rules.project(scene.marker)),11,World2Hud.GOLD)


## n points evenly spaced along a polyline (both ends included).
static func resample(p: PackedVector2Array, n: int) -> PackedVector2Array:
	var total: float = 0.0
	for i: int in range(1, p.size()):
		total += p[i - 1].distance_to(p[i])
	var out := PackedVector2Array()
	if p.size() < 2 or total <= 0.0:
		return p
	var seg: int = 1
	var acc: float = 0.0
	for k: int in n:
		var want: float = total * k / float(n - 1)
		while seg < p.size() - 1 and acc + p[seg - 1].distance_to(p[seg]) < want:
			acc += p[seg - 1].distance_to(p[seg])
			seg += 1
		var l: float = p[seg - 1].distance_to(p[seg])
		out.append(p[seg - 1].lerp(p[seg], clampf((want - acc) / l, 0.0, 1.0) if l > 0.0 else 0.0))
	return out
