extends GutTest
## Balance check for the drowned groups (drowned prompt §8), not part of the suite (no test_
## prefix). Run:
##   godot --headless --path . -s addons/gut/gut_cmdln.gd -gtest=res://tests/tools/sim_drowned.gd -gexit
## Targets (drowned prompt §8): 85–95% wins at danger 2, 65–85% at danger 3. The Drowned (×4.4) and the
## Fisherman (×2.5) were buffed to meet them; results in handoff/reports/water/drowned/BALANCE.md.
## A level-4 party, full HP, no items, against every danger-2 and danger-3 water formation,
## N battles each, with a simple player policy (_hero_turn). Prints one line per group.

var N: int = 500
var LEVEL: int = 4
const MAX_TURNS: int = 400

var _enemies: Dictionary


## SIM_SCALE="drowned.hp=1.5,drowned_fisherman.attack=1.2" tries numbers without editing JSON.
func _scaled() -> Dictionary:
	var doc: Dictionary = Data.enemies().duplicate(true)
	for part: String in OS.get_environment("SIM_SCALE").split(",", false):
		var kv: PackedStringArray = part.split("=")
		var path: PackedStringArray = kv[0].split(".")
		var e: Dictionary = doc[path[0]]
		if path.size() == 2:
			e[path[1]] = int(round(float(e[path[1]]) * float(kv[1])))
		else:  # enemy.action.field
			for a: Dictionary in e["actions"]:
				if a["id"] == path[1]:
					a[path[2]] = float(a[path[2]]) * float(kv[1])
	return doc


func _party() -> Dictionary:
	GameState.reset()
	var prog := Progression.from_data()
	var party: Dictionary = GameState.party.duplicate(true)
	for id: String in party:
		var e: Dictionary = party[id]
		e["hp"] = -1
		prog.add_xp(id, e, prog.total_xp_to(LEVEL) - int(e.get("xp", 0)))
		e["hp"] = -1
	return party


func _battle(party: Dictionary, form: Array, seed_value: int) -> BattleState:
	var s := BattleState.new(BattleRules.from_data(), Data.skills(), _enemies, Data.items())
	s.rng.seed = seed_value
	var slots: Dictionary = {}
	for h: Dictionary in Data.formation()["heroes"]:
		slots[str(h["default"])] = str(h["slot"])
	for id: String in Data.hero_ids():
		if party.has(id):
			s.add_hero(id, str(slots[id]), Data.hero(id).get("stats", {}), party[id])
	var es: Dictionary = World2Rules.formation_slots(form)
	for slot: String in es:
		s.add_enemy(slot, str(es[slot]))
	s.start()
	return s


## Lowest-HP valid target for a hero skill.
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


## A plain player: free Cut Free first; Malachai heals the party under half HP, cleanses the
## Dirge, then throws Holy Water; the others spend their resource on their big skill.
func _hero_turn(s: BattleState, a: Combatant, st: Dictionary) -> void:
	var cf: Dictionary = s.cut_free_skill(a)
	if not cf.is_empty() and bool(cf["free"]):
		var t: Combatant = s.valid_targets(a, cf)[0]
		s.perform(a, BattleState.CUT_FREE, [t.id])
		st["cut_free"] += 1
		if not s.outcome.is_empty():
			return
	match a.def_id:
		"malachai":
			var low: int = 0
			var cursed: Combatant = null
			for h: Combatant in s.heroes(true):
				if h.hp_ratio() < 0.5:
					low += 1
				if h.has_status("dirge"):
					cursed = h
			if low >= 1 and _try(s, a, "sanctuary"):
				return
			if cursed != null and _try(s, a, "absolution", cursed):
				return
			if _try(s, a, "smite") or _try(s, a, "prayer"):
				return
		"aldric":
			if _try(s, a, "oath_strike"):
				return
		"elira":
			if s.enemies(true).size() >= 2 and _try(s, a, "volley"):
				return
		"garron":
			if _try(s, a, "reach_thrust"):
				return
	if not _try(s, a, "attack"):
		_try(s, a, "guard")


func _run(party: Dictionary, form: Array, seed_value: int, st: Dictionary) -> void:
	var s := _battle(party, form, seed_value)
	var max_total: int = 0
	for h: Combatant in s.heroes():
		max_total += h.max_hp
	var turns: int = 0
	while s.outcome.is_empty() and turns < MAX_TURNS:
		var t: Dictionary = s.next_turn()
		if t.is_empty():
			break
		if bool(t["skip"]):
			continue
		var a: Combatant = t["actor"]
		turns += 1
		var ev: Array[Dictionary] = []
		if s.is_auto(a):
			var d: Dictionary = s.decide(a)
			ev = s.perform(a, str(d["skill"]), d["targets"])
		else:
			_hero_turn(s, a, st)
		for e: Dictionary in ev:
			var k: String = str(e.get("status", ""))
			if not st["holds"].has(k):
				continue
			if e["t"] == "status_on":
				st["holds"][k][0] += 1
			elif e["t"] == "miss":
				st["holds"][k][1] += 1
	st["n"] += 1
	st["turns"] += turns
	if s.outcome == "win":
		st["wins"] += 1
		var left: int = 0
		for h: Combatant in s.heroes():
			left += h.hp
		st["hp_left"] += float(left) / max_total
		for h: Combatant in s.heroes():
			if not h.alive():
				st["downs"] += 1


func test_simulate() -> void:
	_enemies = _scaled()
	if not OS.get_environment("SIM_LEVEL").is_empty():
		LEVEL = int(OS.get_environment("SIM_LEVEL"))
	if not OS.get_environment("SIM_N").is_empty():
		N = int(OS.get_environment("SIM_N"))
	var party: Dictionary = _party()
	var enc: Dictionary = WorldScene.shared()["data"]["encounters"]
	var w: Dictionary = enc["water"] if OS.get_environment("SIM_LAND").is_empty() else enc
	var levels: Array = []
	for id: String in party:
		levels.append("%s L%d %dHP" % [id, int(party[id]["level"]), Progression.from_data().max_hp(id, int(party[id]["level"]))])
	print("PARTY ", levels)
	var probe := _battle(party, ["drowned_fisherman", "drowned"], 1)
	for c: Combatant in probe.combatants:
		print("STAT %s hp %d atk %d def %d spd %.0f" % [c.id, c.max_hp, c.attack, c.defense, c.speed])
	var dangers: PackedStringArray = OS.get_environment("SIM_DANGERS").split(",", false) if not OS.get_environment("SIM_DANGERS").is_empty() else PackedStringArray(["2", "3"])
	for dg: String in dangers:
		var all_w: int = 0
		var all_n: int = 0
		for form: Array in w["pools"][dg]:
			var st: Dictionary = {"n": 0, "wins": 0, "turns": 0, "hp_left": 0.0, "downs": 0, "cut_free": 0,
				"holds": {"grasped": [0, 0], "ensnared": [0, 0], "dirge": [0, 0]}}
			for i: int in N:
				_run(party, form, 1000 + i, st)
			all_w += st["wins"]
			all_n += st["n"]
			var hs: PackedStringArray = []
			for k: String in st["holds"]:
				var h: Array = st["holds"][k]
				if h[0] + h[1] > 0:
					hs.append("%s %d/%d (%.0f%%)" % [k, h[0], h[0] + h[1], 100.0 * h[0] / (h[0] + h[1])])
			print("SIM d%s %-52s win %5.1f%%  turns %5.1f  hpLeft %4.0f%%  downs/win %.2f  cutFree %d  %s" % [
				dg, str(form), 100.0 * st["wins"] / st["n"], float(st["turns"]) / st["n"],
				100.0 * st["hp_left"] / maxi(1, st["wins"]), float(st["downs"]) / maxi(1, st["wins"]),
				st["cut_free"], ", ".join(hs)])
		print("SIM d%s ALL win %.1f%%" % [dg, 100.0 * all_w / all_n])
	assert_true(true)
