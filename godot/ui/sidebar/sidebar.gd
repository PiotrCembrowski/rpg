class_name Sidebar
extends CanvasLayer
## The in-game sidebar (Profile / Map / Settings). One instance lives under the Router for the
## whole session, on layer 20: above the place (stage 0, its UI 10), below the pause and
## confirm dialogs (40) and the fades (50). It shows only in exploration and only while the
## player has control (SidebarLogic.available): never on the title, in battles, cutscenes,
## the prologue or transitions, and it hides during dialogue, choices and the ambush beat.
##
## Closed: the rail (tooltips, badges, level-up notices). Open (X / Esc / Start, a rail
## click, 1 / 2 / 3, M for the world map): the tree pauses (this layer keeps running), the
## world dims, the SideNav slides in from −24 px and the panel fades in over 0.12 s
## (instantly with Ambient motion Off). Focus: the nav (↑/↓; Confirm or → enters the panel;
## Cancel closes) or the panel (Cancel returns to the nav). Reopening shows the last panel.

signal opened(panel_id: String)
signal closed

const LAYER: int = 20
const FADE_S: float = 0.12
const SLIDE_PX: float = 24.0
const SCENES: Dictionary[String, String] = {
	"profile": "res://ui/sidebar/ProfilePanel.tscn",
	"map": "res://ui/sidebar/MapPanel.tscn",
	"settings": "res://ui/sidebar/SettingsPanel.tscn",
}

var rail: SidebarRail
var open_root: Control
var dim: ColorRect
var nav: SideNav
var panel_host: Control
var panels: Dictionary[String, SidebarPanel] = {}
var is_open: bool = false
var current: String = "profile"
## "nav" or "panel": where keyboard focus is.
var zone: String = "nav"
var _was_paused: bool = false
var _tween: Tween


func _init() -> void:
	layer = LAYER
	name = "Sidebar"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var root := Control.new()
	root.name = "Root"
	root.theme = Sb.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	rail = SidebarRail.new()
	rail.name = "Rail"
	rail.visible = false
	rail.sub_for = nav_sub
	rail.chosen.connect(func(id: String) -> void: open(id))
	root.add_child(rail)
	open_root = Control.new()
	open_root.name = "Open"
	open_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	open_root.mouse_filter = Control.MOUSE_FILTER_STOP
	open_root.visible = false
	root.add_child(open_root)
	dim = ColorRect.new()
	dim.color = Sb.c("dim")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	open_root.add_child(dim)
	panel_host = Control.new()
	panel_host.name = "PanelHost"
	panel_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	open_root.add_child(panel_host)
	nav = SideNav.new()
	nav.name = "SideNav"
	nav.chosen.connect(_on_nav_clicked)
	open_root.add_child(nav)


func _process(delta: float) -> void:
	if is_open:
		return
	var ok: bool = can_show()
	rail.visible = ok and not (Router.current is WorldScene)
	if not rail.visible:
		rail.hide_tooltip()
		return
	rail.set_badges(SidebarLogic.profile_badge(), SidebarLogic.map_badge())
	rail.queue_notices(SidebarLogic.take_notices())
	rail.tick(delta)


## The rail shows and the menu may open (see SidebarLogic.available).
func can_show() -> bool:
	return SidebarLogic.available(Router.current) and not get_tree().paused


## Opens on a panel ("" = the last one). opts: {"tab": "world"} for the Map.
func open(panel_id: String = "", opts: Dictionary = {}) -> bool:
	if is_open:
		show_panel(panel_id if not panel_id.is_empty() else current, opts)
		return true
	if not can_show():
		return false
	is_open = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	rail.visible = false
	rail.hide_tooltip()
	open_root.visible = true
	SideNav.clear_cache()
	var last: String = str(GameState.ui.get("sidebar_last_panel", "profile"))
	show_panel(panel_id if not panel_id.is_empty() else (last if SidebarLogic.PANELS.has(last) else "profile"), opts)
	set_zone("nav")
	_animate_in()
	opened.emit(current)
	return true


func close() -> void:
	if not is_open:
		return
	if panels.has(current):
		panels[current].leave_focus()
	is_open = false
	open_root.visible = false
	GameState.ui["sidebar_last_panel"] = current
	get_tree().paused = _was_paused
	closed.emit()


func panel(id: String) -> SidebarPanel:
	if not panels.has(id):
		var p: SidebarPanel = (load(SCENES[id]) as PackedScene).instantiate()
		p.sidebar = self
		p.visible = false
		panel_host.add_child(p)
		panels[id] = p
	return panels[id]


func show_panel(id: String, opts: Dictionary = {}) -> void:
	if not SidebarLogic.PANELS.has(id):
		return
	var keep_zone: String = zone
	if panels.has(current) and current != id:
		panels[current].leave_focus()
		panels[current].visible = false
	current = id
	GameState.ui["sidebar_last_panel"] = id
	var p: SidebarPanel = panel(id)
	if p.has_method("apply_opts"):
		p.apply_opts(opts)
	p.refresh()
	p.visible = true
	refresh_nav()
	nav.select(id)
	if keep_zone == "panel" and is_open:
		p.enter_focus()
	if is_open and not open_root.visible:
		open_root.visible = true


## The nav sub-lines, the party and the location box, and the badges.
func refresh_nav() -> void:
	var subs: Dictionary = {}
	for id: String in SidebarLogic.PANELS:
		subs[id] = nav_sub(id)
	var place: Node = Router.current
	var loc: Dictionary = location_lines(place)
	nav.refresh(subs, str(loc["name"]), str(loc["sub"]))
	nav.set_badges(SidebarLogic.profile_badge(), SidebarLogic.map_badge())


## A panel's sub-line: the nav's ("Aldric & party", the map name, "Sound · keys"), or the
## rail tooltip's longer one ("Ashford · local and world").
func nav_sub(id: String, tooltip: bool = false) -> String:
	match id:
		"profile":
			return Sb.t("sidebar.sub.profile")
		"map":
			var n: String = SidebarLogic.location_name(Router.current)
			return Sb.t("sidebar.sub.map_tip") % n if tooltip else n
		"settings":
			return Sb.t("sidebar.sub.settings")
	return ""


## {name, sub} for the LOCATION box: the map's name and the sub-location of the nearest door
## or gate (interiors: their own name, and the square outside).
static func location_lines(place: Node) -> Dictionary:
	var name: String = SidebarLogic.location_name(place)
	var sub: String = ""
	var sid: String = SidebarLogic.scene_id_of(place)
	var mid: String = SidebarData.local_map_id(sid)
	if not mid.is_empty():
		var pos: Variant = place.hero.sim if place is BakedScene and place.hero != null else null
		var at: Dictionary = SidebarLogic.player_on_map(mid, sid, pos)
		sub = SidebarLogic.sub_location(SidebarData.local_map(mid), str(at.get("door", "")))
	elif not SidebarLogic.manor_location(place).is_empty():
		sub = str(GameState.location.get("name", ""))
	elif place is WorldScene:
		sub = str(GameState.location.get("name", ""))
		if sub == name:
			sub = ""
	return {"name": name, "sub": sub}


func set_zone(z: String) -> void:
	zone = z
	nav.set_focused(z == "nav")
	var p: SidebarPanel = panels.get(current)
	if p == null:
		return
	if z == "panel":
		p.enter_focus()
	else:
		p.leave_focus()


func _on_nav_clicked(id: String) -> void:
	show_panel(id)
	set_zone("nav")


func _animate_in() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var p: SidebarPanel = panels.get(current)
	if Settings.ambient_motion == "off" or Fx.capture_mode or Router.instant:
		nav.position.x = 0.0
		panel_host.modulate.a = 1.0
		return
	nav.position.x = -SLIDE_PX
	panel_host.modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(nav, "position:x", 0.0, FADE_S)
	_tween.tween_property(panel_host, "modulate:a", 1.0, FADE_S)
	if p != null:
		p.visible = true


# --- input -----------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if not is_open:
		_closed_input(event)
		return
	if Router.overlay_open():
		return  # a confirm dialog above the sidebar has the keys
	get_viewport().set_input_as_handled()
	handle_open_input(event)


func _closed_input(event: InputEvent) -> void:
	if not can_show():
		return
	if event is InputEventKey:
		if Router.current is WorldScene and (event.is_action_pressed("menu") or event.is_action_pressed("map")):
			return
		if event.is_action_pressed("map") and Router.current is BakedScene and Campaign.won("chapel"):
			get_viewport().set_input_as_handled()
			Router.go(WorldScene.expedition(PlaceTargets.from_location(GameState.location)))
			return
	var id: String = ""
	var opts: Dictionary = {}
	if event.is_action_pressed("menu_toggle"):
		id = str(GameState.ui.get("sidebar_last_panel", "profile"))
	elif event.is_action_pressed("menu_profile"):
		id = "profile"
	elif event.is_action_pressed("menu_settings"):
		id = "settings"
	elif event.is_action_pressed("menu_map"):
		id = "map"
		# M (formerly the world overview) opens the World tab; 2 opens the Map as last left.
		if event is InputEventKey and (event as InputEventKey).keycode == KEY_M:
			opts = {"tab": "world"}
	if id.is_empty():
		return
	get_viewport().set_input_as_handled()
	open(id, opts)


## Keys while the sidebar is open (also used by tests).
func handle_open_input(event: InputEvent) -> void:
	if SidebarPanel.pressed(event, ["menu_profile"]):
		show_panel("profile")
		return
	if SidebarPanel.pressed(event, ["menu_settings"]):
		show_panel("settings")
		return
	if SidebarPanel.pressed(event, ["menu_map"]):
		var world: bool = event is InputEventKey and (event as InputEventKey).keycode == KEY_M
		show_panel("map", {"tab": "world"} if world else {})
		return
	if SidebarPanel.pressed(event, ["tab_prev"]):
		panels[current].tab(-1)
		return
	if SidebarPanel.pressed(event, ["tab_next"]):
		panels[current].tab(1)
		return
	# Start (menu_toggle without cancel) always closes.
	if event.is_action_pressed("menu_toggle") and not SidebarPanel.pressed(event, ["ui_cancel", "cancel"]):
		close()
		return
	if zone == "panel":
		if panels[current].handle(event):
			return
		if SidebarPanel.pressed(event, ["ui_cancel", "cancel"]):
			set_zone("nav")
		return
	if SidebarPanel.pressed(event, ["ui_cancel", "cancel", "menu_toggle"]):
		close()
		return
	var d: Vector2i = SidebarPanel.dir_of(event)
	if d.y != 0:
		var i: int = SidebarLogic.PANELS.find(current)
		show_panel(SidebarLogic.PANELS[posmod(i + d.y, SidebarLogic.PANELS.size())])
	elif d == Vector2i.RIGHT or SidebarPanel.is_confirm(event):
		set_zone("panel")
