extends GutTest
## Balance check for the Thief (thief prompt §1), not part of the suite (no test_ prefix). Run:
##   godot --headless --path . -s addons/gut/gut_cmdln.gd -gtest=res://tests/tools/sim_thief.gd -gexit
## Party levels 2–4, full HP, the new-game bag (Pilfer has something to take; the heroes use no
## items), against 1, 2 and 3 thieves, N battles each, with sim_drowned's plain player policy.
## Mercy is answered "Finish it" half the time, "Spare him" the other half.
## Targets: one thief ~98% wins in 3–5 rounds; three thieves at level 3: 85–95% wins; Pilfer in
## about half the fights. A win: the party is not defeated (the thieves fall, are spared or run).
## Results in handoff/reports/thief/BALANCE.md. SIM_SCALE as in sim_drowned ("thief.hp=1.2").

var N: int = 400
const MAX_TURNS: int = 400

var _enemies: Dictionary


func _scaled() -> Dictionary:
	var doc: Dictionary = Data.enemies().duplicate(true)
	for part: String in OS.get_environment("SIM_SCALE").split(",", false):
		var kv: PackedStringArray = part.split("=")
		var path: PackedStringArray = kv[0].split(".")
		var e: Dictionary = doc[path[0]]
		if path.size() == 2:
			e[path[1]] = int(round(float(e[path[1]]) * float(kv[1])))
		else:
			for a: Dictionary in e["actions"]:
				if a["id"] == path[1]:
					a[path[2]] = float(a[path[2]]) * float(kv[1])
	return doc


func _party(level: int) -> Dictionary:
	GameState.reset()
	var prog := Progression.from_data()
	var party: Dictionary = GameState.party.duplicate(true)
	for id: String in party:
		var e: Dictionary = party[id]
		prog.add_xp(id, e, prog.total_xp_to(level) - int(e.get("xp", 0)))
		e["hp"] = -1
	return party


func _battle(party: Dictionary, n: int, seed_value: int) -> BattleState:
	var s := BattleState.new(BattleRules.from_data(), Data.skills(), _enemies, Data.items())
	s.rng.seed = seed_value
	var slots: Dictionary = {}
	for h: Dictionary in Data.formation()["heroes"]:
		slots[str(h["default"])] = str(h["slot"])
	for id: String in Data.hero_ids():
		if party.has(id):
			s.add_hero(id, str(slots[id]), Data.hero(id).get("stats", {}), party[id])
	var form: Array = []
	for i: int in n:
		form.append("thief")
	var es: Dictionary = World2Rules.formation_slots(form)
	for slot: String in es:
		s.add_enemy(slot, str(es[slot]))
	s.inventory = GameState.inventory.duplicate()
	s.start()
	return s


func _weakest(s: BattleState, a: Combatant, sk: Dictionary) -> Combatant:
	var best: Combatant = null
	for t: Combatant in s.valid_targets(a, sk):
		if best == null or t.hp < best.hp:
			best = t
	return best


func _try(s: BattleState, a: Combatant, id: String, target: Combatant = null) -> bool:
	var sk: Dictionary = s.hero_skill(a, id)
	if sk.is_empty() or not s.can_use(a, sk)["ok"]:
		return false
	var tg: Combatant = target if target != null else _weakest(s, a, sk)
	var ids: Array = []
	match str(sk.get("target", "enemy")):
		"self", "all_allies", "all_enemies", "all_unholy":
			ids = []
		_:
			if tg == null or not s.valid_targets(a, sk).has(tg):
				return false
			ids = [tg.id]
	s.perform(a, id, ids)
	return true


## A plain player. Elira pins a thief who winds up Smoke and Run; Malachai heals under half
## HP, otherwise prays (Holy Water has no target among the living).
func _hero_turn(s: BattleState, a: Combatant) -> void:
	match a.def_id:
		"malachai":
			var low: int = 0
			for h: Combatant in s.heroes(true):
				if h.hp_ratio() < 0.5:
					low += 1
			if low >= 1 and _try(s, a, "sanctuary"):
				return
			if _try(s, a, "prayer"):
				return
		"aldric":
			if _try(s, a, "oath_strike"):
				return
		"elira":
			for e: Combatant in s.enemies(true):
				if e.has_status("fleeing") and _try(s, a, "pinning_shot", e):
					return
			if s.enemies(true).size() >= 2 and _try(s, a, "volley"):
				return
		"garron":
			if _try(s, a, "reach_thrust"):
				return
	if not _try(s, a, "attack"):
		_try(s, a, "guard")


func _run(party: Dictionary, n: int, seed_value: int, st: Dictionary) -> void:
	var s := _battle(party, n, seed_value)
	var hero_turns: int = 0
	var turns: int = 0
	var stole: bool = false
	var party_size: int = s.heroes(true).size()
	while s.outcome.is_empty() and turns < MAX_TURNS:
		var t: Dictionary = s.next_turn()
		if t.is_empty():
			break
		if bool(t["skip"]):
			continue
		var a: Combatant = t["actor"]
		turns += 1
		if s.is_auto(a):
			var d: Dictionary = s.decide(a)
			var ev: Array[Dictionary] = s.perform(a, str(d["skill"]), d["targets"])
			for e: Dictionary in ev:
				match str(e.get("t", "")):
					"steal":
						stole = true
						st["steals"] += 1
					"flee_windup":
						st["windups"] += 1
					"escaped":
						st["escapes"] += 1
					"beg":
						st["begs"] += 1
			if not s.pending_mercy.is_empty():
				s.resolve_mercy(s.rng.randf() < 0.5)
		else:
			hero_turns += 1
			_hero_turn(s, a)
	st["n"] += 1
	st["rounds"] += float(hero_turns) / party_size
	if stole:
		st["pilfer_fights"] += 1
	if s.outcome != "lose" and turns < MAX_TURNS:
		st["wins"] += 1
	if s.outcome == "escaped":
		st["escaped_end"] += 1
	var left: int = 0
	var max_total: int = 0
	for h: Combatant in s.heroes():
		left += h.hp
		max_total += h.max_hp
	st["hp_left"] += float(left) / max_total


func test_simulate() -> void:
	_enemies = _scaled()
	if not OS.get_environment("SIM_N").is_empty():
		N = int(OS.get_environment("SIM_N"))
	var t: Dictionary = _enemies["thief"]
	print("THIEF hp %d atk %d def %d spd %d xp %d" % [int(t["hp"]), int(t["attack"]), int(t["defense"]), int(t["speed"]), int(t["xp"])])
	for level: int in [2, 3, 4]:
		var party: Dictionary = _party(level)
		for n: int in [1, 2, 3]:
			var st: Dictionary = {"n": 0, "wins": 0, "rounds": 0.0, "hp_left": 0.0, "pilfer_fights": 0, "steals": 0,
				"windups": 0, "escapes": 0, "begs": 0, "escaped_end": 0}
			for i: int in N:
				_run(party, n, 5000 + i, st)
			print("SIM L%d ×%d  win %5.1f%%  rounds %4.1f  hpLeft %3.0f%%  pilfer fights %4.1f%%  steals/fight %.2f  windups %.2f  escapes %.2f  begs %.2f  ended-escaped %4.1f%%" % [
				level, n, 100.0 * st["wins"] / st["n"], st["rounds"] / st["n"], 100.0 * st["hp_left"] / st["n"],
				100.0 * st["pilfer_fights"] / st["n"], float(st["steals"]) / st["n"], float(st["windups"]) / st["n"],
				float(st["escapes"]) / st["n"], float(st["begs"]) / st["n"], 100.0 * st["escaped_end"] / st["n"]])
	assert_true(true)
