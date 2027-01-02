class_name BattlePlace
extends Place
## The battle place (section 12): a BattleState (rules), a BattleStage in a 640×360
## PixelStage (presentation) and the BattleUI. Targets:
##   {"battle": encounter id | "demo", "return": target}
##   {"battle": {"enemies": [enemy ids], "arena": arena id}, "return": target} (world-map encounters;
##   the ids are placed by World2Rules.formation_slots); "ambush": true (the Thief caught
##   unseen) gives every hero a turn before any enemy; "banner": text (the hooligans' "Brawl!")
##   and "intro": a log line (a bandit's threat) at the start
## Capture and debug keys: "ui": false (no UI), "active": hero id (that hero's command
## phase without advancing the timeline), "strike_ms": n (Oath Strike paused at n ms),
## "seed": n.

const AUTO_PAUSE_S: float = 0.35

var hunt: CityHunt
var state: BattleState
var stage_node: BattleStage
var bui: BattleUI
var timelines: BattleTimelines
## Stolen items and the fleeing mark over the enemies (the Thief).
var loot_marks: LootMarks
var ambush: bool = false
## Shown once at the start: a banner ("Brawl!") and a log line (the bandits' intro).
var start_banner: String = ""
var start_line: String = ""
var _force_mercy_at_start: bool = false
var encounter: Dictionary = {}
var _tl: Timeline = null
var _tl_done: bool = false
var _running: bool = false
## Progression.add_xp results of the last victory (tools and tests read them).
var level_results: Array[Dictionary] = []

signal timeline_finished


func _ready() -> void:
	name = "Battle"


func enter(t: Dictionary) -> void:
	super.enter(t)
	GameState.busy_reason = "battle"
	var enc_id: String = str(t.get("battle", "demo"))
	if t.get("battle") is Dictionary:
		# A world-map formation: {"enemies": [ids], "arena": id}.
		var f: Dictionary = t["battle"]
		encounter = {"name": enemy_names(f.get("enemies", [])), "arena": str(f.get("arena", "graveyard")),
			"variant": f.get("variant", {}), "slots": World2Rules.formation_slots(f.get("enemies", []))}
		ambush = bool(f.get("ambush", false))
		start_banner = str(f.get("banner", ""))
		start_line = str(f.get("intro", ""))
		if bool(f.get("force_mercy", false)):
			_force_mercy_at_start = true
	elif enc_id == "demo":
		encounter = {"name": "Demo", "arena": "graveyard", "slots": Data.formation().get("demo_encounter", {})}
	else:
		encounter = Data.doc("encounters").get("encounters", {}).get(enc_id, {})
		if encounter.is_empty():
			push_error("battle: encounters.json has no '%s'; using the demo encounter" % enc_id)
			encounter = {"name": "Demo", "arena": "graveyard", "slots": Data.formation().get("demo_encounter", {})}
	var seed_value: int = int(t.get("seed", 12345 if Fx.capture_mode else -1))
	var overrides: Dictionary = CityHunt.STATS if t.has("hunt") else {}
	if t.get("wilderness",false) and t.get("woodland",false) and not t.has("hunt") and not t.has("mission"):
		overrides = BattleState.WOODS.bandit_overrides(Data.enemies())
	state = BattleState.from_game(encounter.get("slots", {}), seed_value, ambush, overrides)
	if t.has("hunt"):
		hunt = CityHunt.new()
		hunt.bind(state,t.hunt)
		hunt.fallen.connect(_on_fallen)
		hunt.cleared.connect(func(id: String): target["return"]["just_cleared"] = id)
	state.no_flee = bool(encounter.get("noFlee", false)) or bool(t.get("noFlee", false))
	make_stage(Vector2i(640, 360))
	stage.illuminate(str(encounter.get("arena", "graveyard")),true)
	stage_node = BattleStage.new()
	stage.add_to_stage(stage_node)
	stage_node.setup(str(encounter.get("arena", "graveyard")), encounter.get("variant", {}))
	if Fx.capture_mode:
		stage_node.frozen = true
	var slots: Dictionary = {}
	for side: String in ["enemies", "heroes"]:
		for s: Dictionary in Data.formation().get(side, []):
			slots[s["slot"]] = Vector2(float(s["x"]), float(s["y"]))
	# Leave a sightline between the two capes for Morlaine and his casting tell.
	# BattleUI and the action timelines both follow the actor's rendered feet.
	if encounter.slots.get("E_back_1") == "necromancer":
		slots["E_front_1"] = Vector2(62,306)
		slots["E_back_1"] = Vector2(146,254)
		slots["E_front_2"] = Vector2(234,308)
	var i: int = 0
	for c: Combatant in state.combatants:
		var a: BattleActor = stage_node.add_actor(c.id, c.def_id, slots.get(c.slot, Vector2(320, 300)), i * 0.37)
		preload("reactions/receiver.gd").new().setup(a,c,stage_node)
		if not c.alive():
			a.die()
			a.flash(Color("#1A1820"), 0.55)
		i += 1
	loot_marks = LootMarks.new()
	loot_marks.setup(state, stage_node)
	stage_node.layer("vfx").add_child(loot_marks)
	bui = BattleUI.new()
	ui.add_child(bui)
	bui.build(self, state, stage)
	if hunt:
		preload("res://hunt/tracker.gd").new().setup(bui,true)
	bui.visible = bool(t.get("ui", true))
	timelines = BattleTimelines.new(self)
	if _force_mercy_at_start:
		force_mercy()
	Audio.music("battle")
	if t.has("active"):
		var h: Combatant = state.get_c(str(t["active"]))
		if h != null:
			state.active = h
			_show_turn(h, false)
			bui.say(Data.text("battle.log.your_turn") % h.name)
			if bui.visible and not t.has("strike_ms"):
				bui.open_menu(h)


func allows_autosave() -> bool:
	return false


func allows_save() -> bool:
	return false


func freeze_for_capture() -> void:
	if stage_node != null:
		stage_node.freeze()


func arrived() -> void:
	if target.has("active") or target.has("strike_ms"):
		return
	_run()


## Capture: plays the Oath Strike demo up to strike_ms and holds it there.
func capture_ready() -> void:
	if not target.has("strike_ms"):
		return
	var demo: Dictionary = Data.formation().get("oath_strike_demo", {})
	var hero: Combatant = state.get_c(str(demo.get("actor", "aldric")))
	var tgt: Combatant = state.get_c(str(demo.get("target", "E_front_2")))
	hero.res = maxi(hero.res, state.skill_cost(state.hero_skill(hero, "oath_strike")))
	state.fixed_variance = 0.92
	state.crits = false
	var ev: Array[Dictionary] = state.perform(hero, "oath_strike", [tgt.id])
	var tl: Timeline = timelines.build(hero.id, "oath_strike", [tgt.id], ev)
	tl.seek(float(target["strike_ms"]))
	for k: int in 2:
		await get_tree().process_frame


func _process(delta: float) -> void:
	if _tl != null and not _tl_done:
		_tl.advance(delta * 1000.0 * Settings.battle_speed_mult())
		if _tl.finished():
			_tl_done = true
			timeline_finished.emit()


func play(tl: Timeline) -> void:
	_tl = tl
	_tl_done = false
	await timeline_finished


func _show_turn(a: Combatant, slide: bool) -> void:
	bui.show_turns(state.turn_preview(7), slide)
	bui.set_active(a if a.is_hero() else null)
	if a.is_hero():
		var actor: BattleActor = stage_node.actors[a.id]
		stage_node.ring.feet = actor.draw_feet()
		stage_node.ring.visible = true
	else:
		stage_node.ring.visible = false


## The battle loop: next actor, its command (menu or AI), its timeline, until an outcome.
func _run() -> void:
	if _running:
		return
	_running = true
	bui.show_turns(state.turn_preview(7), false)
	if ambush:
		await _ambush_banner()
	elif not start_banner.is_empty() or not start_line.is_empty() or state.enemies().any(
			func(c): return c.def_id in ["werewolf","necromancer"]):
		await _start_banner()
	while state.outcome.is_empty() and is_inside_tree():
		var turn: Dictionary = state.next_turn()
		if turn.is_empty():
			break
		var a: Combatant = turn["actor"]
		_show_turn(a, true)
		var start_ev: Array[Dictionary] = []
		start_ev.assign(turn["events"])
		if start_ev.any(func(e: Dictionary) -> bool: return e.get("t") == "ran_off"):
			# Lose Heart: he runs instead of acting.
			await play(timelines.run_off(start_ev))
		elif _has_visible(start_ev):
			var tl0 := Timeline.new()
			for e: Dictionary in start_ev:
				timelines._apply_event(tl0, 100.0, e)
			tl0.hold_until(600.0)
			await play(tl0)
		if turn.get("skip", false):
			continue
		# A free action (Cut Free by Elira or Garron, once per battle) leaves the turn open.
		var again: bool = true
		while again:
			again = false
			var cmd: Dictionary
			if state.is_auto(a):
				bui.say(Data.text("battle.log.enemy_turn") % a.name)
				if a.is_hero():
					await get_tree().create_timer(AUTO_PAUSE_S, false).timeout
					cmd = state.decide(a)
				else:
					cmd = state.decide(a)
					await play(timelines.prepare(a,cmd,AUTO_PAUSE_S*1000*Settings.battle_speed_mult()))
			else:
				bui.say(Data.text("battle.log.your_turn") % a.name)
				bui.open_menu(a)
				cmd = await bui.command_chosen
			var ev: Array[Dictionary] = state.perform(a, str(cmd["skill"]), cmd.get("targets", []))
			# A command the rules reject (an item with no valid target) costs nothing: ask again.
			while ev.is_empty() and not state.is_auto(a) and a.alive() and state.outcome.is_empty():
				bui.open_menu(a)
				cmd = await bui.command_chosen
				ev = state.perform(a, str(cmd["skill"]), cmd.get("targets", []))
			stage_node.ring.visible = false
			await play(timelines.build(a.id, str(cmd["skill"]), cmd.get("targets", []), ev))
			if not state.pending_mercy.is_empty():
				await _mercy()
			again = a.alive() and state.outcome.is_empty() and ev.any(func(e: Dictionary) -> bool: return e.get("t") == "free_action")
			if again:
				_show_turn(a, false)
		bui.set_active(null)
	_running = false
	if is_inside_tree():
		await _finish()


## Debug: every enemy that can beg for mercy and has not yet drops to its mercy threshold, so
## it begs at its next turn.
func force_mercy() -> void:
	for c: Combatant in state.enemies(true):
		if not c.mercy.is_empty() and not c.begged:
			c.hp = maxi(1, floori(c.max_hp * float(c.mercy.get("belowHpPct", 0.2))))
			bui.on_hp(c.id, c.hp)


## "Ambush!": the party caught the Thief unseen and every hero acts first.
func _ambush_banner() -> void:
	bui.say(Data.text("battle.log.ambush"))
	bui.banner.show_text(Data.text("battle.ambush"))
	bui.banner.modulate.a = 1.0
	await get_tree().create_timer(0.9, false).timeout
	bui.banner.visible = false


## A fight's opening words: the hooligans' "Brawl!" banner, a bandit's threat in the log.
func _start_banner() -> void:
	if not start_line.is_empty():
		bui.say(BattleUI.gold(start_line))
	if not start_banner.is_empty():
		bui.banner.show_text(start_banner)
		bui.banner.modulate.a = 1.0
	await play(timelines.opening(900*Settings.battle_speed_mult()))
	bui.banner.visible = false


## The Thief begs (BattleState.pending_mercy): the battle waits for the hero's choice.
func _mercy() -> void:
	var foe: Combatant = state.get_c(state.pending_mercy)
	var who: Combatant = state.mercy_chooser()
	if foe == null or who == null:
		state.pending_mercy = ""
		return
	_show_turn(who, false)
	var spare: bool = await bui.choose_mercy(who, foe, str(foe.mercy.get("line", "")))
	stage_node.ring.visible = false
	bui.set_active(null)
	var ev: Array[Dictionary] = state.resolve_mercy(spare)
	await play(timelines.mercy(ev))
	bui.show_turns(state.turn_preview(7), false)


func _has_visible(ev: Array[Dictionary]) -> bool:
	for e: Dictionary in ev:
		if e.get("t", "") in ["damage", "death", "res", "heal"]:
			return true
	return false


## "Skeletons", "A ghoul and a wraith" … from enemy ids (enemies.json names).
static func enemy_names(ids: Array) -> String:
	var names: Array[String] = []
	for id: Variant in ids:
		var n: String = str(Data.enemies().get(str(id), {}).get("name", str(id)))
		if not names.has(n):
			names.append(n)
	return " & ".join(names)


func _on_fallen(_uid: String, coins: int, xp: int) -> void:
	bui.say("The Restless Dead   ·   %s     +%d silver   +%d EXP" % [CityHunt.progress(GameState),coins,xp])


func _award_experience() -> void:
	level_results = state.finish_victory(GameState.party, GameState.inventory)
	for result: Dictionary in level_results:
		if result.restored:
			bui.on_hp(result.hero, state.get_c(result.hero).hp)


func _finish() -> void:
	if state.outcome in ["win","escaped","fled",BattleState.OUTCOME_SCATTERED]:
		GameState.wilderness.steps = 0
		GameState.wilderness.check = 0
		GameState.wilderness.hazard = 0.0
		GameState.wilderness.walked = 0.0
	var back: Dictionary = target.get("return", {})
	if back.is_empty():
		back = {"title": true}
	match state.outcome:
		"win":
			_award_experience()
			if target.has("mission"):
				back = Campaign.victory(str(target.mission), back)
			var found: Array[String] = ThiefRules.after_battle(state, GameState)
			HumanRules.after_battle(state, GameState)
			bui.say(" ".join([Data.text("battle.log.victory") % state.xp_total] + found))
			var v := VictoryPanel.new()
			v.xp = state.xp_total
			v.silver = Campaign.REWARD if target.has("mission") else (hunt.earned if hunt else 0)
			bui.add_child(v)
			await bui.wait_confirm()
			# Rewards → level-up panel (only when someone levelled) → back to the place.
			if Progression.anyone_levelled(level_results):
				v.queue_free()
				var lp := LevelUpPanel.new(level_results, state.progression)
				bui.add_child(lp)
				await bui.wait_confirm()
			GameState.busy_reason = ""
			GameState.changed.emit()
			Router.go(back)
		"escaped", BattleState.OUTCOME_SCATTERED:
			# The last Thief ran with what he held: no victory, no fanfare. EXP only for any
			# who fell before he went.
			_award_experience()
			var found2: Array[String] = ThiefRules.after_battle(state, GameState)
			HumanRules.after_battle(state, GameState)
			# The townsfolk all ran or went home: "The crowd scatters." Also no fanfare.
			var end_key: String = "battle.log.scattered_end" if state.outcome == BattleState.OUTCOME_SCATTERED else "battle.log.escaped_end"
			bui.say(" ".join([Data.text(end_key)] + found2))
			await get_tree().create_timer(1.2, false).timeout
			if Progression.anyone_levelled(level_results):
				var lp2 := LevelUpPanel.new(level_results, state.progression)
				bui.add_child(lp2)
				await bui.wait_confirm()
			GameState.busy_reason = ""
			GameState.changed.emit()
			Router.go(back)
		"fled":
			if hunt and hunt.experience > 0:
				state.xp_total = hunt.experience
				_award_experience()
				GameState.changed.emit()
				if Progression.anyone_levelled(level_results):
					bui.add_child(LevelUpPanel.new(level_results,state.progression))
					await bui.wait_confirm()
			else:
				state.write_back(GameState.party, GameState.inventory)
			ThiefRules.after_battle(state, GameState)
			HumanRules.after_battle(state, GameState)
			bui.say(Data.text("battle.log.fled"))
			await get_tree().create_timer(0.6, false).timeout
			GameState.busy_reason = ""
			Router.go(back)
		"lose":
			bui.say(Data.text("battle.log.defeat"))
			await get_tree().create_timer(1.2, false).timeout
			GameState.busy_reason = ""
			Router.go({"game_over": true})


func _exit_tree() -> void:
	# Interrupted (load, quit to title, debug teleport) or finished: battle-long modifiers end here.
	if state != null:
		state.end_battle()
	if GameState.busy_reason == "battle":
		GameState.busy_reason = ""


## "Victory": the XP, over the party cards; confirm to go on.
class VictoryPanel:
	extends Control
	var xp: int = 0
	var silver: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		position = Vector2(660, 360)
		size = Vector2(600, 200)

	func _ready() -> void:
		var title := Label.new()
		var ls := LabelSettings.new()
		ls.font = Palette.display()
		ls.font_size = 72
		ls.font_color = Color("#F0DCA0")
		title.label_settings = ls
		title.text = Data.text("battle.victory")
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.position = Vector2(0, 14)
		title.size = Vector2(size.x, 90)
		add_child(title)

	func _draw() -> void:
		BattleUI.panel(self, Rect2(Vector2.ZERO, size), BattleUI.GOLD, 3.0)
		var fr: Font = BattleUI.font_r()
		var s: String = Data.text("battle.victory_xp") % xp
		if silver > 0:
			s += "   ·   %d silver" % silver
		var sw: float = fr.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		draw_string(fr, Vector2((size.x - sw) / 2.0, 140), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, BattleUI.TEXT)
		var c: String = Data.text("battle.continue")
		var cw: float = fr.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(fr, Vector2((size.x - cw) / 2.0, 178), c, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, BattleUI.DIM)


## The hero whose command menu is open, or "" (tools and tests).
func menu_for() -> String:
	if bui == null or bui._mode != "menu" or state.active == null:
		return ""
	return state.active.id
