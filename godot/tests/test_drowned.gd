extends GutTest
## The Drowned (drowned prompt §1–2): their data, grasped and ensnared (fixed chances, turn
## delays, how they end), Cut Free, Gaff Hook's pull, the row attacks, Drowning Dirge on the
## Faith formula, and the AI's preferences.

const GROUP: Dictionary = {"E_front_1": "drowned", "E_front_2": "drowned", "E_back_1": "drowned_fisherman"}

var r: BattleRules


func before_each() -> void:
	GameState.reset()
	r = BattleRules.from_data()


func after_each() -> void:
	GameState.reset()


func _battle(seed_value: int = 3) -> BattleState:
	var s := BattleState.from_game(GROUP, seed_value)
	s.fixed_variance = 1.0
	s.crits = false
	return s


func _first(ev: Array[Dictionary], t: String) -> Dictionary:
	for e: Dictionary in ev:
		if e.get("t", "") == t:
			return e
	return {}


func _pct(status: String) -> float:
	return float(r.balance["statuses"][status]["delayPct"]) / 100.0


# --- data ------------------------------------------------------------------------------

func test_drowned_data() -> void:
	var en: Dictionary = Data.enemies()
	for id: String in ["drowned", "drowned_fisherman"]:
		assert_true(en.has(id), id)
		assert_true(bool(en[id]["unholy"]), "%s is unholy" % id)
		assert_has(en[id]["weak"], "holy")
		assert_has(en[id]["resist"], "pierce")
	assert_has(en["drowned"]["weak"], "blunt")
	assert_eq(BattleData.validate_docs(Data), PackedStringArray())
	assert_true(Data.battle_sprites()["sprites"].has("drowned_fisherman"))


func test_pierce_is_resisted_and_blunt_is_weak_on_the_drowned() -> void:
	var s := _battle()
	var d: Combatant = s.get_c("E_front_1")
	assert_eq(BattleRules.affinity("pierce", d.weak, d.resist), "resist")
	assert_eq(BattleRules.affinity("blunt", d.weak, d.resist), "weak")
	assert_eq(BattleRules.affinity("holy", d.weak, d.resist), "weak")


# --- grasped -------------------------------------------------------------------------------

func test_grasp_delays_the_next_turn_whatever_the_faith() -> void:
	var s := _battle()
	var al: Combatant = s.get_c("aldric")
	al.faith_base = 40  # Faith does not resist a physical hold
	var t0: float = al.timer
	s.fixed_roll = 0.59  # chance 0.6
	var ev: Array[Dictionary] = s.perform(s.get_c("E_front_1"), "clutching_grasp", ["aldric"])
	assert_true(al.has_status("grasped"))
	assert_almost_eq(al.timer - t0, r.delay(al.speed) * _pct("grasped"), 1e-4, "next turn later by delayPct of a turn")
	assert_false(_first(ev, "delayed").is_empty())
	# A miss at 0.61.
	var gar: Combatant = s.get_c("garron")
	s.fixed_roll = 0.61
	s.perform(s.get_c("E_front_2"), "clutching_grasp", ["garron"])
	assert_false(gar.has_status("grasped"))


func test_grasp_ends_after_the_heros_next_turn() -> void:
	var s := _battle()
	var al: Combatant = s.get_c("aldric")
	s.fixed_roll = 0.0
	s.perform(s.get_c("E_front_1"), "clutching_grasp", ["aldric"])
	var t_held: float = al.timer
	s.perform(s.get_c("E_front_2"), "clutching_grasp", ["aldric"])
	assert_almost_eq(al.timer, t_held, 1e-4, "a second grasp adds no more delay")
	s.pass_turn(al)
	assert_false(al.has_status("grasped"), "off after his turn")


func test_grasp_lets_go_when_its_drowned_dies() -> void:
	var s := _battle()
	var al: Combatant = s.get_c("aldric")
	var t0: float = al.timer
	s.fixed_roll = 0.0
	s.perform(s.get_c("E_front_1"), "clutching_grasp", ["aldric"])
	var ev: Array[Dictionary] = []
	s._apply_damage(s.get_c("E_front_1"), 9999, "normal", false, "garron", ev)
	assert_false(al.has_status("grasped"))
	assert_almost_eq(al.timer, t0, 1e-4, "the delay comes back")
	# A grasp by another Drowned is not released by this death.
	s.perform(s.get_c("E_front_2"), "clutching_grasp", ["aldric"])
	assert_true(al.has_status("grasped"))


# --- ensnared and Cut Free -----------------------------------------------------------------------

func test_net_hits_one_row_and_delays_by_40_pct() -> void:
	var s := _battle()
	var al: Combatant = s.get_c("aldric")
	var ga: Combatant = s.get_c("garron")
	var t_al: float = al.timer
	s.fixed_roll = 0.44  # chance 0.45 per hero
	var ev: Array[Dictionary] = s.perform(s.get_c("E_back_1"), "haul_the_net", ["garron"])
	assert_true(al.has_status("ensnared") and ga.has_status("ensnared"), "the front row is netted")
	assert_false(s.get_c("elira").has_status("ensnared") or s.get_c("malachai").has_status("ensnared"))
	assert_almost_eq(al.timer - t_al, r.delay(al.speed) * _pct("ensnared"), 1e-4)
	var hit: int = 0
	for e: Dictionary in ev:
		if e["t"] == "damage":
			hit += 1
	assert_eq(hit, 2, "0.4× blunt to both")
	s.pass_turn(al)
	assert_false(al.has_status("ensnared"), "off after his turn")


func test_ensnared_hero_cannot_guard_an_ally() -> void:
	var s := _battle()
	var ga: Combatant = s.get_c("garron")
	var brace: Dictionary = s.hero_skill(ga, "brace")
	if brace.is_empty():
		pending("Garron has no Brace at this level")
		return
	ga.res = 9
	assert_true(s.can_use(ga, brace)["ok"])
	s.fixed_roll = 0.0
	s.perform(s.get_c("E_back_1"), "haul_the_net", ["garron"])
	assert_eq(s.can_use(ga, brace)["reason"], "ensnared")


func test_cut_free_is_free_once_for_elira_and_garron() -> void:
	var s := _battle()
	var al: Combatant = s.get_c("aldric")
	var el: Combatant = s.get_c("elira")
	assert_true(s.cut_free_skill(el).is_empty(), "no Cut Free while nobody is netted")
	var t0: float = al.timer
	s.fixed_roll = 0.0
	s.perform(s.get_c("E_back_1"), "haul_the_net", ["aldric"])
	var cf: Dictionary = s.cut_free_skill(el)
	assert_true(bool(cf["free"]))
	assert_eq(s.valid_targets(el, cf), [al, s.get_c("garron")] as Array[Combatant])
	var el_timer: float = el.timer
	var ev: Array[Dictionary] = s.perform(el, "cut_free", ["aldric"])
	assert_false(al.has_status("ensnared"))
	assert_almost_eq(al.timer, t0, 1e-4, "his turn comes back")
	assert_false(_first(ev, "free_action").is_empty())
	assert_eq(el.timer, el_timer, "the free action does not end her turn")
	# The second time costs her the turn.
	assert_false(bool(s.cut_free_skill(el)["free"]))
	s.perform(el, "cut_free", ["garron"])
	assert_false(s.get_c("garron").has_status("ensnared"))
	assert_almost_eq(el.timer, r.delay(el.speed), 1e-4, "a normal action this time")


func test_cut_free_costs_malachai_his_turn() -> void:
	var s := _battle()
	var ma: Combatant = s.get_c("malachai")
	s.fixed_roll = 0.0
	s.perform(s.get_c("E_back_1"), "haul_the_net", ["aldric"])
	assert_false(bool(s.cut_free_skill(ma)["free"]))
	var ev: Array[Dictionary] = s.perform(ma, "cut_free", ["aldric"])
	assert_true(_first(ev, "free_action").is_empty())
	assert_almost_eq(ma.timer, r.delay(ma.speed), 1e-4)
	assert_true(s.perform(ma, "cut_free", ["aldric"]).is_empty(), "nobody left to cut free: refused")


# --- Gaff Hook, River Retch ----------------------------------------------------------------------

func test_gaff_hook_pulls_a_back_row_hero_forward() -> void:
	var s := _battle()
	var el: Combatant = s.get_c("elira")
	var al: Combatant = s.get_c("aldric")
	assert_eq([el.slot, al.slot], ["H_back_1", "H_front_1"])
	var hp: int = al.hp
	var ev: Array[Dictionary] = s.perform(s.get_c("E_back_1"), "gaff_hook", ["elira"])
	assert_eq([el.slot, al.slot], ["H_front_1", "H_back_1"], "swapped in slot 1")
	assert_eq(al.hp, hp, "the swap does no damage")
	assert_eq(_first(ev, "swap")["to"], "H_front_1")
	# A front-row hero is hooked where they stand.
	s.perform(s.get_c("E_back_1"), "gaff_hook", ["garron"])
	assert_eq(s.get_c("garron").slot, "H_front_2")


func test_river_retch_hits_the_front_row() -> void:
	var s := _battle()
	var ev: Array[Dictionary] = s.perform(s.get_c("E_front_1"), "river_retch", [])
	var hit: Array[String] = []
	for e: Dictionary in ev:
		if e["t"] == "damage":
			hit.append(str(e["target"]))
	hit.sort()
	assert_eq(hit, ["aldric", "garron"] as Array[String])


# --- Drowning Dirge ---------------------------------------------------------------------------------

func test_dirge_uses_the_faith_formula() -> void:
	var s := _battle()
	var chances: Dictionary = {}
	for h: Combatant in s.heroes(true):
		chances[h.id] = r.status_land_chance(s.current_faith(h), 5.0)
	var lo: float = 1.0
	var hi: float = 0.0
	for k: String in chances:
		lo = minf(lo, chances[k])
		hi = maxf(hi, chances[k])
	assert_lt(lo, hi, "the party's Faith differs (else this test proves less)")
	s.fixed_roll = (lo + hi) / 2.0
	s.perform(s.get_c("E_back_1"), "drowning_dirge", [])
	for h: Combatant in s.heroes(true):
		var failed: bool = s.fixed_roll < float(chances[h.id])
		assert_eq(h.battle_corruption, 4 if failed else 0, "%s: corruption only on a failed resist" % h.id)
		assert_eq(h.has_status("dirge"), failed)


func test_absolution_lifts_the_dirge() -> void:
	var s := _battle()
	s.fixed_roll = 0.0
	s.perform(s.get_c("E_back_1"), "drowning_dirge", [])
	var al: Combatant = s.get_c("aldric")
	assert_eq(al.battle_corruption, 4)
	var ma: Combatant = s.get_c("malachai")
	ma.res = 9
	var ab: Dictionary = s.hero_skill(ma, "absolution")
	if ab.is_empty():
		pending("Malachai has no Absolution at this level")
		return
	s.perform(ma, "absolution", ["aldric"])
	assert_eq(al.battle_corruption, 0)
	assert_false(al.has_status("dirge"))


# --- AI --------------------------------------------------------------------------------------------

func test_drowned_swarm_the_lowest_hp_pct() -> void:
	var s := _battle(11)
	var ga: Combatant = s.get_c("garron")
	ga.hp = int(ga.max_hp * 0.2)
	var grasps: int = 0
	for i: int in 200:
		var cmd: Dictionary = s.decide(s.get_c("E_front_1"))
		if cmd["skill"] == "clutching_grasp":
			grasps += 1
			assert_eq(cmd["targets"], ["garron"])
	assert_gt(grasps, 100, "weight 3 of 4")


func test_fisherman_hooks_the_back_row_and_never_sings_twice() -> void:
	var s := _battle(5)
	var f: Combatant = s.get_c("E_back_1")
	var last: String = ""
	var dirges: int = 0
	for i: int in 600:
		var cmd: Dictionary = s.decide(f)
		var sk: String = cmd["skill"]
		if sk == "gaff_hook":
			assert_false(s.is_front(s.get_c(str(cmd["targets"][0]))), "gaff on a back-row hero")
		if sk == "drowning_dirge":
			dirges += 1
			assert_ne(last, "drowning_dirge", "no Dirge twice in a row")
		last = sk
		f.last_action = sk
	assert_gt(dirges, 30)
