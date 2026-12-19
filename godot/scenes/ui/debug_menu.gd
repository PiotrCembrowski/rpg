class_name DebugMenu
extends CanvasLayer
## F1 (debug builds): teleport to any scene, world node or manor node; set and clear flags;
## give items; set the time; start the demo battle; replay the prologue; overlays.
## A developer tool: plain Godot controls, English labels in code on purpose.

var tabs: TabContainer
var teleport: ItemList
var flag_edit: LineEdit
var flag_list: ItemList
var item_list: ItemList
var info: Label
var _targets: Array[Dictionary] = []
var _was_paused: bool = false


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_was_paused = get_tree().paused
	get_tree().paused = true
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var panel := PanelContainer.new()
	panel.position = Vector2(260, 90)
	panel.custom_minimum_size = Vector2(1400, 900)
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	info = Label.new()
	box.add_child(info)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(tabs)
	_build_teleport()
	_build_flags()
	_build_items()
	_build_time()
	_build_actions()
	_build_overlays()
	_build_living()
	_build_water()
	_build_thief()
	_build_humans()
	_refresh()
	teleport.grab_focus()


func _exit_tree() -> void:
	get_tree().paused = _was_paused


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel") or event.is_action_pressed("debug_menu"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	Debug._menu = null
	queue_free()


func _refresh() -> void:
	info.text = "F1 debug · %s · %s · at %s" % [TimeOfDay.phase(GameState.time_hours), GameState.clock_text(),
		JSON.stringify(Router.current_target)]
	flag_list.clear()
	var keys: Array = GameState.flags.keys()
	keys.sort()
	for k: String in keys:
		flag_list.add_item("%s = %s" % [k, str(GameState.flags[k])])
	if item_list != null:
		for i: int in item_list.item_count:
			var id: String = str(item_list.get_item_metadata(i))
			item_list.set_item_text(i, "%s  ×%d" % [id, int(GameState.inventory.get(id, 0))])


func _page(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = title
	tabs.add_child(v)
	return v


func _button(parent: Node, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(f)
	parent.add_child(b)
	return b


# --- pages ---------------------------------------------------------------------

func _build_teleport() -> void:
	var v := _page("Teleport")
	teleport = ItemList.new()
	teleport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(teleport)
	for id: String in Data.scene_ids(""):
		_targets.append({"scene": id})
		teleport.add_item("scene  %s  (%s)" % [id, Data.scene_entry(id).get("kind", "")])
	var w2: Dictionary = Data.doc("world2")
	for id: String in w2.get("spawns", {}):
		_targets.append({"world": {"spawn": id}})
		teleport.add_item("world  spawn %s" % id)
	for l: Dictionary in w2.get("locations", []):
		var c: Array = l["trigger"]["center"]
		_targets.append({"world": {"pos": [c[0], c[1], c[2]]}})
		teleport.add_item("world  %s  %s" % [l["id"], l.get("name", "")])
	var g := LocationGraph.shared()
	for id: String in g.order:
		_targets.append({"manor": id})
		var seen: String = "  ✓" if GameState.visited.get(id, false) else ""
		teleport.add_item("manor  %s  %s%s" % [id, g.name_of(id), seen])
	teleport.item_activated.connect(func(i: int) -> void: _go(_targets[i]))


func _build_flags() -> void:
	var v := _page("Flags")
	var row := HBoxContainer.new()
	v.add_child(row)
	flag_edit = LineEdit.new()
	flag_edit.placeholder_text = "flag id"
	flag_edit.custom_minimum_size = Vector2(500, 0)
	row.add_child(flag_edit)
	_button(row, "Set", func() -> void: _set_flag(flag_edit.text, true))
	_button(row, "Clear", func() -> void: _set_flag(flag_edit.text, false))
	var quick := HBoxContainer.new()
	v.add_child(quick)
	_button(quick, "Reconsecrate the chapel", func() -> void: _set_flag("chapel_reconsecrated", true))
	_button(quick, "Organ solved", func() -> void: _set_flag("organ_solved", true))
	_button(quick, "Act 2", func() -> void: _set_flag("act2", true))
	_button(quick, "Prologue done", func() -> void: _set_flag("prologue_done", true))
	flag_list = ItemList.new()
	flag_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	flag_list.item_activated.connect(func(i: int) -> void:
		flag_edit.text = flag_list.get_item_text(i).split(" = ")[0])
	v.add_child(flag_list)


func _set_flag(id: String, on: bool) -> void:
	id = id.strip_edges()
	if id.is_empty():
		return
	if on:
		GameState.set_flag(id)
	else:
		GameState.flags.erase(id)
	_refresh()


func _build_items() -> void:
	var v := _page("Items")
	item_list = ItemList.new()
	item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(item_list)
	var ids: Array[String] = []
	for k: String in Data.locks().get("keyItems", {}):
		ids.append(str(Data.locks()["keyItems"][k]))
	for it: Dictionary in Data.items().get("consumables", []):
		ids.append(str(it.get("id", "")))
	for id: String in ids:
		var i: int = item_list.add_item(id)
		item_list.set_item_metadata(i, id)
	item_list.item_activated.connect(func(i: int) -> void:
		GameState.give_item(str(item_list.get_item_metadata(i)))
		_refresh())


func _build_time() -> void:
	var v := _page("Time")
	for p: Array in [["Day 12:00", 12.0], ["Dusk 18:30", 18.5], ["Night 22:00", 22.0], ["Midnight 00:30", 0.5]]:
		var hours: float = p[1]
		_button(v, p[0], func() -> void:
			GameState.time_hours = hours
			_refresh())
	_button(v, "+1 hour", func() -> void:
		GameState.advance_hours(1.0)
		_refresh())


func _build_actions() -> void:
	var v := _page("Actions")
	_button(v, "Start the demo battle", func() -> void:
		_go({"battle": "demo", "return": Router.current_target}))
	_button(v, "Replay the prologue", func() -> void:
		GameState.reset()
		_go({"scene": "chapel_square", "cutscene": "prologue_chapel"}))
	_button(v, "Morlaine House: E1 (gate)", func() -> void: _go({"manor": "E1"}))
	_button(v, "Save to slot 1", func() -> void:
		SaveService.save("1")
		_refresh())


func _build_overlays() -> void:
	var v := _page("Overlays")
	for p: Array in [["Walk grid", "walk", Debug.show_walk], ["Exits", "exits", Debug.show_exits],
			["Hotspots", "hotspots", Debug.show_hotspots]]:
		var cb := CheckButton.new()
		cb.text = p[0]
		cb.button_pressed = p[2]
		var which: String = p[1]
		cb.toggled.connect(func(on: bool) -> void: Debug.set_overlay(which, on))
		v.add_child(cb)
	var enc := CheckButton.new()
	enc.text = "Encounters off"
	enc.button_pressed = Debug.encounters_off
	enc.toggled.connect(func(on: bool) -> void: Debug.encounters_off = on)
	v.add_child(enc)
	var rate_label := Label.new()
	rate_label.text = "Encounter rate ×%.2f" % Debug.encounter_rate
	v.add_child(rate_label)
	var rate := HSlider.new()
	rate.min_value = 0.0
	rate.max_value = 5.0
	rate.step = 0.25
	rate.value = Debug.encounter_rate
	rate.custom_minimum_size = Vector2(320, 24)
	rate.value_changed.connect(func(x: float) -> void:
		Debug.encounter_rate = x
		rate_label.text = "Encounter rate ×%.2f" % x)
	v.add_child(rate)


## Living water and nature (living-water prompt §8): effect groups, the class view, freeze.
func _build_living() -> void:
	var v := _page("Living world")
	for p: Array in [["Water", "fx_water"], ["Grass and crops", "fx_grass"], ["Trees", "fx_trees"],
			["Particles", "fx_particles"], ["Show fx classes", "fx_classes"], ["Freeze time", "fx_freeze"]]:
		var cb := CheckButton.new()
		cb.text = p[0]
		var prop: String = p[1]
		cb.button_pressed = bool(Debug.get(prop))
		cb.toggled.connect(func(on: bool) -> void: Debug.set(prop, on))
		v.add_child(cb)
	var motion := Button.new()
	var label := func() -> String: return "Ambient motion: %s" % Settings.ambient_motion
	motion.text = label.call()
	motion.pressed.connect(func() -> void:
		var i: int = Settings.MOTIONS.find(Settings.ambient_motion)
		Settings.set_value("ambient_motion", Settings.MOTIONS[(i + 1) % Settings.MOTIONS.size()])
		motion.text = label.call())
	v.add_child(motion)


## Drowned prompt: the near-water encounter numbers (edited live in the world map's data) and
## the zone overlay.
func _build_water() -> void:
	var v := _page("Water encounters")
	var zone := CheckButton.new()
	zone.text = "Show near-water zone"
	zone.button_pressed = Debug.show_water_zone
	zone.toggled.connect(func(on: bool) -> void: Debug.show_water_zone = on)
	v.add_child(zone)
	var w: Dictionary = WorldScene.shared()["data"]["encounters"]["water"]
	var share: Dictionary = w["drownedShare"]
	for p: Array in [["Near-water cells", w, "nearWaterCells", 0.0, 30.0, 1.0], ["Chance ×", w, "chanceMult", 0.0, 5.0, 0.1],
			["Night ×", w, "nightMult", 0.0, 3.0, 0.1], ["Drowned share: lake", share, "lake", 0.0, 1.0, 0.05],
			["Drowned share: river", share, "river", 0.0, 1.0, 0.05], ["Drowned share: marsh", share, "marsh", 0.0, 1.0, 0.05]]:
		var holder: Dictionary = p[1]
		var key: String = p[2]
		var label := Label.new()
		var fmt := func(x: float) -> String: return "%s: %s" % [p[0], str(snappedf(x, 0.01))]
		label.text = fmt.call(float(holder[key]))
		v.add_child(label)
		var sl := HSlider.new()
		sl.min_value = p[3]
		sl.max_value = p[4]
		sl.step = p[5]
		sl.value = float(holder[key])
		sl.custom_minimum_size = Vector2(320, 24)
		sl.value_changed.connect(func(x: float) -> void:
			holder[key] = int(x) if key == "nearWaterCells" else x
			label.text = fmt.call(x))
		v.add_child(sl)


## The Thief (thief prompt §5): spawn him, start a fight with 1–3, force his plea for mercy,
## show his vision cone and route, and start a new night.
func _build_thief() -> void:
	var v := _page("Thief")
	_button(v, "Spawn the Thief (Ashford)", func() -> void:
		var here: Node = Router.current
		if here is BakedScene and (here as BakedScene).scene_id == "ashford":
			(here as BakedScene).spawn_thief(true)
			close()
		else:
			_go({"scene": "ashford", "spawn": "chapel_door", "thief": true}))
	for n: int in [1, 2, 3]:
		var ids: Array = []
		for i: int in n:
			ids.append(ThiefRules.DEF_ID)
		_button(v, "Thief battle ×%d (ambush)" % n, func() -> void:
			_go({"battle": {"enemies": ids, "arena": "ashford_street", "ambush": true}, "return": Router.current_target}))
		_button(v, "Thief battle ×%d" % n, func() -> void:
			_go({"battle": {"enemies": ids, "arena": "ashford_street"}, "return": Router.current_target}))
	_button(v, "Force mercy (every Thief to 20% HP)", func() -> void:
		var here: Node = Router.current
		if here is BattlePlace:
			(here as BattlePlace).force_mercy()
			close()
		else:
			_go({"battle": {"enemies": [ThiefRules.DEF_ID], "arena": "ashford_street", "force_mercy": true},
				"return": Router.current_target}))
	var view := CheckButton.new()
	view.text = "Show vision cone and route"
	view.button_pressed = Debug.show_thief_view
	view.toggled.connect(func(on: bool) -> void: Debug.show_thief_view = on)
	v.add_child(view)
	_button(v, "New night (clear thief_gone_tonight)", func() -> void:
		GameState.clear_flag(ThiefRules.FLAG_GONE)
		_refresh())


## Bandits and hooligans (humans prompt §6).
func _build_humans() -> void:
	var v := _page("Humans")
	var w2: Dictionary = Data.doc("world2")
	var pools: Dictionary = HumanRules.bandits(w2).get("pools", {})
	for dg: String in pools:
		for form: Variant in pools[dg]:
			var ids: Array = form
			_button(v, "Bandits d%s: %s" % [dg, ", ".join(PackedStringArray(ids))], func() -> void:
				_go({"battle": {"enemies": ids, "arena": HumanRules.arena(w2), "bandits": true,
					"intro": HumanRules.intro(w2, Fx.rng)}, "return": Router.current_target}))
	var g: Dictionary = HumanRules.town_cfg().get("gangByNight", {})
	var gangs: Array = []
	for k: String in g:
		if k.ends_with("+"):
			gangs.append_array(g[k])
		else:
			gangs.append(g[k])
	for gang: Variant in gangs:
		var ids2: Array = gang
		_button(v, "Brawl: %s" % ", ".join(PackedStringArray(ids2)), func() -> void:
			_go({"battle": {"enemies": ids2, "arena": "ashford_street", "banner": str(HumanRules.town_cfg().get("banner", ""))},
				"return": Router.current_target}))
	for gang2: Variant in gangs:
		var ids3: Array = gang2
		_button(v, "Spawn gang (Ashford): %s" % ", ".join(PackedStringArray(ids3)), func() -> void:
			var here: Node = Router.current
			if here is BakedScene and (here as BakedScene).scene_id == "ashford":
				(here as BakedScene).spawn_gang(true, ids3)
				close()
			else:
				_go({"scene": "ashford", "spawn": "storeroom_door", "gang": true}))
	_button(v, "Force the brawler's stumble (next action)", func() -> void:
		var here: Node = Router.current
		if here is BattlePlace:
			(here as BattlePlace).state.force_stagger = true
			close())
	var roads := CheckButton.new()
	roads.text = "Show bandit roads (world map)"
	roads.button_pressed = Debug.show_bandit_roads
	roads.toggled.connect(func(on: bool) -> void: Debug.show_bandit_roads = on)
	v.add_child(roads)
	_button(v, "New night (clear hooligans_gone_tonight)", func() -> void:
		GameState.clear_flag(HumanRules.FLAG_GONE)
		_refresh())


func _go(t: Dictionary) -> void:
	close()
	get_tree().paused = _was_paused
	if not Router.busy:
		Router.go(t)
