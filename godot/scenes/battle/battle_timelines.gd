class_name BattleTimelines
extends RefCounted
## Builds the action timelines (5_battle.md §5) for a command and its rule events.
## Times in ms. Every timeline applies the rule events at its impact, so HP bars, numbers,
## flashes and deaths land with the blow, not when the rules resolved.

const STEEL := Color("#9AA6B8")
const LANTERN := Color("#F2B65A")

var place: BattlePlace
var stage: BattleStage
var ui: BattleUI
var state: BattleState
var rng: RandomNumberGenerator
const Rig = preload("strikes/rig.gd")
const Contact = preload("strikes/contact.gd")
const TUNE = preload("strikes/feedback.tres")
const Seal = preload("strikes/seal.gd")
const Missile = preload("strikes/missile.gd")
var combos := {}
const Assault = preload("enemies/assault.gd")
var patterns := {}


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
	if a.is_hero() and a.has_status("dominated"):
		skill_id = "attack"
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
	# Multi-target commands are expanded inside BattleState.perform, not in the menu.
	if a.is_hero() and vfx in ["arrow_volley","holy_columns","wrath"]:
		targets.clear()
		for event in ev:
			if event.t in ["damage","heal","miss","no_effect"] and not targets.has(event.target):
				targets.append(event.target)
	match vfx:
		"oath_strike","melee_dash","lunge","melee_short":
			_melee(tl,a,skill_id,targets,ev)
		"arrow", "arrow_volley":
			_arrows(tl, a, targets, ev, skill_id)
		"holy_column", "wrath", "exorcism_ring":
			_holy(tl, a, targets, ev, skill_id, false)
		"holy_columns", "outline_ivory", "absolution", "gold_thread":
			_holy(tl, a, targets, ev, skill_id, true)
		"prayer":
			_prayer(tl, a, ev)
		"guard":
			_guard(tl, a, targets, ev)
		"lunge_right_30","lunge_right_24","glide","shoot_bolt":
			_assault(tl,a,skill_id,targets,ev)
		"lantern_flash":
			_lantern_flash(tl, a, targets, ev)
		"smoke_and_run":
			_smoke_and_run(tl, a, ev)
		"beg":
			_beg(tl, a, ev)
		"windup":
			_windup(tl, a, ev)
		"reload", "stumble", "drink":
			_self_beat(tl, a, ev, vfx)
		"command_banner":
			_command(tl, a, ev)
		_:
			_plain(tl, a, targets, ev)
	if not a.is_hero() and vfx in ["windup","stumble","drink","reload","lantern_flash"]:
		_performance(tl,a,skill_id,"break" if vfx=="stumble" else vfx,[],
			220 if vfx=="lantern_flash" else 300,tl.length_ms,ev)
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

## Resolve presentation at contact, before changing the displayed HP. A
## Last Sacrament event may report more damage than was actually lost.
func _receive(e: Dictionary, context: Dictionary) -> String:
	var c := state.get_c(e.target)
	var body := _actor(c.id)
	var hit := Contact.describe(c,e,context,ui.shown_hp[c.id])
	var from := _actor(context.get("source",e.get("by","")))
	var center := body.target_box().get_center()
	var origin: Vector2 = context.get("origin",from.target_box().get_center() if from else center-Vector2.DOWN)
	hit.axis = origin.direction_to(center)
	if hit.axis==Vector2.ZERO: hit.axis = Vector2.DOWN
	hit.point = center
	hit.floor = body.feet
	hit.water = _surface()=="water"
	var valid := true
	if context.has("rig"):
		valid = is_instance_valid(context.rig) and not context.rig.cancelled
	if valid:
		body.reaction.take(hit)
		if not hit.tick and hit.outcome in ["hit","block"]:
			stage.contact(hit)
	if hit.outcome in ["block","ward"]: return "blocked"
	if hit.crit: return "critical"
	if hit.element!="": return hit.element
	return "received" if c.is_hero() else "normal"


func impact(tl: Timeline, at: float, ev: Array[Dictionary]) -> void:
	for e in ev:
		_apply_event(tl,at,e)


func _apply_event(tl: Timeline, at: float, e: Dictionary, context: Dictionary = {}) -> void:
	var t: String = str(e.get("t", ""))
	if t=="interrupted":
		var target := state.get_c(e.target)
		if target and target.alive() and not target.is_hero():
			var body := _actor(target.id)
			var reaction := Assault.new()
			reaction.bind(body,"interrupt",0,0)
			reaction.configure("break",[],105,360)
			tl.at(at,func(): stage.layer("actors").add_child(reaction))
			tl.add(at,360,func(p: float):
				if is_instance_valid(reaction):
					reaction.sample(p*360))
	match t:
		"damage":
			tl.at(at, func() -> void:
				var c: Combatant = state.get_c(str(e["target"]))
				var lost := maxi(0,ui.shown_hp[c.id]-int(e.hp))
				var kind := _receive(e,context)
				ui.on_hp(str(e["target"]), int(e["hp"]))
				var aff: String = str(e.get("aff", "normal"))
				var tag: String = ""
				if aff == "weak":
					tag = Data.text("battle.tag.weak")
				elif aff == "resist":
					tag = Data.text("battle.tag.resist")
				if e.get("crit",false):
					kind = "critical"
					tag = Data.text("battle.tag.crit") + ("  "+tag if aff in ["weak","resist"] else "")
				ui.number(_actor(c.id).target_box(), str(mini(lost,int(e["amount"]))), kind, tag))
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
		"miss":
			if e.get("evaded",false):
				tl.at(at,func():
					_receive(e,context)
					ui.number(_actor(e.target).target_box(),"Miss","normal"))
		"no_effect":
			tl.at(at, func() -> void:
				_receive(e,context)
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
		if a.reaction: a.reaction.clear()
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

func _sequence(a: Combatant) -> int:
	var now := stage.real_t
	var gear: Array = GameState.party.get(a.id,{}).get("equipment",[])
	var last: Dictionary = combos.get(a.id,{})
	var k := 0
	if last and now-last.time<TUNE.reset_seconds and last.gear==gear:
		k = (int(last.index)+1)%4
	combos[a.id] = {"time":now,"index":k,"gear":gear.duplicate()}
	return k


func _hold(ev: Array[Dictionary]) -> float:
	var hold := 0.0
	for e in ev:
		if e.t=="damage" and e.amount>0:
			var hit := Contact.describe(state.get_c(e.target),e,{},ui.shown_hp[e.target])
			hold = maxf(hold,hit.pause)
	return hold


func _finisher(e: Dictionary) -> bool:
	return e.get("killed",false) and (state.outcome=="win" or state.get_c(e.target).def_id in ["necromancer","werewolf"])


func _rig(tl: Timeline,a: Combatant,skill: String,aim: Vector2,ev: Array[Dictionary],at: float,end: float) -> Rig:
	var me := _actor(a.id)
	var rig := Rig.new()
	var crit := ev.any(func(e): return e.t=="damage" and e.get("crit",false))
	var final := ev.any(_finisher)
	var hold := _hold(ev)
	var index := _sequence(a) if skill=="attack" else 0
	var gear: Array = GameState.party.get(a.id,{}).get("equipment",[])
	var enchant := a.has_status("holy_water") or gear.any(func(id): return Campaign.WEAPONS.get(id)==a.id)
	rig.owner_state = a
	rig.setup(me,skill,aim,index,at,end,hold,crit,final,enchant)
	tl.at(0,func():
		if me.pose:
			me.pose.release()
		stage.layer("actors").add_child(rig))
	tl.add(0,end,func(p: float):
		if is_instance_valid(rig):
			rig.sample(p*end))
	return rig


func _connect(tl: Timeline,at: float,a: Combatant,ev: Array[Dictionary],skill: String,origin: Vector2) -> void:
	var context := {"source":a.id,"role":a.def_id,"skill":skill,"origin":origin}
	for e in ev:
		_apply_event(tl,at,e,context)


func _melee(tl: Timeline,a: Combatant,skill: String,targets: Array[String],ev: Array[Dictionary]) -> void:
	var tid := _first_target(targets)
	for e in ev:
		if e.t=="damage":
			tid = e.target
			break
	var tgt := _actor(tid)
	if not tgt:
		_plain(tl,a,targets,ev)
		return
	var oath := skill=="oath_strike"
	var at := 340.0 if a.id=="aldric" else 170.0
	var end := 1100.0 if a.id=="aldric" else 760.0
	var name_ := _use_name(ev)
	tl.at(0,func():
		_say_use(a,name_,ev)
		if oath:
			ui.banner.show_text(name_)
			ui.banner.modulate.a = 1)
	if oath:
		tl.at(600,func():ui.banner.visible = false)
	tl.at(at*0.5,func():Audio.sfx("dash"))
	_rig(tl,a,skill,tgt.target_box().get_center(),ev,at,end)
	_connect(tl,at,a,ev,skill,_actor(a.id).target_box().get_center())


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


func opening(ms: float) -> Timeline:
	var tl := Timeline.new().hold_until(ms)
	for c in state.enemies():
		if c.def_id in ["werewolf","necromancer"]:
			_performance(tl,c,"arrival","intro",[],0.49*ms,ms,[])
	return tl


# The existing AI pause doubles as the first part of the wind-up. Combat
# resolution still runs after this pause. Isolated capture timelines also
# work without a prelude, with the original contact times.
func prepare(a: Combatant,cmd: Dictionary,ms: float) -> Timeline:
	var tl := Timeline.new().hold_until(ms)
	var id: String = cmd.skill
	var act := state.enemy_action(a,id)
	if act.is_empty():
		return tl
	var style := "strike"
	if act.has("windup") and not a.has_status("winding"):
		style = "windup"
	elif id in ["reload","another_round","lantern_flash"]:
		style = id
	var positions: Array[Vector2] = []
	for tid: String in cmd.get("targets",[]):
		var victim := _actor(tid)
		if victim:
			positions.append(victim.target_box().get_center())
	var body := _actor(a.id)
	var rig := Assault.new()
	rig.bind(body,id,_variation(a),ms)
	rig.heavy = rig.heavy or act.has("windup")
	rig.configure(style,positions,_contact_time(a,id),900)
	tl.at(0,func(): stage.layer("actors").add_child(rig))
	tl.add(0,ms,func(p: float):
		if is_instance_valid(rig):
			rig.sample((p-1)*ms))
	return tl


func _variation(a: Combatant) -> int:
	return int(patterns.get(a.id,["E_front_1","E_front_2","E_back_1","E_back_2"].find(a.id))) & 3


func _contact_time(a: Combatant,id: String) -> float:
	if id=="lantern_flash":
		return 220
	if a.def_id=="bandit_crossbow":
		return 230
	if a.def_id in ["wraith","marine_ghost"]:
		return 320
	return 170


func _performance(tl: Timeline,a: Combatant,id: String,style: String,points: Array[Vector2],
		at: float,end: float,events: Array[Dictionary]) -> Assault:
	var body := _actor(a.id)
	var rig := body.pose as Assault
	if not rig or rig.skill!=id:
		rig = Assault.new()
		rig.bind(body,id,_variation(a),0)
		tl.at(0,func(): stage.layer("actors").add_child(rig))
	if style=="strike":
		patterns[a.id] = (rig.variant+1)%4
	rig.missed = events.any(func(e): return e.get("evaded",false))
	var hits := {}
	for e in events:
		if e.t=="redirect":
			rig.redirected_to = e.to
			rig.guarded = true
		if e.t=="damage" and e.get("by","")!="sacrament":
			rig.second = rig.second or hits.has(e.target)
			hits[e.target] = true
			rig.guarded = rig.guarded or state.get_c(e.target).has_status("guard")
	rig.sidestep = a.woodland and a.last_turn%3==1
	rig.heavy = rig.heavy or state.enemy_action(a,id).has("windup")
	rig.floor_kind = _surface()
	rig.configure(style,points,at,end)
	tl.add(0,end,func(p: float):
		if is_instance_valid(rig):
			rig.sample(p*end))
	return rig


func _surface() -> String:
	if place.encounter.get("variant",{}).get("id","")=="riverbank_tint":
		return "water"
	match place.encounter.get("arena",""):
		"lakeshore": return "water"
		"forest": return "grass"
		"outskirts": return "soil"
		"manor_bedroom","manor_library": return "wood"
	return "stone"


func _assault(tl: Timeline,a: Combatant,id: String,targets: Array[String],ev: Array[Dictionary]) -> void:
	var at := _contact_time(a,id)
	var end := 850.0 if at==230 else (900.0 if at==320 else 760.0)
	var points: Array[Vector2] = []
	for e in ev:
		if e.t=="damage" and e.get("by","")!="sacrament":
			var point := _actor(e.target).target_box().get_center()
			if not points.has(point):
				points.append(point)
	if points.is_empty():
		for tid in targets:
			if _actor(tid):
				points.append(_actor(tid).target_box().get_center())
	var rig := _performance(tl,a,id,"strike",points,at,end,ev)
	tl.at(0,func():
		_say_use(a,_use_name(ev),ev)
		if not rig.bolt:
			Audio.sfx("wraith_hiss" if rig.caster else "dash"))
	if rig.bolt:
		tl.at(at-150,func():
			if is_instance_valid(rig) and not rig.cancelled:
				Audio.sfx("arrow_release"))
	var seen := {}
	rig.contact_hold = _hold(ev)
	var context := {"source":a.id,"role":a.def_id,"skill":id,"rig":rig,"redirect":rig.redirected_to,
		"origin":rig.launch_point() if rig.bolt or rig.caster else rig.actor.target_box().get_center()}
	var beat := at
	for e in ev:
		if e.t=="damage":
			if e.get("by","")!="sacrament":
				beat = at+(140 if seen.has(e.target) else 0)
				seen[e.target] = beat
		_apply_event(tl,beat,e,context)


## Elira: an arrow from her draw hand (sprite-local 46,40) to the targetBox centre in 180 ms.
func _arrows(tl: Timeline,a: Combatant,targets: Array[String],ev: Array[Dictionary],skill: String) -> void:
	targets = targets.filter(func(id): return _actor(id)!=null)
	if targets.is_empty():
		_plain(tl,a,targets,ev)
		return
	var name_ := _use_name(ev)
	tl.at(0,func(): _say_use(a,name_,ev))
	var last := 300.0+70*(targets.size()-1)
	var rig := _rig(tl,a,skill,_actor(targets[0]).target_box().get_center(),ev,300,last+650)
	var rest: Array[Dictionary] = ev.duplicate()
	for i in targets.size():
		var tid := targets[i]
		var start := 120.0+70*i
		var point := _actor(tid).target_box().get_center()
		rig.shots.append(point)
		var arrow := Missile.new()
		arrow.setup(rig.launch(i),point,rig.palette[0])
		tl.at(start,func():
			stage.layer("vfx").add_child(arrow)
			Audio.sfx("arrow_release"))
		tl.add(start,180,arrow.fly)
		var events: Array[Dictionary] = []
		for event in ev:
			if event.get("target","")==tid:
				events.append(event)
				rest.erase(event)
		_connect(tl,start+180,a,events,skill,arrow.origin)
	for e in rest:
		_apply_event(tl,last,e)


func _seal(tl: Timeline,skill: String,me: BattleActor,target: BattleActor) -> void:
	var seal := Seal.new()
	seal.rite = skill
	seal.position = target.target_box().get_center()
	seal.source = me.target_box().get_center()-seal.position
	tl.at(200,func(): stage.layer("vfx").add_child(seal))
	tl.add(200,600,seal.step)


## Malachai's rites: the crucifix light ramps to 2.0, then a thin dithered warm column falls
## on each target (ivory on allies), then the impact. Pale gold, never fire.
func _holy(tl: Timeline, a: Combatant, targets: Array[String], ev: Array[Dictionary], skill: String, on_allies: bool) -> void:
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
	var casting := a.is_hero() and not skill.begins_with("item:")
	if casting:
		_rig(tl,a,skill,me.feet+Vector2.LEFT,ev,400,1000)
	for tid: String in targets:
		var tgt: BattleActor = _actor(tid)
		if tgt == null:
			continue
		if casting and not on_allies and not ev.any(func(e): return e.t=="damage" and e.target==tid and e.amount>0):
			continue
		var col := BattleVfx.HolyColumn.new()
		if casting:
			_seal(tl,skill,me,tgt)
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
	elif casting:
		_connect(tl,400,a,ev,skill,_actor(a.id).target_box().get_center())
	else:
		impact(tl, 400.0, ev)
	tl.add(500.0, 300.0, func(p: float) -> void:
		if me != null:
			me.light_boost = 2.0 - p)
	tl.at(900.0, func() -> void: ui.banner.visible = false)
	tl.hold_until(1000.0)


func _prayer(tl: Timeline, a: Combatant, ev: Array[Dictionary]) -> void:
	var me: BattleActor = _actor(a.id)
	_rig(tl,a,"prayer",me.feet+Vector2.LEFT,ev,400,950)
	_seal(tl,"prayer",me,me)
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
	var extra := 200.0 if a.woodland else 0.0
	if a.woodland:
		var warning := "Aimed Shot" if a.def_id=="bandit_crossbow" else "Sundering Chop"
		tl.at(0,func():
			ui.banner.show_text(warning)
			ui.banner.modulate.a = 1)
		tl.at(850,func(): ui.banner.visible = false)
	tl.add(650.0+extra, 200.0, func(p: float) -> void:
		if me != null:
			me.offset.x = -4.0 * (1.0 - p))
	tl.hold_until(900.0+extra)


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
	_rig(tl,a,"lords_command",me.feet+Vector2.LEFT,ev,400,950)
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
