class_name MapMarkerFloat
extends Node2D
## The player's own map marker (set with Z on the sidebar Map), floating in the scene as a
## small gold diamond over its point. Markers are saved per map in GameState.ui.map_markers
## as background pixels of the map's scene: {"ashford": [x, y], "world": [x, y]}.

var map_id: String = ""
var _t: float = 0.0


func _init(id: String) -> void:
	map_id = id
	name = "MapMarker"
	z_index = 4000


func _process(delta: float) -> void:
	if Settings.ambient_motion != "off" and not Fx.capture_mode:
		_t += delta * Settings.motion_level
	queue_redraw()


func _draw() -> void:
	var m: Variant = GameState.ui.get("map_markers", {}).get(map_id)
	if not (m is Array) or (m as Array).size() < 2:
		return
	var bob: float = round(sin(_t * 3.0) * 1.5)
	var p := Vector2(round(float(m[0])), round(float(m[1])) - 14.0 + bob)
	var dark := Color("#0E0C0B")
	var gold := Color("#C9A961")
	var light := Color("#E8D49A")
	for r: int in range(4, -1, -1):
		for dx: int in range(-r, r + 1):
			var h: int = r - absi(dx)
			draw_rect(Rect2(p + Vector2(dx, -h), Vector2(1, h * 2 + 1)), dark if r == 4 else (light if dx < 0 and r == 3 else gold))
	draw_rect(Rect2(p + Vector2(0, 5), Vector2(1, 9)), Color(0.05, 0.04, 0.03, 0.6))


## The map a place shows its marker for: "world" on the world map, a local map's id in the
## map's own scene, else "".
static func map_for(place: Node) -> String:
	if place is WorldScene:
		return "world"
	var id: String = SidebarLogic.scene_id_of(place)
	return id if SidebarData.local_map_id(id) == id else ""
