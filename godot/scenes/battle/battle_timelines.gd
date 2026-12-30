class_name BattleTimelines
extends RefCounted
## Builds the action timelines (5_battle.md §5) for a command and its rule events.
## Times in ms. Every timeline applies the rule events at its impact, so HP bars, numbers,
## flashes and deaths land with the blow, not when the rules resolved.

const WHITE := Color(1, 1, 1)
const GOLD_WHITE := Color("#FFF0C8")
const COLD := Color("#9FD0F4")
const STEEL := Color("#9AA6B8")
const HIT_STOP_MS: float = 90.0
const LANTERN := Color("#F2B65A")

var place: BattlePlace
var stage: BattleStage
var ui: BattleUI
var state: BattleState
var rng: RandomNumberGenerator


func _init(p: BattlePlace) -> void:
	place = p
	stage = p.stage_node
	ui = p.bui
	state = p.state
	rng = Fx.rng


## The timeline for one action. Events the rules flagged "eot" (bleeding at the end of the
## actor's own turn) play after the action.
func build(actor_id: String, skill_id: String, target_ids: Array, all_ev: Array[Dictionary]) -> Timeline:
	var tl := Timeline.new()
	var a: Combatant = state.get_c(actor_id)
	var ev: Array[Dictionary] = []
	var eot: Array[Dictionary] = []
	for e: Dictionary in all_ev:
		if bool(e.get("eot", false)):
			eot.append(e)
		else:
			ev.append(e)
	var vfx: String = _vfx_of(a, skill_id, ev)
	var targets: Array[String] = []
	for t: Variant in target_ids:
		targets.append(str(t))
	# A Pilfer's new item shows over him only when the blow lands (the "steal" event).
	if place.loot_marks != null:
		for e: Dictionary in ev:
			if e.get("t") == "steal" and a != null:
				place.loot_marks.hold[a.id] = a.loot.size() - 1
	if skill_id.begins_with("item:") and Settings.motion_level > 0:
		for e: Dictionary in ev:
			if e.t != "heal" or e.amount <= 0:
				continue
			var patient := _actor(e.target)
			if patient == null:
				continue
			tl.add(0.0,300.0,func(p: float) -> void:
				patient.offset.x = -roundf(2.0*sin(p*PI)))
			tl.at(180.0,func() -> void:
				var at := ui.stage.stage_to_ui(patient.target_box().get_center())
				preload("res://shops/heal_burst.gd").play(ui,at,skill_id.substr(5)))
	match vfx:
		"oath_strike":
			_dash_strike(tl, a, targets, ev, true)
		"melee_dash":
			_dash_strike(tl, a, targets, ev, false)
		"lunge", "melee_short":
			_lunge(tl, a, targets, ev, -40.0 if vfx == "lunge" else -24.0)
		"arrow", "arrow_volley":
			_arrows(tl, a, targets, ev)
		"holy_column", "wrath", "exorcism_ring":
			_holy(tl, a, targets, ev, false)
		"holy_columns", "outline_ivory", "absolution", "gold_thread":
			_holy(tl, a, targets, ev, true)
		"prayer":
			_prayer(tl, a, ev)
		"guard":
			_guard(tl, a, targets, ev)
		"lunge_right_30":
			_lunge(tl, a, targets, ev, 30.0)
		"lunge_right_24":
			_lunge(tl, a, targets, ev, 24.0)
		"glide":
			_glide(tl, a, targets, ev)
		"lantern_flash":
			_lantern_flash(tl, a, targets, ev)
		"smoke_and_run":
			_smoke_and_run(tl, a, ev)
		"beg":
			_beg(tl, a, ev)
		"shoot_bolt":
			_bolt(tl, a, targets, ev)
		"windup":
			_windup(tl, a, ev)
		"reload", "stumble", "drink":
			_self_beat(tl, a, ev, vfx)
		"command_banner":
			_command(tl, a, ev)
		_:
			_plain(tl, a, targets, ev)
	if not eot.is_empty():
		_end_of_turn(tl, a, eot)
	return tl


## Bleeding at the end of the actor's turn: the number and the HP after the action.
func _end_of_turn(tl: Timeline, a: Combatant, eot: Array[Dictionary]) -> void:
	var end: float = tl.length_ms
	tl.at(end, func() -> void:
		if eot.any(func(e: Dictionary) -> bool: return e.get("t") == "damage"):
			ui.say(Data.text("battle.log.bleed_tick") % a.name))
	for e: Dictionary in eot:
		_apply_event(tl, end, e)
	tl.hold_until(end + 550.0)


func _vfx_of(a: Combatant, skill_id: String, ev: Array[Dictionary] = []) -> String:
	if a.is_hero() and a.has_status("dominated"):
		return str(state.hero_skill(a, "attack").get("vfx", ""))
	if skill_id == "flee":
		return "flee"
	if skill_id.begins_with("item:"):
		var it: Dictionary = state.item_def(skill_id.substr(5))
		return str(it.get("vfx", "item"))
	if a.is_hero():
		return str(state.hero_skill(a, skill_id).get("vfx", ""))
	if skill_id == BattleState.SMOKE_AND_RUN:
		return "smoke_and_run"
	if skill_id == BattleState.BEG:
		return "beg"
	for e: Dictionary in ev:
		match str(e.get("t", "")):
			"stumble":
				return "stumble"
			"reload":
				return "reload"
			"windup":
				return "windup"
	var act: Dictionary = state.enemy_action(a, skill_id)
	if act.has("healPctMaxHp"):
		return "drink"
	if act.has("vfx"):
		return str(act["vfx"])
	var v: Dictionary = Data.enemies().get(a.def_id, {}).get("vfx", {})
	return str(v.get("attack", "lunge_right_30"))


func _actor(id: String) -> BattleActor:
	return stage.actors.get(id)


# --- shared pieces ---------------------------------------------------------------------------

## Hit-stop, flashes, knockback, shake and every rule event, at `at`.
func impact(tl: Timeline, at: float, ev: Array[Dictionary], flash_color: Color = WHITE,
		nudge: float = 12.0, shake_px: int = 1, shake_steps: int = 4, shake_ms: float = 120.0) -> void:
	tl.at(at, func() -> void:
		stage.hitstop(HIT_STOP_MS)
		stage.shake(shake_px, shake_steps, shake_ms)
		Audio.sfx("hit_heavy" if shake_px > 1 else "hit"))
	var hit_ids: Dictionary = {}
	var i: int = 0
	for e: Dictionary in ev:
		var t: String = str(e.get("t", ""))
		var when: float = at
		if t == "damage" and hit_ids.has(str(e["target"])):
			when = at + 140.0 * i  # a second hit (frenzy) lands a little later
		if t == "damage":
			hit_ids[str(e["target"])] = true
			i += 1
			var col: Color = flash_color
			var tc: Combatant = state.get_c(str(e["target"]))
			if bool(e.get("holy", false)) and tc != null and tc.unholy:
				col = GOLD_WHITE
			_hit_flash(tl, when, str(e["target"]), col)
			_knock(tl, when, str(e["target"]), nudge)
			var hit_kind: String = "" if tc == null or tc.is_hero() \
				else str(Data.enemies().get(tc.def_id, {}).get("vfx", {}).get("hit", ""))
			if hit_kind == "water_spray":
				var ta: BattleActor = _actor(tc.id)
				tl.at(when, func() -> void: BattleVfx.water_spray(stage, ta.target_box(), rng))
			elif hit_kind == "blood_small" or hit_kind == "glass_spark":
				# A living man: a few 1 px sparks (blood; the brawler's bottle glints green).
				var tb: BattleActor = _actor(tc.id)
				tl.at(when, func() -> void: BattleVfx.hit_spark(stage, tb.target_box(), hit_kind, rng))
		_apply_event(tl, when, e)


func _hit_flash(tl: Timeline, at: float, id: String, col: Color) -> void:
	var a: BattleActor = _actor(id)
	if a == null:
		return
	# White for 2 frames, normal for 2, white for 2 more.
	tl.add(at, 100.0, func(p: float) -> void:
		var t: float = p * 100.0
		if p >= 1.0 or (t >= 33.0 and t < 67.0):
			a.unflash()
		else:
			a.flash(col, 1.0 if col == WHITE or col == GOLD_WHITE else 0.75))


## Knocked away from the attacker by `nudge`, eased back over 250 ms after the hit-stop.
func _knock(tl: Timeline, at: float, id: String, nudge: float) -> void:
	var a: BattleActor = _actor(id)
	var c: Combatant = state.get_c(id)
	if a == null or c == null:
		return
	var dx: float = -nudge if not c.is_hero() else nudge
	tl.at(at, func() -> void: a.offset.x += dx)
	tl.add(at + HIT_STOP_MS, 250.0, func(p: float) -> void:
		a.offset.x = dx * (1.0 - Timeline.ease_out_quad(p)) if not a.dead else a.offset.x)


func _apply_event(tl: Timeline, at: float, e: Dictionary) -> void:
	var t: String = str(e.get("t", ""))
	match t:
		"damage":
			tl.at(at + 20.0, func() -> void:
				var c: Combatant = state.get_c(str(e["target"]))
				ui.on_hp(str(e["target"]), int(e["hp"]))
				var aff: String = str(e.get("aff", "normal"))
				var tag: String = ""
				var kind: String = "normal"
				if aff == "weak":
					tag = Data.text("battle.tag.weak")
					kind = "weak"
				elif aff == "resist":
					tag = Data.text("battle.tag.resist")
					kind = "resist"
				elif bool(e.get("crit", false)):
					tag = Data.text("battle.tag.crit")
				ui.number(_actor(c.id).target_box(), str(int(e["amount"])), kind, tag))
		"heal":
			tl.at(at + 20.0, func() -> void:
				ui.on_hp(str(e["target"]), int(e["hp"]))
				if int(e["amount"]) > 0:
					ui.number(_actor(str(e["target"])).target_box(), "+%d" % int(e["amount"]), "heal"))
		"res":
			tl.at(at, func() -> void: ui.on_res(str(e["who"]), int(e["value"])))
		"faith_lost":
			tl.at(at + 160.0, func() -> void:
				ui.number(_actor(str(e["target"])).target_box().grow_individual(0, -24, 0, 0), "−%d" % int(e["amount"]), "faith", Data.text("battle.tag.faith"))
				ui.refresh_cards())
		"faith_return":
			tl.at(at + 300.0, func() -> void:
				ui.number(_actor(str(e["target"])).target_box(), "+%d" % int(e["amount"]), "faith", Data.text("battle.tag.faith"))
				ui.refresh_cards())
		"death":
			death(tl, at + 120.0, str(e["target"]))
		"revive":
			tl.at(at, func() -> void:
				_actor(str(e["target"])).revive()
				ui.on_hp(str(e["target"]), int(e["hp"])))
		"no_effect":
			tl.at(at + 20.0, func() -> void:
				ui.number(_actor(str(e["target"])).target_box(), Data.text("battle.no_effect"), "resist"))
		"steal":
			# The stolen item's icon appears over him with the blow (LootMarks holds it back until now).
			tl.at(at + 60.0, func() -> void:
				if place.loot_marks != null:
					place.loot_marks.hold.erase(str(e["actor"])))
		"status_on", "status_off", "spared", "redirect", "interrupted", "corruption", "delayed":
			tl.at(at + 40.0, func() -> void:
				ui.refresh_cards()
				ui.show_turns(state.turn_preview(7), false))
		"swap":
			# Gaff Hook: the hooked hero is dragged to the front slot over 300 ms; whoever stood
			# there steps back to the empty one.
			swap(tl, at + 120.0, e)


## Gaff Hook's pull: both heroes slide to their new slots (whole pixels), cards refresh.
func swap(tl: Timeline, at: float, e: Dictionary) -> void:
	var slots: Dictionary = {}
	for sd: Dictionary in Data.formation().get("heroes", []):
		slots[str(sd["slot"])] = Vector2(float(sd["x"]), float(sd["y"]))
	var moves: Array[Array] = [[str(e["target"]), str(e["from"]), str(e["to"])]]
	if not str(e.get("other", "")).is_empty():
		moves.append([str(e["other"]), str(e["to"]), str(e["from"])])
	for m: Array in moves:
		var a: BattleActor = _actor(str(m[0]))
		if a == null or not slots.has(m[1]) or not slots.has(m[2]):
			continue
		var p0: Vector2 = slots[m[1]]
		var p1: Vector2 = slots[m[2]]
		tl.add(at, 300.0, func(p: float) -> void:
			a.feet = p0.lerp(p1, p * p * (3.0 - 2.0 * p)).round())
	tl.at(at + 300.0, func() -> void: ui.refresh_cards())


## Death: one white flash, then a 600 ms Bayer dissolve (darkest first; the wraith fades up
## from the bottom row). Skeletons spray 8 bone shards. Lights die with the combatant.
func death(tl: Timeline, at: float, id: String) -> void:
	var a: BattleActor = _actor(id)
	if a == null:
		return
	var c: Combatant = state.get_c(id)
	var mode: String = "dissolve"
	if c != null and not c.is_hero():
		mode = str(Data.enemies().get(c.def_id, {}).get("vfx", {}).get("death", "dissolve"))
	tl.at(at, func() -> void:
		a.flash(WHITE, 1.0)
		if mode == "dissolve_bones":
			Audio.sfx("bone_shatter"))
	tl.at(at + 66.0, func() -> void:
		a.unflash()
		a.die()
		if mode == "dissolve_bones":
			var f: Vector2i = a.draw_feet()
			BattleVfx.burst(stage, Vector2(f.x, f.y - 40), 0, 8, rng))
	if c != null and c.is_hero():
		# A fallen hero stays down (dimmed), it does not dissolve.
		tl.add(at + 66.0, 300.0, func(p: float) -> void: a.flash(Color("#1A1820"), 0.55 * p))
		return
	if mode == "collapse_splash":
		# The Drowned go back to the water: the body sinks 8 px over 0.5 s with a Bayer fade
		# while a puddle ring spreads under it.
		var base_feet: Vector2 = a.feet
		tl.at(at + 66.0, func() -> void:
			var f: Vector2i = a.draw_feet()
			BattleVfx.puddle_ring(stage, Vector2(f.x, f.y), 500.0))
		tl.add(at + 66.0, 500.0, func(p: float) -> void:
			a.feet = base_feet + Vector2(0, roundf(8.0 * p))
			a.set_dissolve(p, 0))
		return
	if mode == "collapse":
		# A living man falls: the body drops 6 px over 0.4 s, then a Bayer fade. No ash.
		var base_feet2: Vector2 = a.feet
		tl.add(at + 66.0, 400.0, func(p: float) -> void:
			a.feet = base_feet2 + Vector2(0, roundi(6.0 * Timeline.ease_in_quad(p))))
		tl.add(at + 466.0, 350.0, func(p: float) -> void: a.set_dissolve(p, 0))
		return
	tl.add(at + 66.0, 600.0, func(p: float) -> void: a.set_dissolve(p, 1 if mode == "fade_up" else 0))


func _say_use(a: Combatant, skill_name: String, ev: Array[Dictionary]) -> void:
	var line: String = "%s: %s" % [a.name, BattleUI.gold(skill_name + "!")]
	for e: Dictionary in ev:
		var t: String = str(e.get("t", ""))
		match t:
			"steal":
				line += " " + Data.text("battle.log.steal") % [a.name, str(e["name"])]
				continue
			"flee_windup":
				line = "%s: %s" % [a.name, BattleUI.gold(str(e["tell"]))]
				continue
			"escaped":
				var lost: Array = e.get("items", [])
				line = Data.text("battle.log.escaped") % a.name if lost.is_empty() \
					else Data.text("battle.log.escaped_lost") % [a.name, _item_names(lost)]
				continue
			"beg":
				line = "%s: %s" % [a.name, BattleUI.gold(str(e["line"]))]
				continue
			"windup":
				if not str(e.get("tell", "")).is_empty():
					line = "%s: %s" % [a.name, BattleUI.gold(str(e["tell"]))]
				else:
					line = Data.text("battle.log.windup") % a.name
				continue
			"reload":
				line = Data.text("battle.log.reload") % a.name
				continue
			"stumble":
				line = Data.text("battle.log.stumble") % a.name
				continue
			"command":
				line = "%s: %s" % [a.name, BattleUI.gold(str(e["line"]))]
				continue
		var c: Combatant = state.get_c(str(e.get("target", "")))
		if c == null:
			continue
		match t:
			"death":
				var verb: String = Data.text("battle.log.falls_" + c.def_id, Data.text("battle.log.falls"))
				line += " " + verb % (c.name if c.is_hero() else c.name.to_lower())
			"spared":
				line += " " + Data.text("battle.log.spared") % c.name
			"redirect":
				line += " " + Data.text("battle.log.redirect") % state.get_c(str(e["to"])).name
			"interrupted":
				if bool(e.get("flee", false)):
					line += " " + Data.text("battle.log.flee_broken") % c.name
				elif bool(e.get("blow", false)):
					line += " " + Data.text("battle.log.windup_broken") % c.name.to_lower()
				else:
					line += " " + Data.text("battle.log.interrupted") % c.name.to_lower()
			"recovered":
				if not (e.get("items", []) as Array).is_empty():
					line += " " + Data.text("battle.log.recovered") % _item_names(e["items"])
			"faith_lost":
				line += " " + Data.text("battle.log.faith_lost") % [c.name, int(e["amount"])]
			"faith_return":
				line += " " + Data.text("battle.log.faith_return") % c.name
			"no_effect":
				match str(e.get("reason", "")):
					BattleState.REASON_LIVING:
						line += " " + Data.text("battle.log.no_effect_living")
					BattleState.REASON_NOT_POSSESSED:
						line += " " + Data.text("battle.log.not_possessed")
					_:
						line += " " + Data.text("battle.log.no_effect")
			"guard_broken":
				line += " " + Data.text("battle.log.guard_broken") % c.name
			"gang_up":
				line += " " + Data.text("battle.log.gang_up") % c.name
			"stands_firm":
				line += " " + Data.text("battle.log.stands_firm") % c.name
			"miss":
				if str(e.get("status", "")) == "dominated":
					line += " " + Data.text("battle.log.resists") % c.name
			"status_on":
				if str(e.get("status", "")) == "dominated":
					line += " " + Data.text("battle.log.dominated") % c.name
				elif str(e.get("status", "")) in ["grasped", "ensnared", "dirge", "dazzled", "shaken", "bleeding", "another_round"] and not e.get("renewed", false):
					line += " " + Data.text("battle.log." + str(e["status"])) % c.name
			"status_off":
				if str(e.get("status", "")) == "ensnared" and ev.any(func(u: Dictionary) -> bool: return u.get("skill") == BattleState.CUT_FREE):
					line += " " + Data.text("battle.log.cut_free") % c.name
			"swap":
				line += " " + Data.text("battle.log.pulled") % c.name
	ui.say(line)


## "Healing Draught and Holy Water" from item ids.
func _item_names(ids: Array) -> String:
	var names: Array[String] = []
	for id: Variant in ids:
		names.append(str(state.item_def(str(id)).get("name", str(id))))
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " " + Data.text("battle.log.and", "and") + " " + names[-1]


func _use_name(ev: Array[Dictionary]) -> String:
	for e: Dictionary in ev:
		if e.get("t", "") == "use":
			return str(e.get("name", ""))
	return ""


func _first_target(targets: Array[String]) -> String:
	return targets[0] if not targets.is_empty() else ""


# --- melee ---------------------------------------------------------------------------------------

## Dash → strike frame → impact → return (Aldric). Oath Strike adds the banner, its
## afterimages, the triple slash arc, sparks and bone shards, the radial flash and a bigger shake.
func _dash_strike(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary], oath: bool) -> void:
	var me: BattleActor = _actor(a.id)
	var tid: String = _first_target(targets)
	var tgt: BattleActor = _actor(tid)
	if me == null or tgt == null:
		_plain(tl, a, targets, ev)
		return
	var demo: Dictionary = Data.formation().get("oath_strike_demo", {})
	var dfrom: Vector2 = _slot_pos(str(demo.get("from", "H_front_1")))
	var dtarget: Vector2 = _slot_pos(str(demo.get("target", "E_front_2")))
	var strike_at_demo := Vector2(float(demo["strike_at"][0]), float(demo["strike_at"][1]))
	var strike_off: Vector2 = strike_at_demo - dtarget          # (38, 0)
	var strike_at: Vector2 = tgt.feet + strike_off
	var path: Vector2 = strike_at - me.feet
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void: _say_use(a, name_, ev))
	if oath:
		tl.at(0.0, func() -> void:
			ui.banner.show_text(name_)
			ui.banner.modulate.a = 0.0)
		tl.add(0.0, 120.0, func(p: float) -> void: ui.banner.modulate.a = p)
		tl.add(380.0, 120.0, func(p: float) -> void:
			ui.banner.modulate.a = 1.0 - p
			if p >= 1.0:
				ui.banner.visible = false)
	tl.at(150.0, func() -> void: Audio.sfx("dash"))
	# Dash 150–330: ease-in quad over the first third of the distance, then a linear rush.
	tl.add(150.0, 180.0, func(p: float) -> void: me.offset = path * _dash_s(p))
	var strike_tex: String = "strike" if me.textures.has("strike") else "base"
	if oath:
		# The demo's afterimages, as fractions of the dash path from the slot.
		var demo_path: float = (strike_at_demo - dfrom).length()
		for ai: Array in demo.get("afterimages", []):
			var frac: float = (Vector2(float(ai[0]), float(ai[1])) - dfrom).length() / maxf(1.0, demo_path)
			var alpha: float = float(ai[2]) / 255.0
			var when: float = 150.0 + _dash_time_of(frac) * 180.0
			var holder: Array = [null]
			# Placed like the demo's, relative to the strike point.
			var at_p: Vector2 = strike_at + (Vector2(float(ai[0]), float(ai[1])) - strike_at_demo)
			tl.at(when, func() -> void:
				holder[0] = stage.afterimage(me.textures[strike_tex], Vector2i(roundi(at_p.x), roundi(at_p.y)), alpha))
			tl.add(340.0 + HIT_STOP_MS, 200.0, func(p: float) -> void:
				if holder[0] != null:
					stage.set_afterimage_alpha(holder[0], alpha * (1.0 - p))
					if p >= 1.0:
						(holder[0] as Node).queue_free())
	else:
		for k: int in 4:
			_afterimage_every(tl, me, path, 150.0 + 60.0 * k)
	tl.at(330.0, func() -> void: me.use_texture(strike_tex))
	var arc: Dictionary = demo.get("slash_arc", {})
	var arc_c: Vector2 = tgt.feet + (Vector2(float(arc.get("cx", 176)), float(arc.get("cy", 268))) - dtarget)
	impact(tl, 340.0, ev, WHITE, -float(demo.get("target_nudge", [-12, 0])[0]), 2 if oath else 1, 6 if oath else 4, 180.0 if oath else 120.0)
	var arcs := BattleVfx.SlashArc.new()
	var radii: Array = arc.get("radii", [50, 46, 55]) if oath else [46, 42, 50]
	tl.at(340.0, func() -> void:
		arcs.setup(Vector2i(roundi(arc_c.x), roundi(arc_c.y)), radii, arc.get("deg", [120, 300]))
		if not oath:
			arcs.bands.resize(1)
		stage.layer("vfx").add_child(arcs)
		BattleVfx.burst(stage, arc_c, 30 if oath else 12, 6 if oath and state.get_c(tid).def_id == "skeleton" else 0, rng))
	# The arc is whole at the blow, then erases clockwise from 120° to 300° after the hit-stop.
	tl.add(340.0 + HIT_STOP_MS, 600.0 - 340.0 - HIT_STOP_MS, func(p: float) -> void:
		arcs.tail_deg = lerpf(arcs.from_deg, arcs.to_deg, p)
		arcs.queue_redraw()
		if p >= 1.0:
			arcs.queue_free())
	if oath:
		tl.at(340.0, func() -> void:
			stage.screen_flash(arc_c, Vector2(120, 90), 0.22, HIT_STOP_MS, 200.0)
			stage.drive_flash(true))
		tl.add(340.0, HIT_STOP_MS + 200.0, func(p: float) -> void: stage.flash_at(p * (HIT_STOP_MS + 200.0) / 1000.0))
	# Return 700–1000: back to the stance, walk back with ease-out.
	tl.at(700.0, func() -> void: me.use_texture("base"))
	tl.add(700.0, 300.0, func(p: float) -> void: me.offset = path * (1.0 - Timeline.ease_out_quad(p)))
	tl.hold_until(1100.0)


func _slot_pos(slot: String) -> Vector2:
	for side: String in ["enemies", "heroes"]:
		for s: Dictionary in Data.formation().get(side, []):
			if s["slot"] == slot:
				return Vector2(float(s["x"]), float(s["y"]))
	return Vector2.ZERO


## Distance fraction for dash progress p: ease-in quad to 1/3 at p = 0.5, then linear.
static func _dash_s(p: float) -> float:
	if p < 0.5:
		return (1.0 / 3.0) * pow(p / 0.5, 2.0)
	return 1.0 / 3.0 + (2.0 / 3.0) * (p - 0.5) / 0.5


## The dash progress at which a distance fraction is reached (inverse of _dash_s).
static func _dash_time_of(frac: float) -> float:
	if frac < 1.0 / 3.0:
		return 0.5 * sqrt(frac * 3.0)
	return 0.5 + (frac - 1.0 / 3.0) * 0.75


## A dash afterimage: alpha 40, then 22, then fading out over 200 ms.
func _afterimage_every(tl: Timeline, me: BattleActor, path: Vector2, when: float) -> void:
	var holder: Array = [null]
	tl.at(when, func() -> void:
		var f: Vector2i = me.draw_feet()
		holder[0] = stage.afterimage(me.sprite.texture, f, 40.0 / 255.0))
	tl.add(when + 60.0, 260.0, func(p: float) -> void:
		if holder[0] == null:
			return
		var t: float = p * 260.0
		stage.set_afterimage_alpha(holder[0], 22.0 / 255.0 if t < 60.0 else 22.0 / 255.0 * (1.0 - (t - 60.0) / 200.0))
		if p >= 1.0:
			(holder[0] as Node).queue_free())


## A short lunge (Garron 40 px, Malachai 24 px, undead 30 px to the right) and back.
func _lunge(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary], dx: float) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void:
		_say_use(a, name_, ev)
		Audio.sfx("dash"))
	tl.add(0.0, 160.0, func(p: float) -> void: me.offset.x = dx * Timeline.ease_in_quad(p))
	impact(tl, 170.0, ev, COLD if a.def_id == "wraith" else WHITE)
	tl.add(170.0 + HIT_STOP_MS + 60.0, 220.0, func(p: float) -> void: me.offset.x = dx * (1.0 - Timeline.ease_out_quad(p)))
	tl.hold_until(760.0)


## The wraith glides (no walk bob) and its fingers brighten; the hit hero flashes cold.
func _glide(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void:
		_say_use(a, name_, ev)
		Audio.sfx("wraith_hiss"))
	tl.add(0.0, 300.0, func(p: float) -> void:
		me.offset.x = 24.0 * (0.5 - 0.5 * cos(p * PI))
		me.light_boost = 1.0 + 0.8 * p)
	impact(tl, 320.0, ev, COLD)
	tl.add(320.0 + HIT_STOP_MS + 80.0, 300.0, func(p: float) -> void:
		me.offset.x = 24.0 * (1.0 - (0.5 - 0.5 * cos(p * PI)))
		me.light_boost = 1.8 - 0.8 * p)
	tl.hold_until(900.0)


## Elira: an arrow from her draw hand (sprite-local 46,40) to the targetBox centre in 180 ms.
func _arrows(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void: _say_use(a, name_, ev))
	var hits: Dictionary = {}
	for e: Dictionary in ev:
		if e.get("t", "") in ["damage", "death", "delayed", "interrupted"]:
			var k: String = str(e.get("target", ""))
			if not hits.has(k):
				hits[k] = []
			(hits[k] as Array).append(e)
	var rest: Array[Dictionary] = []
	for e: Dictionary in ev:
		if not (e.get("t", "") in ["damage", "death", "delayed", "interrupted"]):
			rest.append(e)
	var i: int = 0
	var last: float = 0.0
	for tid: String in targets:
		var tgt: BattleActor = _actor(tid)
		if tgt == null:
			continue
		var start: float = 120.0 + 70.0 * i
		var arrow := BattleVfx.Arrow.new()
		tl.at(start, func() -> void:
			var f: Vector2i = me.draw_feet()
			arrow.a = Vector2(f) - BattleActor.ANCHOR + Vector2(46, 40)
			arrow.b = tgt.target_box().get_center()
			stage.layer("vfx").add_child(arrow)
			Audio.sfx("arrow_release"))
		tl.add(start, 180.0, func(p: float) -> void:
			arrow.p = p
			arrow.queue_redraw()
			if p >= 1.0:
				arrow.queue_free())
		var evs: Array[Dictionary] = []
		evs.assign(hits.get(tid, []))
		impact(tl, start + 180.0, evs)
		last = start + 180.0
		i += 1
	var rest_at: float = last
	for e: Dictionary in rest:
		_apply_event(tl, rest_at, e)
	tl.hold_until(last + 650.0)


## Malachai's rites: the crucifix light ramps to 2.0, then a thin dithered warm column falls
## on each target (ivory on allies), then the impact. Pale gold, never fire.
func _holy(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary], on_allies: bool) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void:
		_say_use(a, name_, ev)
		if a.is_hero() and not ["attack"].has(name_):
			ui.banner.show_text(name_)
			ui.banner.modulate.a = 1.0
		Audio.sfx("holy_chime"))
	tl.add(0.0, 250.0, func(p: float) -> void:
		if me != null:
			me.light_boost = 1.0 + p)
	var cols: Array[BattleVfx.HolyColumn] = []
	for tid: String in targets:
		var tgt: BattleActor = _actor(tid)
		if tgt == null:
			continue
		var col := BattleVfx.HolyColumn.new()
		cols.append(col)
		tl.at(250.0, func() -> void:
			var f: Vector2i = tgt.draw_feet()
			col.setup(f, 9 if on_allies else 13, BattleVfx.IVORY if on_allies else BattleVfx.HOLY)
			stage.layer("vfx").add_child(col))
		tl.add(250.0, 150.0, func(p: float) -> void: col.set_progress(p, 1.0))
		tl.add(400.0, 300.0, func(p: float) -> void:
			col.set_progress(1.0, 1.0 - p)
			if p >= 1.0:
				col.queue_free())
		tl.at(400.0, func() -> void: BattleVfx.motes(stage, tgt.target_box(), 6, rng))
	if on_allies:
		for e: Dictionary in ev:
			_apply_event(tl, 400.0, e)
	else:
		impact(tl, 400.0, ev, GOLD_WHITE)
	tl.add(500.0, 300.0, func(p: float) -> void:
		if me != null:
			me.light_boost = 2.0 - p)
	tl.at(900.0, func() -> void: ui.banner.visible = false)
	tl.hold_until(1000.0)


func _prayer(tl: Timeline, a: Combatant, ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void:
		_say_use(a, name_, ev)
		Audio.sfx("holy_chime"))
	tl.add(0.0, 400.0, func(p: float) -> void: me.light_boost = 1.0 + p)
	tl.at(200.0, func() -> void: BattleVfx.motes(stage, me.target_box(), 10, rng))
	for e: Dictionary in ev:
		_apply_event(tl, 400.0, e)
	tl.add(600.0, 300.0, func(p: float) -> void: me.light_boost = 2.0 - p)
	tl.hold_until(950.0)


func _guard(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary]) -> void:
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void: _say_use(a, name_, ev))
	var ids: Array[String] = targets.duplicate()
	if not ids.has(a.id):
		ids.append(a.id)
	for id: String in ids:
		var me: BattleActor = _actor(id)
		tl.add(60.0, 300.0, func(p: float) -> void:
			if me != null:
				me.flash(STEEL, 0.5 * sin(p * PI)))
	for e: Dictionary in ev:
		_apply_event(tl, 200.0, e)
	tl.hold_until(600.0)


## Items, flee and anything without its own timeline: a short beat and the events.
func _plain(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary]) -> void:
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void:
		var line: String = ""
		for e: Dictionary in ev:
			if e.get("t", "") == "flee_fail":
				line = Data.text("battle.log.flee_fail")
			elif e.get("t", "") == "fled":
				line = Data.text("battle.log.fled")
		if line.is_empty():
			_say_use(a, name_, ev)
		else:
			ui.say(line))
	for tid: String in targets:
		var tgt: BattleActor = _actor(tid)
		if tgt != null:
			tl.at(150.0, func() -> void: BattleVfx.motes(stage, tgt.target_box(), 5, rng))
	var dmg: bool = false
	for e: Dictionary in ev:
		if e.get("t", "") == "damage":
			dmg = true
	if dmg:
		impact(tl, 300.0, ev)
	else:
		for e: Dictionary in ev:
			_apply_event(tl, 300.0, e)
	tl.hold_until(800.0)


# --- the Thief -----------------------------------------------------------------------------------

## Lantern Flash: he unshutters the lantern. Two hard frames of warm light (#F2B65A), Bayer-
## dithered (3/4 of the pixels, then 3/8), on him and on whoever it dazzles; then nothing.
func _lantern_flash(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void: _say_use(a, name_, ev))
	tl.add(0.0, 200.0, func(p: float) -> void:
		if me != null:
			me.offset.x = 6.0 * Timeline.ease_in_quad(p))
	var lit: Array[BattleActor] = []
	if me != null:
		lit.append(me)
	for tid: String in targets:
		if _actor(tid) != null:
			lit.append(_actor(tid))
	var frame_ms: float = 1000.0 / 30.0
	tl.at(220.0, func() -> void:
		Audio.sfx("holy_chime")
		for x: BattleActor in lit:
			x.flash_dithered(LANTERN, 0.75))
	tl.at(220.0 + frame_ms, func() -> void:
		for x: BattleActor in lit:
			x.flash_dithered(LANTERN, 0.375))
	tl.at(220.0 + 2.0 * frame_ms, func() -> void:
		for x: BattleActor in lit:
			x.unflash())
	for e: Dictionary in ev:
		_apply_event(tl, 220.0, e)
	tl.add(420.0, 220.0, func(p: float) -> void:
		if me != null:
			me.offset.x = 6.0 * (1.0 - Timeline.ease_out_quad(p)))
	tl.hold_until(800.0)


## Smoke and Run. The wind-up: the tell, a step back toward the dark, the fleeing mark. The
## escape: a puff of 1 px smoke and he is gone (a quick Bayer dissolve inside the smoke).
func _smoke_and_run(tl: Timeline, a: Combatant, ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void: _say_use(a, name_, ev))
	var gone: bool = ev.any(func(e: Dictionary) -> bool: return e.get("t") == "escaped")
	if not gone:
		tl.add(0.0, 300.0, func(p: float) -> void:
			if me != null:
				me.offset.x = -6.0 * Timeline.ease_out_quad(p))
		for e: Dictionary in ev:
			_apply_event(tl, 200.0, e)
		tl.hold_until(800.0)
		return
	tl.at(150.0, func() -> void:
		if me != null:
			BattleVfx.smoke_puff(stage, me.target_box(), rng)
			me.die())
	tl.add(200.0, 300.0, func(p: float) -> void:
		if me != null:
			me.set_dissolve(p, 0))
	for e: Dictionary in ev:
		_apply_event(tl, 200.0, e)
	tl.hold_until(1000.0)


## Mercy: he drops the knife (the sprite sinks 2 px and stays down) and begs.
func _beg(tl: Timeline, a: Combatant, ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void:
		_say_use(a, name_, ev)
		if me != null:
			me.idle_on = false
			me.offset.y = 2.0)
	tl.hold_until(700.0)


## The hero's answer. Spare: the items go back to the bag and he slips away (a short walk out
## and a Bayer dissolve). Finish: a blow and the usual death, EXP, recovered items.
func mercy(ev: Array[Dictionary]) -> Timeline:
	var tl := Timeline.new()
	for e: Dictionary in ev:
		match str(e.get("t", "")):
			"mercy_spared":
				var me: BattleActor = _actor(str(e["target"]))
				var c: Combatant = state.get_c(str(e["target"]))
				var who: Combatant = state.mercy_chooser()
				var items: Array = e.get("items", [])
				tl.at(0.0, func() -> void:
					var line: String = Data.text("battle.log.spared_foe") % [who.name if who != null else "", c.name]
					if not items.is_empty():
						line += " " + Data.text("battle.log.spared_items") % _item_names(items)
					ui.say(line))
				tl.add(200.0, 500.0, func(p: float) -> void:
					if me != null:
						me.offset.x = -16.0 * p
						me.set_dissolve(p, 0))
				tl.at(200.0, func() -> void:
					if me != null:
						me.die())
			"mercy_finish":
				var by: Combatant = state.get_c(str(e.get("by", "")))
				tl.at(0.0, func() -> void:
					ui.say(Data.text("battle.log.finished") % (by.name if by != null else "")))
	var rest: Array[Dictionary] = []
	for e: Dictionary in ev:
		if not (str(e.get("t", "")) in ["mercy_spared", "mercy_finish"]):
			rest.append(e)
	if ev.any(func(e: Dictionary) -> bool: return e.get("t") == "mercy_finish"):
		impact(tl, 250.0, rest)
		tl.at(600.0, func() -> void:
			for e: Dictionary in rest:
				if e.get("t") == "recovered" and not (e.get("items", []) as Array).is_empty():
					ui.say(Data.text("battle.log.recovered") % _item_names(e["items"])))
	else:
		for e: Dictionary in rest:
			_apply_event(tl, 200.0, e)
	tl.hold_until(1100.0)
	return tl


# --- bandits and hooligans ---------------------------------------------------------------------

## The crossbowman: a bolt from the crossbow's tip (sprite-local 110,44) to the target box centre
## in 150 ms, then the impact.
func _bolt(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void:
		_say_use(a, name_, ev)
		Audio.sfx("arrow_release"))
	var hit_id: String = _first_target(targets)
	for e: Dictionary in ev:
		if e.get("t", "") == "redirect":
			hit_id = str(e["to"])
	var tgt: BattleActor = _actor(hit_id)
	if me == null or tgt == null:
		impact(tl, 200.0, ev)
		tl.hold_until(800.0)
		return
	var bolt := BattleVfx.Arrow.new()
	tl.at(80.0, func() -> void:
		var f: Vector2i = me.draw_feet()
		bolt.a = Vector2(f) - BattleActor.ANCHOR + Vector2(110, 44)
		bolt.b = tgt.target_box().get_center()
		stage.layer("vfx").add_child(bolt))
	tl.add(80.0, 150.0, func(p: float) -> void:
		bolt.p = p
		bolt.queue_redraw()
		if p >= 1.0:
			bolt.queue_free())
	impact(tl, 230.0, ev)
	tl.hold_until(850.0)


## A wind-up (Sundering Chop, Aimed Shot): the tell; he draws back 4 px and holds. The wind-up
## mark (and an Aimed Shot's crosshair on its target) come up with it.
func _windup(tl: Timeline, a: Combatant, ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void: _say_use(a, name_, ev))
	tl.add(0.0, 250.0, func(p: float) -> void:
		if me != null:
			me.offset.x = -4.0 * Timeline.ease_out_quad(p))
	for e: Dictionary in ev:
		_apply_event(tl, 250.0, e)
	tl.add(650.0, 200.0, func(p: float) -> void:
		if me != null:
			me.offset.x = -4.0 * (1.0 - p))
	tl.hold_until(900.0)


## Turns that hit no one: Reload (a 1 px crank, twice), a stumble (a lurch forward and down),
## Another Round (he drinks: a 1 px tilt back, the heal).
func _self_beat(tl: Timeline, a: Combatant, ev: Array[Dictionary], kind: String) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	tl.at(0.0, func() -> void: _say_use(a, name_, ev))
	match kind:
		"reload":
			for k: int in 2:
				tl.at(150.0 + 220.0 * k, func() -> void:
					if me != null:
						me.offset.y = 1.0)
				tl.at(260.0 + 220.0 * k, func() -> void:
					if me != null:
						me.offset.y = 0.0)
		"stumble":
			tl.add(0.0, 300.0, func(p: float) -> void:
				if me != null:
					me.offset = Vector2(roundf(5.0 * sin(p * PI)), roundf(2.0 * sin(p * PI))))
			tl.at(300.0, func() -> void:
				if me != null:
					me.offset = Vector2.ZERO)
		"drink":
			tl.add(0.0, 300.0, func(p: float) -> void:
				if me != null:
					me.offset.x = -roundf(2.0 * sin(p * PI)))
	for e: Dictionary in ev:
		_apply_event(tl, 300.0, e)
	tl.hold_until(800.0)


## Lord's Command: Aldric's line; a 2-frame gold flash on him; a gold "!" over every townsman it
## sends home (those who stand firm get none); they drop their weapons and walk off left
## together (0.6 s at most).
func _command(tl: Timeline, a: Combatant, ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	var name_: String = _use_name(ev)
	var sent: Array[String] = []
	for e: Dictionary in ev:
		if e.get("t", "") == "sent_home":
			sent.append(str(e["target"]))
	tl.at(0.0, func() -> void:
		_say_use(a, name_, ev)
		ui.banner.show_text(name_)
		ui.banner.modulate.a = 1.0
		Audio.sfx("holy_chime"))
	var frame_ms: float = 1000.0 / 30.0
	tl.at(60.0, func() -> void:
		if me != null:
			me.flash(BattleVfx.HOLY, 1.0))
	tl.at(60.0 + frame_ms, func() -> void:
		if me != null:
			me.flash(BattleVfx.HOLY, 0.5))
	tl.at(60.0 + 2.0 * frame_ms, func() -> void:
		if me != null:
			me.unflash())
	for e: Dictionary in ev:
		var tid: String = str(e.get("target", ""))
		if e.get("t", "") == "sent_home" and _actor(tid) != null:
			var ta: BattleActor = _actor(tid)
			tl.at(160.0, func() -> void: ui.number(ta.target_box(), "!", "holy"))
	if not sent.is_empty():
		tl.at(450.0, func() -> void:
			var names: Array[String] = []
			for id: String in sent:
				names.append(state.get_c(id).name)
			var line: String = Data.text("battle.log.sent_home") % names[0] if names.size() == 1 \
				else Data.text("battle.log.sent_home_many") % _join(names)
			var firm: Array[String] = []
			for e: Dictionary in ev:
				if e.get("t", "") == "stands_firm":
					firm.append(state.get_c(str(e["target"])).name)
			if not firm.is_empty():
				line += " " + Data.text("battle.log.stands_firm") % _join(firm)
			ui.say(line))
	for id: String in sent:
		var ta: BattleActor = _actor(id)
		if ta == null:
			continue
		tl.at(450.0, func() -> void:
			ta.idle_on = false
			ta.die())
		tl.add(450.0, 600.0, func(p: float) -> void:
			ta.offset.x = -roundf(36.0 * p)
			ta.set_dissolve(maxf(0.0, (p - 0.4) / 0.6), 0))
	for e: Dictionary in ev:
		if not (e.get("t", "") in ["sent_home", "stands_firm", "command"]):
			_apply_event(tl, 450.0, e)
	tl.at(1000.0, func() -> void: ui.banner.visible = false)
	tl.hold_until(1150.0)


## Lose Heart, at the start of his turn: the line, a 1 px dust puff, and he runs off left with
## a Bayer fade (0.5 s).
func run_off(ev: Array[Dictionary]) -> Timeline:
	var tl := Timeline.new()
	for e: Dictionary in ev:
		if e.get("t", "") != "ran_off":
			continue
		var c: Combatant = state.get_c(str(e["actor"]))
		var me: BattleActor = _actor(c.id)
		tl.at(0.0, func() -> void:
			ui.say(Data.text("battle.log.ran_off") % c.name)
			if me != null:
				var f: Vector2i = me.draw_feet()
				BattleVfx.dust_puff(stage, Vector2(f), rng)
				me.idle_on = false
				me.die())
		tl.add(0.0, 500.0, func(p: float) -> void:
			if me != null:
				me.offset.x = -roundf(48.0 * Timeline.ease_in_quad(p))
				me.set_dissolve(maxf(0.0, (p - 0.3) / 0.7), 0))
	for e: Dictionary in ev:
		if e.get("t", "") != "ran_off":
			_apply_event(tl, 100.0, e)
	tl.hold_until(900.0)
	return tl


## "Aldric and Garron", "A, B and C".
func _join(names: Array[String]) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " " + Data.text("battle.log.and", "and") + " " + names[-1]
