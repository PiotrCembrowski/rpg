extends GutTest
## Balance check for the bandits and hooligans (humans prompt §1), not part of the suite (no
## test_ prefix). Run:
##   godot --headless --path . -s addons/gut/gut_cmdln.gd -gtest=res://tests/tools/sim_humans.gd -gexit
## Full-HP party, no items used, sim_thief's plain player policy, plus: Elira pins an enemy that
## winds up; Aldric gives Lord's Command once two townsmen are at or below half HP (or the last
## one is). Targets (win = the party is not defeated):
##   level 3, a danger-2 bandit group: 85–95%;  level 3, three hooligans: ~98%;
##   level 4, a danger-3 bandit group: 65–85%.
## Groups are drawn from world2.json encounters.bandits.pools, the gangs from town_hooligans.json.
## SIM_N (battles per row, default 400); SIM_SCALE as in sim_thief ("bandit.hp=1.2,
## bandit_crossbow.aimed_shot.power=0.8").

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


func _battle(party: Dictionary, form: Array, seed_value: int) -> BattleState:
	var s := BattleState.new(BattleRules.from_data(), Data.skills(), _enemies, Data.items())
	s.rng.seed = seed_value
	var slots: Dictionary = {}
	for h: Dictionary in Data.formation()["heroes"]:
		slots[str(h["default"])] = str(h["slot"])
	for id: String in Data.hero_ids():
		if party.has(id):
			s.add_hero(id, str(slots[id]), Data.hero(id).get("stats", {}), party[id])
	var es: Dictionary = World2Rules.formation_slots(form, _enemies)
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


func _hero_turn(s: BattleState, a: Combatant, st: Dictionary) -> void:
	match a.def_id:
		"malachai":
			var low: int = 0
			for h: Combatant in s.heroes(true):
				if h.hp_ratio() < 0.5:
					low += 1
			if low >= 1 and _try(s, a, "sanctuary"):
				return
			for h: Combatant in s.heroes(true):
				if h.has_status("bleeding") and _try(s, a, "absolution", h):
					return
			if _try(s, a, "prayer"):
				return
		"aldric":
			var beaten: int = 0
			var towns: int = 0
			for e: Combatant in s.enemies(true):
				if e.has_tag("townsfolk"):
					towns += 1
					if e.hp_ratio() <= 0.5:
						beaten += 1
			if beaten >= mini(2, towns) and beaten > 0 and _try(s, a, BattleState.LORDS_COMMAND):
				st["commands"] += 1
				return
			if _try(s, a, "oath_strike"):
				return
		"elira":
			for e: Combatant in s.enemies(true):
				if e.has_status("winding") and _try(s, a, "pinning_shot", e):
					st["pins"] += 1
					return
			if s.enemies(true).size() >= 2 and _try(s, a, "volley"):
				return
		"garron":
			if _try(s, a, "reach_thrust"):
				return
	if not _try(s, a, "attack"):
		_try(s, a, "guard")


func _run(party: Dictionary, form: Array, seed_value: int, st: Dictionary) -> void:
	var s := _battle(party, form, seed_value)
	var hero_turns: int = 0
	var turns: int = 0
	var party_size: int = s.heroes(true).size()
	while s.outcome.is_empty() and turns < MAX_TURNS:
		var t: Dictionary = s.next_turn()
		if t.is_empty():
			break
		for e: Dictionary in t["events"]:
			if e.get("t") == "ran_off":
				st["ran"] += 1
		if bool(t["skip"]):
			continue
		var a: Combatant = t["actor"]
		turns += 1
		if s.is_auto(a):
			var d: Dictionary = s.decide(a)
			for e: Dictionary in s.perform(a, str(d["skill"]), d["targets"]):
				match str(e.get("t", "")):
					"windup":
						st["windups"] += 1
					"stumble":
						st["stumbles"] += 1
					"guard_broken":
						st["guard_breaks"] += 1
					"gang_up":
						st["gang_ups"] += 1
		else:
			hero_turns += 1
			_hero_turn(s, a, st)
	st["n"] += 1
	st["rounds"] += float(hero_turns) / party_size
	if s.outcome != "lose" and turns < MAX_TURNS:
		st["wins"] += 1
	for e: Combatant in s.enemies():
		if e.left == "sent_home":
			st["sent_home"] += 1
	var left: int = 0
	var max_total: int = 0
	var down: int = 0
	for h: Combatant in s.heroes():
		left += h.hp
		max_total += h.max_hp
		if not h.alive():
			down += 1
	st["hp_left"] += float(left) / max_total
	st["down"] += down


func _row(label: String, level: int, forms: Array) -> void:
	var party: Dictionary = _party(level)
	var st: Dictionary = {"n": 0, "wins": 0, "rounds": 0.0, "hp_left": 0.0, "down": 0, "windups": 0, "pins": 0,
		"stumbles": 0, "guard_breaks": 0, "gang_ups": 0, "ran": 0, "commands": 0, "sent_home": 0}
	for i: int in N:
		_run(party, forms[i % forms.size()], 9000 + i, st)
	var n: float = float(st["n"])
	print("SIM L%d %-26s win %5.1f%%  rounds %4.1f  hpLeft %3.0f%%  heroesDown %.2f  windups %.2f  pins %.2f  stumbles %.2f  gangUps %.2f  ran %.2f  commands %.2f  sentHome %.2f" % [
		level, label, 100.0 * st["wins"] / n, st["rounds"] / n, 100.0 * st["hp_left"] / n, st["down"] / n,
		st["windups"] / n, st["pins"] / n, st["stumbles"] / n, st["gang_ups"] / n, st["ran"] / n,
		st["commands"] / n, st["sent_home"] / n])


func test_simulate() -> void:
	_enemies = _scaled()
	if not OS.get_environment("SIM_N").is_empty():
		N = int(OS.get_environment("SIM_N"))
	for id: String in ["bandit", "bandit_crossbow", "hooligan", "brawler"]:
		var e: Dictionary = _enemies[id]
		print("%-16s hp %d atk %d def %d spd %d xp %d" % [id, int(e["hp"]), int(e["attack"]), int(e["defense"]), int(e["speed"]), int(e["xp"])])
	var pools: Dictionary = HumanRules.bandits(Data.doc("world2"))["pools"]
	var g: Dictionary = HumanRules.town_cfg()["gangByNight"]
	for level: int in [2, 3, 4]:
		for dg: String in ["1", "2", "3"]:
			_row("bandits danger %s" % dg, level, pools[dg])
		_row("hooligans ×2 (night 2)", level, [g["2"]])
		_row("hooligans ×3", level, [["hooligan", "hooligan", "hooligan"]])
		_row("2 hooligans + brawler", level, [g["3"]])
	assert_true(true)
