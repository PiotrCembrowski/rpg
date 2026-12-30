extends Node
## Autoload `Router`: owns the current place and moves between places with fades.
## Targets: {"title": true}, {"scene": id, "spawn": key | "position": [...] | "from": id},
## {"world": {"spawn": id} | {"pos": [x, y, z], "facing": row}} (the explorable world map;
## an old node id string is mapped to a spawn), {"manor": node_id, "from": node_id},
## {"battle": encounter, "return": target}, {"game_over": true}, {"test_pattern": true}.

signal arrived(place: Node)

const FADE: float = 0.25
const FADE_FLAT_EXIT: float = 0.3
const PLACES: Dictionary[String, String] = {
	"shop":"res://shops/dispensary.tscn",
	"campaign": "res://scenes/campaign/route.tscn",
	"title": "res://scenes/title/title.tscn",
	"flat": "res://scenes/explore_flat/flat_scene.tscn",
	"baked": "res://scenes/explore_baked/baked_scene.tscn",
	"world2": "res://scenes/world2/world_scene.tscn",
	"battle": "res://scenes/battle/battle.tscn",
	"manor_placeholder": "res://scenes/manor/manor_placeholder.tscn",
	"game_over": "res://scenes/battle/game_over.tscn",
	"test_pattern": "res://scenes/dev/test_pattern.tscn",
}

var current: Node = null
var current_target: Dictionary = {}
var busy: bool = false
var instant: bool = false  # capture mode: no fades
var _root: Node
var _fade_layer: CanvasLayer
var _fade: ColorRect
var _menu_layer: CanvasLayer
var sidebar: Sidebar

const SIDEBAR_SCENE: String = "res://ui/sidebar/Sidebar.tscn"


func _ready() -> void:
	# The editor loads the custom theme before the first font import. Resolve
	# the shared default at runtime, before constructing the menu and sidebar.
	var theme := load(str(ProjectSettings.get_setting("gui/theme/custom"))) as Theme
	theme.default_font = Palette.regular()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Node.new()
	_root.name = "PlaceRoot"
	_root.process_mode = Node.PROCESS_MODE_PAUSABLE  # the pause menu stops the place
	add_child(_root)
	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MenuLayer"
	_menu_layer.layer = 40
	add_child(_menu_layer)
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 50
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade)
	# The in-game sidebar (layer 20; it shows itself only in exploration). Added last so that
	# it sees keys before the places and this node (Esc opens it, not the pause menu, there).
	sidebar = (load(SIDEBAR_SCENE) as PackedScene).instantiate()
	add_child(sidebar)


## Which place scene a target needs: {kind, scene_path, target (normalised)}.
static func resolve(t: Dictionary) -> Dictionary:
	var out: Dictionary = t.duplicate(true)
	if t.has("shop"):
		return {"kind":"shop","target":out}
	if t.has("campaign"):
		return {"kind": "campaign", "target": out}
	if t.has("title"):
		return {"kind": "title", "target": out}
	if t.has("game_over"):
		return {"kind": "game_over", "target": out}
	if t.has("test_pattern"):
		return {"kind": "test_pattern", "target": out}
	if t.has("battle"):
		return {"kind": "battle", "target": out}
	if t.has("world"):
		if not (t["world"] is Dictionary):
			out["world"] = {"spawn": PlaceTargets.legacy_spawn(str(t["world"]))}
		return {"kind": "world2", "target": out}
	if t.has("manor"):
		var node_id: String = str(t["manor"])
		var scene_id: String = LocationGraph.scene_for(node_id)
		if scene_id.is_empty():
			return {"kind": "manor_placeholder", "target": out}
		out["scene"] = scene_id
		return {"kind": "flat", "target": out}
	if t.has("scene"):
		var kind: String = str(Data.scene_entry(str(t["scene"])).get("kind", ""))
		if kind == "flat" or kind == "baked":
			return {"kind": kind, "target": out}
		if kind == "world_explore":
			out["world"] = {"spawn": str(t.get("spawn", PlaceTargets.DEFAULT_WORLD_SPAWN))}
			return {"kind": "world2", "target": out}
	push_error("Router: cannot resolve target %s" % JSON.stringify(t))
	return {}


func go(t: Dictionary, fade_s: float = FADE) -> void:
	if busy:
		push_warning("Router.go while busy: %s" % JSON.stringify(t))
		return
	var r: Dictionary = resolve(t)
	if r.is_empty():
		return
	if not ResourceLoader.exists(PLACES[r["kind"]]):
		push_warning("Router: place '%s' is not built yet; showing the test pattern" % r["kind"])
		r = {"kind": "test_pattern", "target": {"test_pattern": true, "wanted": t}}
	busy = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var d: float = 0.0 if instant else fade_s
	if current != null:
		await _tween_fade(1.0, d)
	else:
		_fade.color.a = 1.0
	if current != null:
		current.queue_free()
		current = null
		await get_tree().process_frame
	var packed: PackedScene = load(PLACES[r["kind"]]) as PackedScene
	var place: Node = packed.instantiate()
	_root.add_child(place)
	current = place
	current_target = r["target"]
	if Fx.capture_mode and place.has_method("freeze_for_capture"):
		place.freeze_for_capture()
	await place.enter(r["target"])
	if not Fx.capture_mode and (place is BakedScene or place is FlatScene or r.kind == "campaign"):
		place.ui.add_child(preload("res://shops/quick_belt.gd").new())
	if not place.wants_black_entry():
		await _tween_fade(0.0, d)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy = false
	place.arrived()
	arrived.emit(place)
	if place.allows_autosave() and GameState.busy_reason.is_empty() and not Fx.capture_mode:
		SaveService.autosave()


# --- pause menu and quest log ------------------------------------------------

## Esc / Start (or P / Back) opens the pause menu and Tab / Y the quest log, unless the place
## used the key first (closing a box, leaving a battle submenu, Tab cycling hotspots). In
## exploration the sidebar takes Esc / Start first (menu_toggle), so there P / Back open it.
func _unhandled_input(event: InputEvent) -> void:
	if not can_open_overlay():
		return
	if event.is_action_pressed("menu") or event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
		open_pause()
	elif event.is_action_pressed("quests"):
		get_viewport().set_input_as_handled()
		open_quests()


func can_open_overlay() -> bool:
	if busy or current == null or overlay_open() or get_tree().paused or Fx.capture_mode:
		return false
	return current.has_method("allows_pause") and current.allows_pause()


## True while a pause-layer dialog is up (toasts on that layer don't count).
func overlay_open() -> bool:
	return overlay_open_except(null)


func open_pause() -> PauseMenu:
	var save_ok: bool = current != null and current.allows_save() and GameState.busy_reason.is_empty()
	var map_ok: bool = current != null and current.has_method("open_map") and GameState.busy_reason.is_empty()
	var m := PauseMenu.new(save_ok, save_ok and current.can_rest(), map_ok)
	get_tree().paused = true
	_menu_layer.add_child(m)
	return m


func open_quests() -> QuestLog:
	var q := QuestLog.new()
	get_tree().paused = true
	q.closed.connect(func() -> void:
		if not overlay_open_except(q):
			get_tree().paused = false)
	_menu_layer.add_child(q)
	return q


func overlay_open_except(n: Node) -> bool:
	for c: Node in _menu_layer.get_children():
		if c is Modal and c != n and not c.is_queued_for_deletion():
			return true
	return false


func close_overlays() -> void:
	for c: Node in _menu_layer.get_children():
		c.queue_free()
	if sidebar != null:
		sidebar.close()
	get_tree().paused = false


## A dialog over everything but the fades (the sidebar's confirms, layer 40).
func add_overlay(n: Node) -> void:
	_menu_layer.add_child(n)


func _tween_fade(alpha: float, d: float) -> void:
	if d <= 0.0:
		_fade.color.a = alpha
		await get_tree().process_frame
		return
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, d)
	await tw.finished


## A plain fade for cutscenes (fade_in / fade_out commands), without changing place.
func fade_to(alpha: float, d: float) -> void:
	await _tween_fade(alpha, d)


func set_fade(alpha: float) -> void:
	_fade.color.a = alpha


func fade_alpha() -> float:
	return _fade.color.a
