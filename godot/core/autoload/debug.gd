extends Node
## Autoload `Debug` (debug builds only): F1 menu, F12 capture.

var enabled: bool = OS.is_debug_build()
var show_walk: bool = false
var show_exits: bool = false
var show_hotspots: bool = false
var encounters_off: bool = false
## World-map encounter chance multiplier (debug menu slider).
var encounter_rate: float = 1.0
## Living world map (F1): effect groups, the fx class view, frozen time.
var fx_water: bool = true
var fx_grass: bool = true
var fx_trees: bool = true
var fx_particles: bool = true
var fx_classes: bool = false
var fx_freeze: bool = false
## Drowned prompt: tint the near-water zone on the world map.
var show_water_zone: bool = false
## The Thief (F1 · Thief): his vision cone and route on the Ashford map.
var show_thief_view: bool = false
## Bandits and hooligans (F1 · Humans): the road cells where bandits can appear, on the world map.
var show_bandit_roads: bool = false
var _menu: Node = null

signal overlays_changed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event.is_action_pressed("capture"):
		capture_now("manual_%d" % Time.get_unix_time_from_system())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_menu"):
		toggle_menu()
		get_viewport().set_input_as_handled()


func toggle_menu() -> void:
	if _menu != null and is_instance_valid(_menu):
		_menu.queue_free()
		_menu = null
		return
	var packed: PackedScene = load("res://scenes/ui/debug_menu.tscn") as PackedScene
	if packed == null:
		return
	_menu = packed.instantiate()
	add_child(_menu)


func set_overlay(which: String, on: bool) -> void:
	match which:
		"walk":
			show_walk = on
		"exits":
			show_exits = on
		"hotspots":
			show_hotspots = on
	overlays_changed.emit()


## Saves the whole window to user://captures/<name>.png and returns the absolute path.
func capture_now(capture_name: String) -> String:
	DirAccess.make_dir_recursive_absolute("user://captures")
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = "user://captures/%s.png" % capture_name
	img.save_png(path)
	var abs_path: String = ProjectSettings.globalize_path(path)
	print("capture: ", abs_path)
	return abs_path


## Capture mode: --state={"flags":{...},"time":1.5,"quest":"q_ashen_vow"}.
func apply_capture_state(json_text: String) -> void:
	var s: Variant = JSON.parse_string(json_text)
	if not (s is Dictionary):
		return
	for k: String in s.get("flags", {}):
		GameState.flags[k] = s["flags"][k]
	if s.has("time"):
		GameState.time_hours = float(s["time"])
	if s.has("quest"):
		QuestLogic.activate(GameState, str(s["quest"]))
	for k: String in s.get("visited", []):
		GameState.visited[k] = true
