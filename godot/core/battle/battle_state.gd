class_name BattleState
extends RefCounted
## A battle in progress (section 12.1): combatants, the CTB timeline, skills, statuses
## and the outcome. Pure logic: no nodes. Every action returns a list of events
## (Dictionaries with a "t" type) that the presentation plays back.
##
## Events: use, damage, heal, miss, no_effect, res, status_on, status_off, redirect,
## spared, faith_lost, faith_return, interrupted, windup, death, revive, flee_fail,
## fled, outcome, corruption, delayed, swap, free_action; the Thief's steal, recovered,
## flee_windup, escaped, beg, mercy_spared; the bandits' and hooligans' guard_broken, reload,
## stumble, gang_up, ran_off, command, sent_home, stands_firm.

signal enemy_defeated(enemy: Combatant)

const WOODS = preload("res://wilderness/balance.tres")

const IMPLEMENTED_STATUSES: Array[String] = [
	"guard", "braced", "bracing", "sacrament", "burning", "winding", "dominated", "divine_protection",
	"poison", "holy_water", "grasped", "ensnared", "dirge", "dazzled", "fleeing",
	"shaken", "bleeding", "aimed", "another_round",
]
## Physical statuses with a fixed chance and a turn delay (balance.json statuses); they come
## off at the end of the victim's next turn.
const DELAY_STATUSES: Array[String] = ["grasped", "ensnared", "dazzled", "shaken"]
## Physical statuses that hurt at the end of the victim's own turn (balance.json dotPctMaxHp,
## turns): bleeding.
const END_DOT_STATUSES: Array[String] = ["bleeding"]
## Aldric's order to his own townsmen (skills.json lords_command).
const LORDS_COMMAND: String = "lords_command"
## Outcome when the field empties because the last townsman ran or was sent home.
const OUTCOME_SCATTERED: String = "scattered"
## The hero command that removes ensnared from an ally.
const CUT_FREE: String = "cut_free"
## The Thief's own commands, chosen by the AI before any enemies.json action (enemies.json
## "flee" and "mercy" blocks): Smoke and Run (the wind-up, then the escape) and begging.
const SMOKE_AND_RUN: String = "smoke_and_run"
const BEG: String = "beg"
## Reasons a hero skill does nothing to an enemy (can_use, the command menu, no_effect).
const REASON_LIVING: String = "living"
const REASON_NOT_POSSESSED: String = "not_possessed"
## Statuses in faith_system.md §5 that have data hooks but no rules yet.
## TODO(design): curse_of_decay (−30% Defense, 3 turns), nightmare (random targets, 2 turns),
## blood_ritual (3-turn channel), corruption gain from enemy spells, possession.
const STUB_STATUSES: Array[String] = ["curse_of_decay", "nightmare", "blood_ritual", "possession"]
## TODO(design): Burning damage per turn is not in the design; 8% of max HP.
const BURN_PCT: float = 0.08
## TODO(design): Poison is in faith_system.md (Absolution lifts it) but has no numbers, and no
## enemy inflicts it yet. Like Burning: 6% of max HP at the start of each of the victim's
## turns, for the `turns` its inflicting action gives (2 by default). It ends with the battle.
const POISON_PCT: float = 0.06
## Statuses that hurt at the start of the victim's turn, with their default share of max HP.
const DOT_STATUSES: Dictionary = {"burning": BURN_PCT, "poison": POISON_PCT}
## Timed statuses that count down at the end of the holder's own turn (pass_turn).
## Holy Water is not here: it has no turn counter and lasts until end_battle().
const END_OF_TURN_STATUSES: Array[String] = ["divine_protection", "dominated"]

var rules: BattleRules
## Levelling: hero stats by level and skills with milestone rewards (balance.json).
var progression: Progression
var skills_doc: Dictionary
var enemies_doc: Dictionary
var items_doc: Dictionary
## Consumables: items.json identity merged with balance.json numbers.
var item_book: ItemBook
var combatants: Array[Combatant] = []
var rng := RandomNumberGenerator.new()
var active: Combatant = null
var turn_count: int = 0
var outcome: String = ""          # "" | "win" | "lose" | "fled" | "escaped" (the last enemy ran) | "scattered"
var xp_total: int = 0
var no_flee: bool = false
var inventory: Dictionary = {}
var unlocked: Array = []
## The enemy (id) waiting for the hero's mercy choice after it begged, or "". The battle
## scene asks the player and calls resolve_mercy(); nothing else acts until it does.
var pending_mercy: String = ""
## How the last enemy left the field ("died", "escaped", "spared", "ran", "sent_home"): an
## escape that empties the field ends the battle as "escaped"; a run or Lord's Command that
## empties it, as "scattered".
var _last_gone: String = ""
## Enemy hits on heroes, in order: {by, target, turn} (Gang Up looks back over these).
var hits_log: Array[Dictionary] = []
## Debug (F1): the next action of an enemy with Stagger stumbles.
var force_stagger: bool = false

## Test hooks: a fixed variance (−1 = roll), crits on or off, a fixed 0..1 roll for
## chances (−1 = roll).
var fixed_variance: float = -1.0
var crits: bool = true
var fixed_roll: float = -1.0


func _init(r: BattleRules = null, skills: Dictionary = {}, enemies: Dictionary = {}, items: Dictionary = {}) -> void:
	rules = r if r != null else BattleRules.new()
	skills_doc = skills
	enemies_doc = enemies
	items_doc = items
	var heroes_doc: Dictionary = Data.doc("heroes") if Engine.get_main_loop() != null else {}
	progression = Progression.new(rules.balance, heroes_doc, skills, rules.faith)
	item_book = ItemBook.new(items, rules.balance)


## A battle against encounters.json slots (slot -> enemy id) with the party in GameState.
static func from_game(enemy_slots: Dictionary, seed_value: int = -1, ambush: bool = false, overrides: Dictionary = {}) -> BattleState:
	var s := BattleState.new(BattleRules.from_data(), Data.skills(), Data.enemies(), Data.items())
	if seed_value >= 0:
		s.rng.seed = seed_value
	else:
		s.rng.randomize()
	var slots: Dictionary = {}
	for h: Dictionary in Data.formation().get("heroes", []):
		slots[str(h.get("default", ""))] = str(h["slot"])
	for id: String in Data.hero_ids():
		if GameState.party.has(id):
			s.add_hero(id, str(slots.get(id, "")), Data.hero(id).get("stats", {}), GameState.party[id])
	for e: Dictionary in Data.formation().get("enemies", []):
		var slot: String = str(e["slot"])
		if enemy_slots.has(slot):
			var kind := str(enemy_slots[slot])
			var definition: Dictionary = s.enemies_doc.get(kind,{})
			s.add_enemy(slot,kind,definition.merged(overrides.get(kind,{}),true))
	s.inventory = GameState.inventory.duplicate()
	s.start(ambush)
	return s


## Every party hero and the pack, with no enemies and no timeline: the Party screen's
## numbers and consumables used outside battle (use_outside).
static func for_party(party: Dictionary, inv: Dictionary = {}) -> BattleState:
	var s := BattleState.new(BattleRules.from_data(), Data.skills(), Data.enemies(), Data.items())
	for id: String in party:
		s.add_hero(id, "", Data.hero(id).get("stats", {}), party[id])
	s.inventory = inv.duplicate()
	return s


# --- setup -------------------------------------------------------------------------

## A hero from its ratings and its party entry. HP, Attack and Defense are derived from
## the ratings and the entry's level (Progression); equipment is added after, once.
func add_hero(hero_id: String, slot: String, ratings: Dictionary, entry: Dictionary = {}) -> Combatant:
	var level: int = int(entry.get("level", progression.start_level()))
	var st: Dictionary = progression.base_stats(hero_id, level, ratings)
	var c := Combatant.new()
	c.id = hero_id
	c.def_id = hero_id
	c.side = "hero"
	c.slot = slot
	c.name = hero_id.capitalize()
	if Engine.get_main_loop() != null and Data.hero(hero_id).has("name"):
		c.name = str(Data.hero(hero_id)["name"]).replace("Father ", "")
	c.max_hp = st["hp"]
	var hp: int = int(entry.get("hp", -1))
	c.hp = c.max_hp if hp < 0 else clampi(hp, 0, c.max_hp)
	c.attack = st["attack"]
	c.defense = st["defense"]
	c.speed = st["speed"]
	c.faith_base = int(entry.get("faith_base", st["faith"]))
	c.level = level
	var granted: Array = entry.get("milestones_granted", [])
	c.kinship_cap = int(entry.get("kinship_cap", 0))
	var kin: Dictionary = rules.passive(hero_id, "kinship")
	var kin_bonus: int = progression.passive_cap_bonus(hero_id, "kinship", granted)
	if kin_bonus != 0:
		# A milestone raises the cap; Kinship's capMax (faith.json) stays the ceiling.
		c.kinship_cap = mini(c.kinship_cap + kin_bonus, int(kin.get("capMax", c.kinship_cap + kin_bonus)))
	c.corruption = int(entry.get("corruption", 0))
	c.skills = progression.skills_for(hero_id, granted)
	for u: Variant in entry.get("unlocked", []):
		unlocked.append(str(u))
	_apply_equipment(c, entry.get("equipment", []))
	var rd: Dictionary = rules.resource_def(hero_id)
	c.res_id = str(rd.get("id", ""))
	c.res_max = int(rd.get("max", 0))
	c.res = mini(c.res_max, int(rd.get("start", 0)) + c.res_start_bonus)
	c.order = combatants.size()
	combatants.append(c)
	return c


func add_enemy(slot: String, enemy_id: String, def: Dictionary = {}) -> Combatant:
	var d: Dictionary = def if not def.is_empty() else enemies_doc.get(enemy_id, {})
	if d.is_empty():
		push_error("BattleState: enemies.json has no '%s'" % enemy_id)
	var c := Combatant.new()
	c.id = slot
	c.def_id = enemy_id
	c.side = "enemy"
	c.slot = slot
	c.name = str(d.get("name", enemy_id.capitalize()))
	c.max_hp = int(d.get("hp", 1))
	c.hp = c.max_hp
	c.attack = int(d.get("attack", 0))
	c.defense = int(d.get("defense", 0))
	c.woodland = d.get("woodland",false)
	c.speed = float(d.get("speed", 1))
	c.faith_base = int(d.get("faith", 0))
	c.unholy = bool(d.get("unholy", false))
	c.tags = d.get("tags", [])
	c.flee = d.get("flee", {})
	c.mercy = d.get("mercy", {})
	c.weak = d.get("weak", [])
	c.resist = d.get("resist", [])
	c.xp = int(d.get("xp", 0))
	c.actions = d.get("actions", [])
	c.ai = d.get("ai", {})
	c.prefers_row = str(d.get("prefersRow", ""))
	for p: Variant in d.get("passives", []):
		if p is Dictionary:
			c.passives[str(p.get("id", ""))] = p
	c.order = 100 + combatants.size()
	combatants.append(c)
	return c


func _apply_equipment(c: Combatant, equipment: Array) -> void:
	for group: String in ["relics", "forbidden"]:
		for it: Dictionary in items_doc.get(group, []):
			if not equipment.has(it.get("id", "")):
				continue
			c.relic_faith += int(it.get("faith", 0)) + int(it.get("faithWhileWorn", 0))
			c.defense += int(it.get("defense", 0))
			c.attack += 4 * int(it.get("strength", 0))
			for im: Variant in it.get("immune", []):
				c.immune.append(str(im))
			c.res_start_bonus += int(it.get("startDevotion", 0))


## Sets every timer to one full delay. Call once all combatants are in. An ambush (the party
## caught the Thief unseen) brings every hero's first turn ahead of every enemy's: the hero
## timers are scaled down, in their own order, below the soonest enemy timer.
func start(ambush: bool = false) -> void:
	for c: Combatant in combatants:
		c.timer = rules.delay(c.speed)
		if c.woodland:
			_space_bandit(c)
	if not ambush:
		return
	var soonest: float = INF
	var latest: float = 0.0
	for c: Combatant in living():
		if c.is_hero():
			latest = maxf(latest, c.timer)
		else:
			soonest = minf(soonest, c.timer)
	if latest <= 0.0 or soonest == INF:
		return
	var k: float = minf(1.0, 0.5 * soonest / latest)
	for c: Combatant in heroes(true):
		c.timer *= k


# --- queries ---------------------------------------------------------------------------

func get_c(id: String) -> Combatant:
	for c: Combatant in combatants:
		if c.id == id:
			return c
	return null


func heroes(alive_only: bool = false) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for c: Combatant in combatants:
		if c.is_hero() and (c.alive() or not alive_only):
			out.append(c)
	return out


func enemies(alive_only: bool = false) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for c: Combatant in combatants:
		if not c.is_hero() and (c.alive() or not alive_only):
			out.append(c)
	return out


func living() -> Array[Combatant]:
	var out: Array[Combatant] = []
	for c: Combatant in combatants:
		if c.alive():
			out.append(c)
	return out


## Current (effective) Faith: base + relics + passives (Oathbound, Kinship) + buffs (Divine
## Protection, Holy Water) − Corruption band − Faith drained, never below 0. The base itself
## (faith_base) is never changed by a buff.
func current_faith(c: Combatant) -> int:
	var f: int = 0
	for p: Dictionary in faith_parts(c):
		f += int(p["amount"])
	return maxi(0, f)


## The terms of current_faith, in the order they apply: [{source, amount}]. Sources:
## "base", "relics", "oathbound", "kinship", "divine_protection", "holy_water", "corruption",
## "drained".
## Zero terms other than the base are left out. The Party screen lists these.
func faith_parts(c: Combatant) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"source": "base", "amount": c.faith_base}]
	var add := func(source: String, n: int) -> void:
		if n != 0:
			out.append({"source": source, "amount": n})
	add.call("relics", c.relic_faith)
	if c.is_hero():
		if _oathbound(c):
			add.call("oathbound", int(rules.passive("aldric", "oathbound").get("faithBonus", 0)))
		var kin: Dictionary = rules.passive(c.def_id, "kinship")
		if not kin.is_empty():
			var standing: int = 0
			for h: Combatant in heroes(true):
				if h != c:
					standing += 1
			add.call("kinship", mini(c.kinship_cap, standing * int(kin.get("faithPerStandingAlly", 1))))
		if c.has_status("divine_protection"):
			add.call("divine_protection", int(c.statuses["divine_protection"].get("amount", 0)))
		if c.has_status(ItemBook.HOLY_STATUS):
			add.call("holy_water", int(c.statuses[ItemBook.HOLY_STATUS].get("faith", 0)))
		add.call("corruption", -rules.corruption_faith_penalty(c.corruption + c.battle_corruption))
		add.call("drained", -c.drained_total())
	return out


## The temporary resistance bonus on top of Faith resistance (Holy Water), 0 without one.
func magic_resist_bonus(c: Combatant) -> float:
	if c.has_status(ItemBook.HOLY_STATUS):
		return float(c.statuses[ItemBook.HOLY_STATUS].get("magic_resist", 0.0))
	return 0.0


## Final magic resistance: clamp(Faith resistance of the effective Faith + Holy Water bonus, 0, 1).
## Physical hits never use it; curses and statuses use status_land_chance on effective Faith.
func magic_resist_of(c: Combatant) -> float:
	return rules.magic_resist(current_faith(c), magic_resist_bonus(c))


func _oathbound(c: Combatant) -> bool:
	var p: Dictionary = rules.passive(c.def_id, "oathbound")
	# TODO(design): arc A raises the threshold to 0.4 (faith.json arcs.aldric.A); not wired yet.
	return not p.is_empty() and c.alive() and c.hp_ratio() < float(p.get("hpBelow", 0.3))


func immune_to(c: Combatant, status: String) -> bool:
	if c.immune.has(status):
		return true
	if status == "domination" and _oathbound(c):
		return true
	var clear: Dictionary = rules.passive(c.def_id, "clear_eyes")
	return not clear.is_empty() and clear.get("immune", []).has(status)


func is_front(c: Combatant) -> bool:
	return c.slot.contains("front")


# --- turn order --------------------------------------------------------------------------

func _pick_next(timers: Dictionary) -> Combatant:
	var best: Combatant = null
	for c: Combatant in timers:
		if best == null:
			best = c
			continue
		var t: float = timers[c]
		var bt: float = timers[best]
		if t < bt - 1e-6 or (absf(t - bt) <= 1e-6 and c.order < best.order):
			best = c
	return best


## The next n actors for the turn bar: the acting combatant first (if a turn is under
## way), then the simulated turns after it, each assuming a delayMult of 1.
func turn_preview(n: int = 7) -> Array[Combatant]:
	var out: Array[Combatant] = []
	var timers: Dictionary = {}
	for c: Combatant in living():
		timers[c] = c.timer
	if active != null and active.alive() and outcome.is_empty():
		out.append(active)
		timers[active] = rules.delay(active.speed)
	if timers.is_empty():
		return out
	while out.size() < n:
		var c: Combatant = _pick_next(timers)
		var t: float = timers[c]
		for k: Combatant in timers:
			timers[k] = float(timers[k]) - t
		out.append(c)
		timers[c] = rules.delay(c.speed)
	return out


## Advances the timeline to the next actor and runs its turn-start effects.
## Returns {actor, events, skip}: skip is true when the actor lost the turn (died burning).
func next_turn() -> Dictionary:
	if not outcome.is_empty():
		return {}
	var timers: Dictionary = {}
	for c: Combatant in living():
		timers[c] = c.timer
	if timers.is_empty():
		return {}
	var a: Combatant = _pick_next(timers)
	var t: float = a.timer
	for c: Combatant in living():
		c.timer -= t
	active = a
	turn_count += 1
	a.prev_turn = a.last_turn
	a.last_turn = turn_count
	var ev: Array[Dictionary] = []
	_turn_start(a, ev)
	var skip: bool = not a.alive()
	if skip:
		_check_outcome(ev)
	return {"actor": a, "events": ev, "skip": skip}


func _turn_start(a: Combatant, ev: Array[Dictionary]) -> void:
	if a.bandage_left > 0 and a.alive():
		var dose := mini(a.bandage_left,10)
		a.bandage_left -= dose
		_heal(a,a,dose,false,ev)
	if not a.is_hero() and _loses_heart(a):
		_leave(a, "ran", ev)
		ev.append({"t": "ran_off", "actor": a.id})
		return
	if a.has_status("guard"):
		_status_off(a, "guard", ev)
	if a.has_status("bracing"):
		var ally: Combatant = get_c(str(a.statuses["bracing"].get("ally", "")))
		if ally != null and ally.has_status("braced"):
			_status_off(ally, "braced", ev)
		_status_off(a, "bracing", ev)
	if a.is_hero():
		var gain: int = int(rules.resource_def(a.def_id).get("gain", {}).get("turnStart", 0))
		if gain > 0:
			_gain_res(a, gain, ev)
	for dot: String in DOT_STATUSES:
		if not a.alive() or not a.has_status(dot):
			continue
		var b: Dictionary = a.statuses[dot]
		var dmg: int = maxi(1, int(floor(a.max_hp * float(b.get("pct", DOT_STATUSES[dot])))))
		_apply_damage(a, dmg, "normal", false, dot, ev)
		b["turns"] = int(b.get("turns", 2)) - 1
		if int(b["turns"]) <= 0 and a.has_status(dot):
			_status_off(a, dot, ev)


func _space_bandit(actor: Combatant) -> void:
	# Leave a gap between bandits with equal or nearly equal CTB timers.
	var gap := rules.delay(actor.speed)*WOODS.spacing
	var due: Array[float] = []
	for other in enemies(true):
		if other != actor and other.woodland:
			due.append(other.timer)
	due.sort()
	for t in due:
		if absf(actor.timer-t)<gap:
			actor.timer = t+gap


## Ends the active turn: the next delay is delay(speed) × mult; the holder's timed statuses
## (END_OF_TURN_STATUSES) tick. Only the actor's own statuses tick: Divine Protection on
## Aldric counts down when Aldric ends a turn, never when someone else acts. Holy Water
## never ticks: it lasts for the rest of the battle.
func pass_turn(a: Combatant, mult: float = 1.0, ev: Array[Dictionary] = []) -> void:
	if a.alive():
		a.timer = rules.delay(a.speed, mult)
		if a.woodland:
			_space_bandit(a)
	for k: String in a.cooldowns.keys():
		a.cooldowns[k] = maxi(0, int(a.cooldowns[k]) - 1)
	for s: String in END_OF_TURN_STATUSES:
		if a.has_status(s):
			var st: Dictionary = a.statuses[s]
			st["turns"] = int(st.get("turns", 1)) - 1
			if int(st["turns"]) <= 0:
				_status_off(a, s, ev)
	# Grasped and ensnared last until the end of the victim's next turn (the delayed one).
	for s: String in DELAY_STATUSES:
		_status_off(a, s, ev)
	# Bleeding: a share of max HP at the end of the victim's own turn, for its turns.
	for s: String in END_DOT_STATUSES:
		if not a.alive() or not a.has_status(s):
			continue
		var b: Dictionary = a.statuses[s]
		var from: int = ev.size()
		_apply_damage(a, maxi(1, int(floor(a.max_hp * float(b.get("pct", 0.05))))), "normal", false, s, ev)
		for k: int in range(from, ev.size()):
			ev[k]["eot"] = true
		b["turns"] = int(b.get("turns", 1)) - 1
		if int(b["turns"]) <= 0 and a.has_status(s):
			_status_off(a, s, ev)
			ev[ev.size() - 1]["eot"] = true
	if active == a:
		active = null


## The Cut Free command for hero `c` while an ally is ensnared, else {}: {id, name, target,
## free}. free: the hero carries a blade (ensnared.cutFree.freeFor) and has a free use left.
func cut_free_skill(c: Combatant) -> Dictionary:
	var any: bool = false
	for h: Combatant in heroes(true):
		if h != c and h.has_status("ensnared"):
			any = true
	if not any or not c.is_hero() or not c.alive():
		return {}
	var cf: Dictionary = status_def("ensnared").get("cutFree", {})
	var free: bool = cf.get("freeFor", []).has(c.def_id) \
			and int(c.used_once.get("cut_free_free", 0)) < int(cf.get("freePerBattle", 1))
	var name: String = Data.text("battle.cut_free", "Cut Free") if Engine.get_main_loop() != null else "Cut Free"
	return {"id": CUT_FREE, "name": name, "target": "ensnared_ally", "free": free}


## A status's numbers from balance.json "statuses" ({} when it has none).
func status_def(s: String) -> Dictionary:
	return rules.balance.get("statuses", {}).get(s, {})


## True when the actor's turn is played by the AI (enemies, dominated heroes).
func is_auto(a: Combatant) -> bool:
	return not a.is_hero() or a.has_status("dominated")


# --- commands --------------------------------------------------------------------------------

func hero_skill(c: Combatant, skill_id: String) -> Dictionary:
	for s: Dictionary in c.skills:
		if s.get("id", "") == skill_id:
			return s
	return {}


func skill_cost(sk: Dictionary) -> int:
	var cost: Dictionary = sk.get("cost", {})
	for k: String in cost:
		return int(cost[k])  # one resource per skill; devotionPerTurn is the first turn's cost
	return 0


## Whether a skill appears in the command menu at all: Lord's Command (showWhenTagPresent)
## only while an enemy with that tag stands.
func skill_shown(sk: Dictionary) -> bool:
	var tag: String = str(sk.get("showWhenTagPresent", ""))
	if tag.is_empty():
		return true
	for e: Combatant in enemies(true):
		if e.has_tag(tag):
			return true
	return false


## Whether a hero can use a skill now, and why not: {ok, reason}.
func can_use(c: Combatant, sk: Dictionary) -> Dictionary:
	if sk.is_empty():
		return {"ok": false, "reason": "unknown"}
	if not skill_shown(sk):
		return {"ok": false, "reason": "hidden"}
	var locked: String = str(sk.get("lockedUntil", ""))
	if not locked.is_empty() and not unlocked.has(locked):
		return {"ok": false, "reason": "locked"}
	if c.res < skill_cost(sk):
		return {"ok": false, "reason": "cost"}
	if bool(sk.get("oncePerBattle", false)) and c.used_once.has(sk["id"]):
		return {"ok": false, "reason": "once"}
	if bool(sk.get("protectAlly", false)) and c.has_status("ensnared") \
			and bool(status_def("ensnared").get("blocksProtectAlly", false)):
		return {"ok": false, "reason": "ensnared"}
	if valid_targets(c, sk).is_empty():
		var why: String = holy_block(sk)
		return {"ok": false, "reason": why if not why.is_empty() else "no_target"}
	return {"ok": true, "reason": ""}


## Why a hero skill does nothing to enemy `e` ("" when it may): holy-only skills (Holy Water,
## Wrath of Heaven) on the living ("living"); the Rite of Exorcism on a living man who is not
## possessed ("not_possessed"). The undead are not exorcism targets at all (no reason).
static func holy_reason(sk: Dictionary, e: Combatant) -> String:
	if e.is_hero():
		return ""
	var holy_only: bool = bool(sk.get("onlyUnholy", false)) or str(sk.get("target", "")) == "all_unholy"
	if holy_only and not e.unholy:
		return REASON_LIVING
	if str(sk.get("id", "")) == "exorcism" and not (e.tags.has("demon") or e.tags.has("possessed")) \
			and e.tags.has("human"):
		return REASON_NOT_POSSESSED
	return ""


## The reason shown when a holy-only skill or the Rite has nothing to act on while living
## enemies stand (every one of them out of its reach): "living", "not_possessed" or "".
func holy_block(sk: Dictionary) -> String:
	var foes: Array[Combatant] = enemies(true)
	if foes.is_empty():
		return ""
	var why: String = ""
	for e: Combatant in foes:
		var r: String = holy_reason(sk, e)
		if r.is_empty():
			return ""
		why = r
	return why


## Who a skill (or item) may target. Melee skills reach the back row only once the
## front row has fallen, unless they have anyRow. TODO(design): the row rule is ours.
func valid_targets(c: Combatant, sk: Dictionary) -> Array[Combatant]:
	if str(sk.get("id", "")).begins_with("item:"):
		return item_targets(str(sk["id"]).substr(5))
	var out: Array[Combatant] = []
	match str(sk.get("target", "enemy")):
		"self":
			out.append(c)
		"enemy":
			var foes: Array[Combatant] = enemies(true)
			var front_alive: bool = false
			for e: Combatant in foes:
				if is_front(e):
					front_alive = true
			for e: Combatant in foes:
				if bool(sk.get("onlyUnholy", false)) and not e.unholy:
					continue
				# The Rite may be tried on a living man (it finds nothing to cast out and the
				# Devotion comes back), never on the undead.
				if str(sk.get("id", "")) == "exorcism" and not (e.tags.has("demon") or e.tags.has("possessed")) \
						and holy_reason(sk, e) != REASON_NOT_POSSESSED:
					continue
				if _is_melee(sk) and front_alive and not is_front(e):
					continue
				out.append(e)
		"all_enemies":
			out = enemies(true)
			var only: Array = sk.get("onlyTags", [])
			if not only.is_empty():
				out = out.filter(func(e: Combatant) -> bool:
					return only.any(func(t: Variant) -> bool: return e.has_tag(str(t))))
		"all_unholy":
			for e: Combatant in enemies(true):
				if e.unholy:
					out.append(e)
		"ally":
			for h: Combatant in heroes(true):
				if bool(sk.get("protectAlly", false)) and h == c:
					continue
				out.append(h)
		"all_allies":
			out = heroes(true)
		"fallen_ally":
			for h: Combatant in heroes():
				if not h.alive():
					out.append(h)
		"ensnared_ally":
			for h: Combatant in heroes(true):
				if h != c and h.has_status("ensnared"):
					out.append(h)
	return out


func _is_melee(sk: Dictionary) -> bool:
	return sk.has("power") and not bool(sk.get("anyRow", false)) and str(sk.get("target", "")) == "enemy"


# --- consumables ---------------------------------------------------------------------------

## A consumable's merged definition (ItemBook), or {}.
func item_def(item_id: String) -> Dictionary:
	return item_book.def(item_id)


## The consumables in the pack that can be used in battle, in items.json order.
func usable_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in item_book.ids():
		if item_book.usable_in_combat(id) and int(inventory.get(id, 0)) > 0:
			out.append(item_book.def(id))
	return out


## The heroes an item would do something for: a potion needs a living hero below max HP,
## Smelling Salts a fallen one, an Antidote someone with a status it removes, an elixir
## someone with Corruption; Holy Water any living hero. A fallen hero is never a target
## of anything but a revive.
func item_targets(item_id: String) -> Array[Combatant]:
	var out: Array[Combatant] = []
	var d: Dictionary = item_def(item_id)
	if d.is_empty():
		return out
	for h: Combatant in heroes():
		if item_helps(d, h):
			out.append(h)
	return out


func item_helps(d: Dictionary, h: Combatant) -> bool:
	if d.has("revivePct"):
		return not h.alive()
	if not h.alive():
		return false
	if ItemBook.is_holy(d):
		# No stacking: only a stronger dose than the active one helps (and is used up).
		return ItemBook.holy_improves(d, active_holy(h))
	if d.has("energy") and h.res < h.res_max:
		return true
	if d.has("vitality") and h.vital_bonus == 0:
		return true
	if d.has("regen") and h.hp < h.max_hp and h.bandage_left == 0:
		return true
	if (d.has("healing") or d.has("fullHeal")) and h.hp < h.max_hp:
		return true
	if d.has("corruptionReduction") and h.corruption > 0:
		return true
	for s: Variant in d.get("removesStatus", []):
		if h.has_status(str(s)):
			return true
	return false


## Whether hero `a` may use `item_id` on `target_ids` now, and why not: {ok, reason}.
## Reasons: ended, actor, unknown, not_in_combat, none_left, target.
func can_use_item(a: Combatant, item_id: String, target_ids: Array) -> Dictionary:
	if not outcome.is_empty():
		return {"ok": false, "reason": "ended"}
	if a == null or not a.alive() or not a.is_hero():
		return {"ok": false, "reason": "actor"}
	if not item_book.has(item_id):
		return {"ok": false, "reason": "unknown"}
	if not item_book.usable_in_combat(item_id):
		return {"ok": false, "reason": "not_in_combat"}
	if int(inventory.get(item_id, 0)) <= 0:
		return {"ok": false, "reason": "none_left"}
	var tc: Combatant = get_c(str(target_ids[0])) if target_ids.size() == 1 else null
	if tc != null and tc.alive() and ItemBook.is_holy(item_def(item_id)) and not item_helps(item_def(item_id), tc):
		return {"ok": false, "reason": "holy_active"}
	if tc == null or not item_targets(item_id).has(tc):
		return {"ok": false, "reason": "target"}
	return {"ok": true, "reason": ""}


## The Holy Water status on `c` ({} when none is active).
func active_holy(c: Combatant) -> Dictionary:
	return c.statuses[ItemBook.HOLY_STATUS] if c.has_status(ItemBook.HOLY_STATUS) else {}


## The battle is over (won, lost, fled, or left by any other way): every battle-long modifier
## comes off, so effective Faith and magic resistance are back to their normal formula and
## nothing temporary can reach write_back or a save. Safe to call more than once.
func end_battle(ev: Array[Dictionary] = []) -> void:
	for c: Combatant in combatants:
		c.bandage_left = 0
		if c.vital_bonus:
			c.max_hp -= c.vital_bonus
			c.hp = mini(c.hp,c.max_hp)
			c.vital_bonus = 0
		if c.has_status(ItemBook.HOLY_STATUS):
			_status_off(c, ItemBook.HOLY_STATUS, ev)


## Uses a consumable outside battle on party hero `hero_id` (state from for_party): the
## same effects as in battle, then HP, Corruption and the pack written back to `party` and
## `inv`. Returns {ok, reason, events}; nothing changes unless ok.
func use_outside(item_id: String, hero_id: String, party: Dictionary, inv: Dictionary) -> Dictionary:
	var t: Combatant = get_c(hero_id)
	var reason: String = ""
	if not item_book.has(item_id):
		reason = "unknown"
	elif not item_book.usable_outside(item_id):
		reason = "combat_only"
	elif int(inventory.get(item_id, 0)) <= 0:
		reason = "none_left"
	elif item_id == "bandages" and party.get(hero_id,{}).has("dressing"):
		reason = "target"
	elif t == null or not item_targets(item_id).has(t):
		reason = "target"
	if not reason.is_empty():
		return {"ok": false, "reason": reason, "events": []}
	var ev: Array[Dictionary] = []
	inventory[item_id] = int(inventory[item_id]) - 1
	_item_effect(t, item_def(item_id), t, ev)
	if t.bandage_left > 0:
		party[hero_id]["dressing"] = {"seconds":10.0,"amount":t.bandage_left}
		ev.append({"t":"dressing"})
	write_back(party, inv)
	return {"ok": true, "reason": "", "events": ev}


func can_flee() -> bool:
	return not no_flee


func flee_chance() -> float:
	var hs: float = 0.0
	var es: float = 0.0
	var h: Array[Combatant] = heroes(true)
	var e: Array[Combatant] = enemies(true)
	for c: Combatant in h:
		hs += c.speed
	for c: Combatant in e:
		es += c.speed
	return rules.flee_chance(hs / maxf(1.0, h.size()), es / maxf(1.0, e.size()))


## Plays a command. skill_id is a skill id, "item:<id>", "flee", or an enemy action id.
func perform(a: Combatant, skill_id: String, target_ids: Array = []) -> Array[Dictionary]:
	var ev: Array[Dictionary] = []
	if not outcome.is_empty() or not a.alive():
		return ev
	var targets: Array[Combatant] = []
	for t: Variant in target_ids:
		var c: Combatant = get_c(str(t))
		if c != null:
			targets.append(c)
	var mult: float = 1.0
	if not a.is_hero():
		if skill_id == SMOKE_AND_RUN:
			_smoke_and_run(a, ev)
		elif skill_id == BEG:
			_beg(a, ev)
		else:
			_enemy_action(a, skill_id, targets, ev)
		if a.woodland:
			if a.has_status("winding"):
				mult = WOODS.windup_delay
			elif ev.any(func(e): return e.get("evaded",false)):
				mult = WOODS.miss_delay
		a.last_action = skill_id
	elif skill_id == CUT_FREE and not a.has_status("dominated"):
		var cf: Dictionary = cut_free_skill(a)
		if cf.is_empty() or targets.size() != 1 or not valid_targets(a, cf).has(targets[0]):
			return ev
		ev.append({"t": "use", "actor": a.id, "skill": CUT_FREE, "name": str(cf["name"]), "vfx": "cut_free"})
		_release(targets[0], "ensnared", ev)
		if bool(cf["free"]):
			a.used_once["cut_free_free"] = int(a.used_once.get("cut_free_free", 0)) + 1
			ev.append({"t": "free_action", "actor": a.id})
			return ev  # the turn goes on: no pass_turn
	elif a.has_status("dominated"):
		ev.append({"t": "use", "actor": a.id, "skill": "attack", "name": str(hero_skill(a, "attack").get("name", "Attack")), "dominated": true})
		for t: Combatant in targets:
			_physical(a, t, hero_skill(a, "attack"), ev)
	elif skill_id == "flee":
		ev.append({"t": "use", "actor": a.id, "skill": "flee", "name": "Flee"})
		if can_flee() and _roll() < flee_chance():
			outcome = "fled"
			end_battle(ev)
			ev.append({"t": "fled"})
			ev.append({"t": "outcome", "outcome": "fled"})
			active = null
			return ev
		ev.append({"t": "flee_fail"})
	elif skill_id.begins_with("item:"):
		# A rejected item (battle over, none left, a target it cannot help) uses nothing
		# and does not spend the turn.
		if not can_use_item(a, skill_id.substr(5), target_ids)["ok"]:
			return ev
		_use_item(a, skill_id.substr(5), targets, ev)
	else:
		mult = _hero_skill(a, hero_skill(a, skill_id), targets, ev)
	pass_turn(a, mult, ev)
	_check_outcome(ev)
	return ev


func _hero_skill(a: Combatant, sk: Dictionary, targets: Array[Combatant], ev: Array[Dictionary]) -> float:
	var id: String = str(sk.get("id", ""))
	ev.append({"t": "use", "actor": a.id, "skill": id, "name": str(sk.get("name", id)), "vfx": str(sk.get("vfx", ""))})
	var cost: int = skill_cost(sk)
	if cost > 0:
		_gain_res(a, -cost, ev)
	if bool(sk.get("oncePerBattle", false)):
		a.used_once[id] = true
	match str(sk.get("target", "")):
		"all_enemies", "all_unholy", "all_allies":
			targets = valid_targets(a, sk)
	match id:
		"guard":
			_status_on(a, "guard", {}, ev)
			var g: int = int(rules.resource_def(a.def_id).get("gain", {}).get("guard", 0))
			if g > 0:
				_gain_res(a, g, ev)
			return rules.guard_delay_mult()
		"prayer":
			_earn_devotion(a, "prayer", ev)
			return 1.0
		"sanctuary":
			for t: Combatant in targets:
				_heal(a, t, int(floor(t.max_hp * float(sk.get("healPctMaxHp", 0.25)))), true, ev)
			_earn_devotion(a, "heal_ally", ev)
			return 1.0
		"absolution":
			for t: Combatant in targets:
				for s: Variant in sk.get("cleanse", []):
					if t.has_status(str(s)):
						_status_off(t, str(s), ev)
				if t.battle_corruption > 0:
					t.battle_corruption = 0
					ev.append({"t": "status_off", "target": t.id, "status": "battle_corruption"})
			return 1.0
		"divine_protection":
			for t: Combatant in targets:
				var amount: int = int(sk.get("faithBuff", 4))
				var bonus: Variant = rules.faith.get("anchors", {}).get(t.def_id, {}).get("divineProtectionBonus")
				if bonus != null:
					amount = int(bonus)
				_status_on(t, "divine_protection", {"turns": int(sk.get("turns", 3)), "amount": amount}, ev)
			return 1.0
		"last_sacrament":
			for t: Combatant in targets:
				_status_on(t, "sacrament", {"by": a.id, "pct": float(sk.get("priestTakesPct", 0.2))}, ev)
			return 1.0
		"brace":
			for t: Combatant in targets:
				_status_on(t, "braced", {"by": a.id}, ev)
				_status_on(a, "bracing", {"ally": t.id}, ev)
			return 1.0
		"exorcism":
			# TODO(design): the 3-turn channel (2 Devotion per turn, broken by Domination or
			# stun) and freeing the possessed. No demon or possessed enemy exists yet, so the
			# rite resolves at once as holy damage to a demon.
			var cast_out: bool = false
			for t: Combatant in targets:
				if holy_reason(sk, t) == REASON_NOT_POSSESSED:
					# A living man who is not possessed: nothing to cast out; the cost comes back.
					ev.append({"t": "no_effect", "target": t.id, "reason": REASON_NOT_POSSESSED})
					continue
				_holy(a, t, sk, ev)
				cast_out = true
			if cast_out:
				_earn_devotion(a, "exorcism_complete", ev)
			elif cost > 0:
				_gain_res(a, cost, ev)
				ev.append({"t": "refund", "who": a.id, "amount": cost})
			return 1.0
		LORDS_COMMAND:
			_lords_command(a, sk, targets, ev)
			return 1.0
	for t: Combatant in targets:
		if not t.alive():
			continue
		if sk.has("holyBase"):
			_holy(a, t, sk, ev)
		elif sk.has("power"):
			_physical(a, t, sk, ev)
		if t.alive() and sk.has("delayTarget"):
			t.timer += rules.delay(t.speed) * float(sk["delayTarget"]) / 100.0
			ev.append({"t": "delayed", "target": t.id})
		if t.alive() and bool(sk.get("interruptsChannel", false)):
			_break_windup(t, "interruptsChannel", ev)
		if t.alive() and bool(sk.get("interruptsChannel", false)):
			_break_flee(t, "interruptsChannel", ev)
	return 1.0


func _use_item(a: Combatant, item_id: String, targets: Array[Combatant], ev: Array[Dictionary]) -> void:
	var it: Dictionary = item_def(item_id)
	ev.append({"t": "use", "actor": a.id, "skill": "item:" + item_id, "name": str(it.get("name", item_id)),
			"vfx": str(it.get("vfx", "item"))})
	inventory[item_id] = int(inventory[item_id]) - 1
	for t: Combatant in targets:
		_item_effect(a, it, t, ev)


## One consumable's effects on one target, through the usual heal and status functions.
func _item_effect(a: Combatant, it: Dictionary, t: Combatant, ev: Array[Dictionary]) -> void:
	if it.has("revivePct"):
		if not t.alive():
			t.hp = maxi(1, int(floor(t.max_hp * float(it["revivePct"]))))
			t.timer = rules.delay(t.speed)
			ev.append({"t": "revive", "target": t.id, "hp": t.hp})
		return
	if not t.alive():
		return  # potions never revive
	if it.has("energy"):
		_gain_res(t,int(it.energy),ev)
	if it.has("vitality"):
		t.vital_bonus = roundi(t.max_hp*float(it.vitality))
		t.max_hp += t.vital_bonus
		_heal(a,t,t.vital_bonus,false,ev)
	if it.has("regen"):
		t.bandage_left = int(it.regen)
	if it.has("fullHeal"):
		_heal(a,t,t.max_hp,false,ev)
	if it.has("healing"):
		# Restored = min(healing, max HP − HP): _heal caps at max HP.
		_heal(a, t, int(it["healing"]), false, ev)
		if a.def_id == "malachai" and t != a:
			_earn_devotion(a, "heal_ally", ev)
	if ItemBook.is_holy(it) and ItemBook.holy_improves(it, active_holy(t)):
		# One Holy Water modifier at a time, for the rest of the battle: a stronger dose replaces
		# a weaker one; it never stacks and never downgrades (can_use_item refuses those).
		_status_on(t, ItemBook.HOLY_STATUS, {"battle": true, "faith": int(it.get("faithBonus", 0)),
				"magic_resist": float(it.get("magicResistanceBonus", 0.0)), "item": str(it.get("id", ""))}, ev)
	for s: Variant in it.get("removesStatus", []):
		_status_off(t, str(s), ev)
	if it.has("corruptionReduction"):
		# Permanent Corruption only; this battle's Corruption is Absolution's work.
		var before: int = t.corruption
		t.corruption = maxi(0, t.corruption - int(it["corruptionReduction"]))
		ev.append({"t": "corruption", "target": t.id, "value": t.corruption, "amount": before - t.corruption})


func _enemy_action(a: Combatant, action_id: String, targets: Array[Combatant], ev: Array[Dictionary]) -> void:
	var act: Dictionary = enemy_action(a, action_id)
	if action_id == a.next_action:
		a.next_action = ""
	if bool(act.get("auto", false)):
		# Reload: the turn after an Aimed Shot, cranking the bow. Nothing else happens.
		ev.append({"t": "use", "actor": a.id, "skill": action_id, "name": str(act.get("name", action_id.capitalize()))})
		ev.append({"t": "reload", "actor": a.id})
		return
	if a.passives.has("stagger") and (force_stagger or _roll() < float(a.passives["stagger"].get("chance", 0.0))):
		# Stagger (the Tavern Brawler): the action comes to nothing; the turn is spent.
		force_stagger = false
		ev.append({"t": "use", "actor": a.id, "skill": action_id, "name": str(act.get("name", action_id.capitalize()))})
		ev.append({"t": "stumble", "actor": a.id})
		return
	if act.has("steal") and not can_steal(a, act):
		# Pilfer with an empty bag, or with his hands full: a plain cut instead.
		var fb: Dictionary = enemy_action(a, str(act.get("fallback", "")))
		if not fb.is_empty():
			act = fb
			action_id = str(fb["id"])
	ev.append({"t": "use", "actor": a.id, "skill": action_id, "name": str(act.get("name", action_id.replace("_", " ").capitalize()))})
	if act.is_empty():
		return
	if int(act.get("cooldownTurns", 0)) > 0:
		# Counted in the holder's own turns: this one ends (pass_turn), then cooldownTurns more.
		a.cooldowns[action_id] = int(act["cooldownTurns"]) + 1
	if bool(act.get("oncePerBattle", false)):
		a.used_once[action_id] = true
	targets = action_targets(act, targets)
	var windup: int = int(act.get("windup", 0))
	if windup > 0 and not a.has_status("winding"):
		var tid: String = targets[0].id if not targets.is_empty() else ""
		_status_on(a, "winding", {"action": action_id, "target": tid}, ev)
		var tname: String = targets[0].name if not targets.is_empty() else ""
		var aim: bool = bool(act.get("lockTargetOnWindup", false)) and not targets.is_empty()
		if aim:
			_status_on(targets[0], "aimed", {"by": a.id}, ev)
		ev.append({"t": "windup", "actor": a.id, "target": tid, "action": action_id,
			"tell": str(act.get("tell", "")).replace("{target}", tname), "aim": aim})
		return
	if a.has_status("winding"):
		_status_off(a, "winding", ev)
		_clear_aim(a, ev)
		if bool(act.get("thenReload", false)) and not enemy_action(a, "reload").is_empty():
			a.next_action = "reload"
	if act.has("healPctMaxHp"):
		# Another Round: he drinks; heals a share of max HP; his next hit does more.
		_heal(a, a, int(floor(a.max_hp * float(act["healPctMaxHp"]))), false, ev)
		if act.has("nextHitBonusPct"):
			_status_on(a, "another_round", {"bonus": float(act["nextHitBonusPct"])}, ev)
		return
	for t: Combatant in targets:
		if not t.alive():
			continue
		for i: int in int(act.get("hits", 1)):
			if not t.alive():
				break
			if bool(act.get("magic", false)) and act.has("base"):
				_enemy_magic(a, t, act, ev)
			elif act.has("power"):
				_physical(a, t, act, ev)
		if t.alive() and act.has("status"):
			_try_status(a, t, act, ev)
		if t.alive() and act.has("corruption"):
			_try_corruption(a, t, act, ev)
		if t.alive() and bool(act.get("pullToFront", false)):
			pull_to_front(t, ev)
	if act.has("steal") and a.alive():
		_steal(a, ev)


## An enemies.json action of this enemy by id ({} when it has none).
func enemy_action(a: Combatant, action_id: String) -> Dictionary:
	for x: Dictionary in a.actions:
		if str(x.get("id", "")) == action_id:
			return x
	return {}


# --- bandits and hooligans ----------------------------------------------------------------------------

## Breaks an enemy's wind-up (Sundering Chop, Aimed Shot, a Domination channel) by `how`:
## interruptsChannel always does; a stun or domination does when the action's breakWith lists it.
## He loses the blow; an Aimed Shot's crosshair comes off its target.
func _break_windup(t: Combatant, how: String, ev: Array[Dictionary]) -> void:
	if not t.has_status("winding"):
		return
	var act: Dictionary = enemy_action(t, str(t.statuses["winding"].get("action", "")))
	if how != "interruptsChannel" and not act.get("breakWith", []).has(how):
		return
	_status_off(t, "winding", ev)
	_clear_aim(t, ev)
	ev.append({"t": "interrupted", "target": t.id, "blow": not bool(act.get("magic", false)) and not act.is_empty()})


## The crosshair this enemy put on a hero (Aimed Shot) comes off.
func _clear_aim(a: Combatant, ev: Array[Dictionary]) -> void:
	for h: Combatant in heroes():
		if h.has_status("aimed") and str(h.statuses["aimed"].get("by", "")) == a.id:
			_status_off(h, "aimed", ev)


## Gang Up: a hero another Gang-Up enemy hit since this one's previous turn ("this round").
func gang_hit(a: Combatant, t: Combatant) -> bool:
	for h: Dictionary in hits_log:
		if int(h["turn"]) > a.prev_turn and str(h["by"]) != a.id and str(h["target"]) == t.id:
			var by: Combatant = get_c(str(h["by"]))
			if by != null and by.passives.has("gang_up"):
				return true
	return false


## Lose Heart: once half or more of the townsfolk in the battle are down or gone, each one left
## may run at the start of his turn (fleeChancePerTurn).
func _loses_heart(a: Combatant) -> bool:
	if not a.passives.has("lose_heart") or not a.alive():
		return false
	return townsfolk_broken() and _roll() < float(a.passives["lose_heart"].get("fleeChancePerTurn", 0.0))


## Half or more of the battle's townsfolk are down or gone.
func townsfolk_broken() -> bool:
	var total: int = 0
	var down: int = 0
	for e: Combatant in enemies():
		if e.has_tag("townsfolk"):
			total += 1
			if not e.alive():
				down += 1
	return total > 0 and down > 0 and down * 2 >= total


## Out of the battle alive (ran, sent home): statuses off, no EXP.
func _leave(a: Combatant, how: String, ev: Array[Dictionary]) -> void:
	for st: String in a.statuses.keys():
		_status_off(a, st, ev)
	_clear_aim(a, ev)
	a.left = how
	_last_gone = how


## Lord's Command: every townsman at or below sendHomeAtOrBelowHpPct drops his weapon and goes
## home (no EXP); the rest stand firm.
func _lords_command(a: Combatant, sk: Dictionary, targets: Array[Combatant], ev: Array[Dictionary]) -> void:
	ev.append({"t": "command", "actor": a.id, "line": str(sk.get("line", ""))})
	var pct: float = float(sk.get("sendHomeAtOrBelowHpPct", 0.5))
	for t: Combatant in targets:
		if not t.alive():
			continue
		if t.hp_ratio() <= pct + 1e-9:
			_leave(t, "sent_home", ev)
			ev.append({"t": "sent_home", "target": t.id})
		else:
			ev.append({"t": "stands_firm", "target": t.id})


# --- the Thief --------------------------------------------------------------------------------------

## Consumables in the bag a Pilfer could take (items.json order; key items never).
func stealable() -> Array[String]:
	var out: Array[String] = []
	for id: String in item_book.ids():
		if int(inventory.get(id, 0)) > 0:
			out.append(id)
	return out


## Pilfer can take something: the bag holds a consumable and he carries fewer than maxCarried.
func can_steal(a: Combatant, act: Dictionary) -> bool:
	return a.loot.size() < int(act.get("maxCarried", 1)) and not stealable().is_empty()


## One random consumable from the bag (its stack counts down by one) into the Thief's hands.
func _steal(a: Combatant, ev: Array[Dictionary]) -> void:
	var pool: Array[String] = stealable()
	if pool.is_empty():
		return
	var id: String = pool[rng.randi_range(0, pool.size() - 1)]
	inventory[id] = int(inventory[id]) - 1
	a.loot.append(id)
	ev.append({"t": "steal", "actor": a.id, "item": id, "name": str(item_def(id).get("name", id))})


## Items back into the bag (defeat, mercy). Returns what came back.
func _return_loot(a: Combatant) -> Array[String]:
	var back: Array[String] = a.loot.duplicate()
	for id: String in back:
		inventory[id] = int(inventory.get(id, 0)) + 1
	a.loot.clear()
	return back


## Smoke and Run: the first turn is the wind-up (the tell, a "fleeing" mark); if nothing breaks
## it, his next turn is the escape: he leaves with what he holds, and it is lost.
func _smoke_and_run(a: Combatant, ev: Array[Dictionary]) -> void:
	ev.append({"t": "use", "actor": a.id, "skill": SMOKE_AND_RUN, "name": str(a.flee.get("name", "Smoke and Run"))})
	if not a.has_status("fleeing"):
		_status_on(a, "fleeing", {}, ev)
		ev.append({"t": "flee_windup", "actor": a.id, "tell": str(a.flee.get("tell", ""))})
		return
	var lost: Array[String] = a.loot.duplicate()
	a.loot.clear()
	for st: String in a.statuses.keys():
		_status_off(a, st, ev)
	a.left = "escaped"
	_last_gone = "escaped"
	ev.append({"t": "escaped", "actor": a.id, "items": lost})


## Breaks a Smoke-and-Run wind-up when `how` is in its breakWith list (interruptsChannel,
## stunned, dominated): he loses that turn and may try again later.
func _break_flee(t: Combatant, how: String, ev: Array[Dictionary]) -> void:
	if t.has_status("fleeing") and t.flee.get("breakWith", []).has(how):
		_status_off(t, "fleeing", ev)
		ev.append({"t": "interrupted", "target": t.id, "flee": true})


## Mercy: he drops the knife and begs, once. The choice falls to Aldric while he stands, else
## to the first standing hero; the battle waits for resolve_mercy().
func _beg(a: Combatant, ev: Array[Dictionary]) -> void:
	a.begged = true
	ev.append({"t": "use", "actor": a.id, "skill": BEG, "name": Data.text("battle.beg", "Mercy") if Engine.get_main_loop() != null else "Mercy"})
	var chooser: Combatant = mercy_chooser()
	pending_mercy = a.id
	ev.append({"t": "beg", "actor": a.id, "line": str(a.mercy.get("line", "")),
		"chooser": chooser.id if chooser != null else ""})


func mercy_chooser() -> Combatant:
	var al: Combatant = get_c("aldric")
	if al != null and al.alive():
		return al
	var h: Array[Combatant] = heroes(true)
	return h[0] if not h.is_empty() else null


## The hero's answer to a begging enemy. Spare: he leaves the battle, every item he took goes
## back to the bag, no EXP. Finish: he dies (death, EXP, his items recovered).
func resolve_mercy(spare: bool) -> Array[Dictionary]:
	var ev: Array[Dictionary] = []
	var a: Combatant = get_c(pending_mercy)
	pending_mercy = ""
	if a == null or not a.alive() or not outcome.is_empty():
		return ev
	if spare:
		var back: Array[String] = _return_loot(a)
		for st: String in a.statuses.keys():
			_status_off(a, st, ev)
		a.left = "spared"
		_last_gone = "spared"
		ev.append({"t": "mercy_spared", "target": a.id, "items": back})
	else:
		var who: Combatant = mercy_chooser()
		ev.append({"t": "mercy_finish", "target": a.id, "by": who.id if who != null else ""})
		_apply_damage(a, a.hp, "normal", false, who.id if who != null else "", ev)
	_check_outcome(ev)
	return ev


## The heroes an enemy action hits. target (enemies.json): "front_row" (the front row; the
## back row once the front has fallen), "row" (the row of the chosen hero, or the fuller row),
## "all_heroes", or one chosen hero (default).
func action_targets(act: Dictionary, chosen: Array[Combatant]) -> Array[Combatant]:
	var alive: Array[Combatant] = heroes(true)
	match str(act.get("target", "")):
		"all_heroes":
			return alive
		"front_row":
			var front: Array[Combatant] = row_of(true)
			return front if not front.is_empty() else alive
		"row":
			if not chosen.is_empty() and chosen[0].is_hero():
				return row_of(is_front(chosen[0]))
			var f: Array[Combatant] = row_of(true)
			var b: Array[Combatant] = row_of(false)
			return f if f.size() >= b.size() else b
	return chosen


## The living heroes in the front (or back) row.
func row_of(front: bool) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for h: Combatant in heroes(true):
		if is_front(h) == front:
			out.append(h)
	return out


## Gaff Hook: a back-row hero swaps places with whoever stands in the front slot of the same
## number (H_back_1 ↔ H_front_1); an empty front slot is simply taken. No damage.
func pull_to_front(t: Combatant, ev: Array[Dictionary]) -> void:
	if not t.is_hero() or is_front(t):
		return
	var to: String = t.slot.replace("back", "front")
	var other: Combatant = null
	for c: Combatant in heroes():
		if c.slot == to:
			other = c
	var from: String = t.slot
	t.slot = to
	if other != null:
		other.slot = from
	ev.append({"t": "swap", "target": t.id, "from": from, "to": to, "other": other.id if other != null else ""})


## Drowning Dirge: the faith.json status formula with the action's potency (Faith resists it);
## on a failed resist the hero gains the action's Corruption for this battle.
func _try_corruption(a: Combatant, t: Combatant, act: Dictionary, ev: Array[Dictionary]) -> void:
	var chance: float = rules.status_land_chance(current_faith(t), float(act.get("potency", 0)))
	if _roll() < chance:
		var n: int = int(act["corruption"])
		t.battle_corruption += n
		_status_on(t, "dirge", {"by": a.id, "amount": n}, ev)
		ev.append({"t": "corruption", "target": t.id, "value": t.corruption + t.battle_corruption, "amount": -n})
	else:
		ev.append({"t": "miss", "target": t.id, "status": "dirge"})


func _try_status(a: Combatant, t: Combatant, act: Dictionary, ev: Array[Dictionary]) -> void:
	var s: String = str(act["status"])
	var status_key: String = "dominated" if s == "domination" else s
	if immune_to(t, s):
		ev.append({"t": "miss", "target": t.id, "status": status_key, "immune": true})
		return
	var sd: Dictionary = status_def(status_key)
	if str(sd.get("kind", "")) == "physical":
		_try_physical_status(a, t, status_key, sd, ev, act)
		return
	# faith.json gives the chance to RESIST; the curse lands with 1 − resist.
	var chance: float = rules.status_land_chance(current_faith(t), float(act.get("potency", 0)))
	if _roll() < chance:
		var data: Dictionary = {"turns": int(act.get("turns", 2)), "by": a.id}
		if act.has("pct"):
			data["pct"] = float(act["pct"])
		_status_on(t, status_key, data, ev)
	else:
		ev.append({"t": "miss", "target": t.id, "status": status_key})


## Grasped, ensnared: a fixed chance (Faith does not resist a hand or a net); the victim's next
## turn comes delayPct of its turn later. A second hold while one is on adds no delay.
func _try_physical_status(a: Combatant, t: Combatant, s: String, sd: Dictionary, ev: Array[Dictionary],
		act: Dictionary = {}) -> void:
	# An action's statusChance (Broken Bottle: 30%) stands in for the status's own chance.
	if _roll() >= float(act.get("statusChance", sd.get("chance", 0.0))):
		ev.append({"t": "miss", "target": t.id, "status": s, "quiet": act.has("statusChance")})
		return
	if sd.has("dotPctMaxHp"):
		# Bleeding: no delay; a second cut refreshes the turns, it never stacks.
		var renewed: bool = t.has_status(s)
		t.statuses[s] = {"by": a.id, "turns": int(sd.get("turns", 3)), "pct": float(sd["dotPctMaxHp"])}
		ev.append({"t": "status_on", "target": t.id, "status": s, "renewed": renewed})
		return
	if t.has_status(s):
		# TODO(design): a second grasp or net on a held hero only renews the hold (no more delay).
		t.statuses[s]["by"] = a.id
		ev.append({"t": "status_on", "target": t.id, "status": s, "renewed": true})
		return
	var delay: float = rules.delay(t.speed) * float(sd.get("delayPct", 0)) / 100.0
	t.timer += delay
	_status_on(t, s, {"by": a.id, "delay": delay}, ev)
	ev.append({"t": "delayed", "target": t.id, "amount": delay})


## Ends a delay status early (its source died, or the hero was cut free): the delay comes back.
func _release(t: Combatant, s: String, ev: Array[Dictionary]) -> void:
	if not t.has_status(s):
		return
	var delay: float = float(t.statuses[s].get("delay", 0.0))
	_status_off(t, s, ev)
	if t.alive():
		t.timer = maxf(0.0, t.timer - delay)
		ev.append({"t": "delayed", "target": t.id, "amount": -delay})


# --- hits --------------------------------------------------------------------------------------

func _brace_redirect(a: Combatant, t: Combatant, ev: Array[Dictionary]) -> Combatant:
	if a.is_hero() or not t.has_status("braced"):
		return t
	var g: Combatant = get_c(str(t.statuses["braced"].get("by", "")))
	if g == null or not g.alive() or g == t:
		return t
	_status_off(t, "braced", ev)
	if g.has_status("bracing"):
		_status_off(g, "bracing", ev)
	ev.append({"t": "redirect", "from": t.id, "to": g.id})
	return g


func _physical(a: Combatant, t: Combatant, sk: Dictionary, ev: Array[Dictionary]) -> void:
	if a.woodland and _roll() >= WOODS.accuracy:
		ev.append({"t":"miss","target":t.id,"evaded":true})
		return
	t = _brace_redirect(a, t, ev)
	var type: String = str(sk.get("type", ""))
	var aff: String = BattleRules.affinity(type, t.weak, t.resist)
	var power: float = float(sk.get("power", 1.0))
	if t.unholy and sk.has("vsUndead"):
		power *= float(sk["vsUndead"])
	if bool(sk.get("breaksGuard", false)) and t.has_status("guard"):
		# Sundering Chop: the Guard ends and the blow is not halved.
		_status_off(t, "guard", ev)
		ev.append({"t": "guard_broken", "target": t.id})
	if a.passives.has("gang_up") and gang_hit(a, t):
		power *= 1.0 + float(a.passives["gang_up"].get("bonusPct", 0.0))
		ev.append({"t": "gang_up", "actor": a.id, "target": t.id})
	if a.has_status("another_round"):
		power *= 1.0 + float(a.statuses["another_round"].get("bonus", 0.0))
		_status_off(a, "another_round", ev)
	var variance: float = fixed_variance
	if variance < 0.0:
		var vr: Vector2 = rules.variance_range()
		variance = rng.randf_range(vr.x, vr.y)
	var crit: bool = crits and rng.randf() < rules.crit_chance() * (WOODS.critical if a.woodland else 1.0)
	var dmg: int = rules.physical_damage(a.attack, power, t.defense, variance, rules.affinity_mult(aff),
			rules.crit_mult() if crit else 1.0)
	var dealt := _land(a, t, dmg, aff, crit, false, ev)
	if sk.has("leech") and dealt > 0:
		_heal(a, a, int(dealt * float(sk.leech)), false, ev)


func _holy(a: Combatant, t: Combatant, sk: Dictionary, ev: Array[Dictionary]) -> void:
	if bool(sk.get("onlyUnholy", false)) and not t.unholy:
		ev.append({"t": "no_effect", "target": t.id, "reason": REASON_LIVING})
		return
	var aff: String = BattleRules.affinity("holy", t.weak, t.resist)
	var base: int = rules.magic_damage(float(sk.get("holyBase", 0)), current_faith(t), 0.0, magic_resist_bonus(t))
	var dmg: int = 0 if base <= 0 else maxi(1, int(floor(base * rules.affinity_mult(aff))))
	_land(a, t, dmg, aff, false, true, ev)


func _enemy_magic(a: Combatant, t: Combatant, act: Dictionary, ev: Array[Dictionary]) -> void:
	t = _brace_redirect(a, t, ev)
	var dmg: int = rules.magic_damage(float(act.get("base", 0)), current_faith(t), float(act.get("pierce", 0.0)),
			magic_resist_bonus(t))
	var dealt: int = _land(a, t, dmg, "normal", false, false, ev)
	if bool(act.get("tether", false)) and dealt > 0 and a.alive():
		_heal(a, a, dealt, false, ev)
	var steal: int = int(act.get("stealsFaith", 0))
	if steal > 0 and t.alive():
		if not rules.passive(t.def_id, "unwavering").is_empty():
			ev.append({"t": "miss", "target": t.id, "status": "faith", "immune": true})
		else:
			var n: int = mini(steal, current_faith(t))
			if n > 0:
				t.drained_by[a.id] = int(t.drained_by.get(a.id, 0)) + n
				a.stolen[t.id] = int(a.stolen.get(t.id, 0)) + n
				ev.append({"t": "faith_lost", "target": t.id, "amount": n, "by": a.id})


## Guard, Last Sacrament, HP and death. Returns the damage dealt.
func _land(a: Combatant, t: Combatant, dmg: int, aff: String, crit: bool, holy: bool, ev: Array[Dictionary]) -> int:
	if t.has_status("guard") and dmg > 0:
		dmg = maxi(1, int(floor(dmg * float(rules.balance.get("guard", {}).get("damageMult", 0.5)))))
	if a != null and not a.is_hero() and t.is_hero() and dmg > 0:
		hits_log.append({"by": a.id, "target": t.id, "turn": turn_count})
	var source: String = a.id if a != null else ""
	return _apply_damage(t, dmg, aff, crit, source, ev, holy)


func _apply_damage(t: Combatant, dmg: int, aff: String, crit: bool, source: String,
		ev: Array[Dictionary], holy: bool = false) -> int:
	if dmg >= t.hp and t.has_status("sacrament"):
		var sac: Dictionary = t.statuses["sacrament"]
		var priest: Combatant = get_c(str(sac.get("by", "")))
		_status_off(t, "sacrament", ev)
		var share: int = int(floor(dmg * float(sac.get("pct", 0.2))))
		var dealt: int = t.hp - 1
		t.hp = 1
		ev.append({"t": "damage", "target": t.id, "amount": dmg, "aff": aff, "crit": crit, "holy": holy,
				"hp": t.hp, "by": source, "killed": false})
		ev.append({"t": "spared", "target": t.id, "by": sac.get("by", "")})
		if priest != null and priest.alive() and priest != t and share > 0:
			_apply_damage(priest, share, "normal", false, "sacrament", ev)
			_earn_devotion(priest, "take_hit_for_ally", ev)
		_after_hit(t, ev)
		return dealt
	var dealt2: int = mini(dmg, t.hp)
	t.hp = maxi(0, t.hp - dmg)
	ev.append({"t": "damage", "target": t.id, "amount": dmg, "aff": aff, "crit": crit, "holy": holy,
			"hp": t.hp, "by": source, "killed": t.hp <= 0})
	if t.hp <= 0:
		_die(t, ev)
	elif dmg > 0:
		# TODO(design): a hit fully resisted (0 damage at 100% magic resistance) does not count as
		# a hit taken, so it earns no resource.
		_after_hit(t, ev)
	return dealt2


func _after_hit(t: Combatant, ev: Array[Dictionary]) -> void:
	if t.is_hero():
		var g: int = int(rules.resource_def(t.def_id).get("gain", {}).get("hitTaken", 0))
		if g > 0:
			_gain_res(t, g, ev)


func _die(t: Combatant, ev: Array[Dictionary]) -> void:
	for s: String in t.statuses.keys():
		_status_off(t, s, ev)
	ev.append({"t": "death", "target": t.id})
	if not t.is_hero():
		_last_gone = "died"
		enemy_defeated.emit(t)
	if not t.loot.is_empty():
		ev.append({"t": "recovered", "target": t.id, "items": _return_loot(t)})
	# Soul Drain: kill the drainer and all the stolen Faith returns.
	for hid: String in t.stolen.keys():
		var h: Combatant = get_c(hid)
		if h != null:
			var n: int = int(h.drained_by.get(t.id, 0))
			h.drained_by.erase(t.id)
			if n > 0:
				ev.append({"t": "faith_return", "target": h.id, "amount": n})
	t.stolen.clear()
	_clear_aim(t, ev)
	for c: Combatant in combatants:
		if c.has_status("braced") and str(c.statuses["braced"].get("by", "")) == t.id:
			_status_off(c, "braced", ev)
		# The hands let go when the Drowned that grasped dies.
		if c.has_status("grasped") and str(c.statuses["grasped"].get("by", "")) == t.id \
				and status_def("grasped").get("endsWhen", []).has("source_dies"):
			_release(c, "grasped", ev)


func _heal(a: Combatant, t: Combatant, amount: int, holy: bool, ev: Array[Dictionary]) -> void:
	if not t.alive():
		return
	var band: Dictionary = rules.corruption_band(t.corruption + t.battle_corruption)
	if holy and band.has("holyHealingMult"):
		amount = int(floor(amount * float(band["holyHealingMult"])))
	var before: int = t.hp
	t.hp = mini(t.max_hp, t.hp + amount)
	ev.append({"t": "heal", "target": t.id, "amount": t.hp - before, "hp": t.hp, "by": a.id})


func _gain_res(c: Combatant, n: int, ev: Array[Dictionary]) -> void:
	if c.res_id.is_empty():
		return
	var before: int = c.res
	c.res = clampi(c.res + n, 0, c.res_max)
	if c.res != before:
		ev.append({"t": "res", "who": c.id, "res": c.res_id, "value": c.res})


## Devotion comes only from deeds, and not at all below 5 Faith (Doubt).
func _earn_devotion(c: Combatant, deed: String, ev: Array[Dictionary]) -> void:
	if c.res_id != "devotion":
		return
	var doubt: Dictionary = rules.passive(c.def_id, "doubt")
	if not doubt.is_empty() and current_faith(c) < int(doubt.get("noDevotionBelowFaith", 0)):
		ev.append({"t": "miss", "target": c.id, "status": "devotion", "doubt": true})
		return
	_gain_res(c, rules.devotion_earn(deed), ev)


func _status_on(c: Combatant, s: String, data: Dictionary, ev: Array[Dictionary]) -> void:
	c.statuses[s] = data.duplicate()
	ev.append({"t": "status_on", "target": c.id, "status": s})
	if s == "stunned" or s == "dominated":
		_break_flee(c, s, ev)
		_break_windup(c, s, ev)


func _status_off(c: Combatant, s: String, ev: Array[Dictionary]) -> void:
	if c.statuses.erase(s):
		ev.append({"t": "status_off", "target": c.id, "status": s})


func _roll() -> float:
	return fixed_roll if fixed_roll >= 0.0 else rng.randf()


func _check_outcome(ev: Array[Dictionary]) -> void:
	if not outcome.is_empty():
		return
	if enemies(true).is_empty():
		# The field is empty. When the last one ran (Smoke and Run), the battle ends without
		# a victory: "The Thief escaped". EXP only for the fallen (not the escaped or spared).
		outcome = "escaped" if _last_gone == "escaped" else "win"
		if _last_gone == "ran" or _last_gone == "sent_home":
			# The last townsman ran or was sent home: "The crowd scatters." No fanfare.
			outcome = OUTCOME_SCATTERED
		end_battle(ev)
		xp_total = 0
		for e: Combatant in enemies():
			if e.left.is_empty():
				xp_total += e.xp
		ev.append({"t": "outcome", "outcome": outcome, "xp": xp_total})
	elif heroes(true).is_empty():
		outcome = "lose"
		end_battle(ev)
		ev.append({"t": "outcome", "outcome": "lose"})


# --- AI ------------------------------------------------------------------------------------------

## The AI's command for an enemy or a dominated hero: {skill, targets}.
func decide(a: Combatant) -> Dictionary:
	if a.is_hero():
		var others: Array[Combatant] = []
		for h: Combatant in heroes(true):
			if h != a:
				others.append(h)
		if others.is_empty():
			return {"skill": "attack", "targets": []}
		return {"skill": "attack", "targets": [others[rng.randi_range(0, others.size() - 1)].id]}
	return EnemyAI.choose(self, a)


# --- after the battle --------------------------------------------------------------------------

## Writes HP, Corruption and items back to GameState-shaped data.
## A won battle's rewards: HP, Corruption and items written back, then the battle EXP to
## every hero (knocked-out ones too, who stay at the 1 HP write_back leaves them). Returns
## Progression.add_xp's result per hero, for the victory and level-up panels.
func finish_victory(party: Dictionary, inv: Dictionary) -> Array[Dictionary]:
	var down: Array = []
	for c: Combatant in heroes():
		if not c.alive():
			down.append(c.id)
	write_back(party, inv)
	var results := progression.award_victory(party, xp_total, down)
	if Progression.anyone_levelled(results):
		var updated := BattleState.for_party(party)
		for result: Dictionary in results:
			if result.restored:
				var c := get_c(result.hero)
				if c != null:
					c.level = result.to
					c.max_hp = updated.get_c(c.id).max_hp
					c.hp = c.max_hp
	return results


func write_back(party: Dictionary, inv: Dictionary) -> void:
	for c: Combatant in heroes():
		if not party.has(c.id):
			continue
		var e: Dictionary = party[c.id]
		# TODO(design): a hero who fell in a won battle gets up with 1 HP.
		var hp: int = maxi(1, c.hp)
		e["hp"] = -1 if hp >= c.max_hp-c.vital_bonus else hp
		if e.hp == -1 or c.hp <= 0:
			e.erase("walk_distance")
		e["corruption"] = clampi(c.corruption + c.battle_corruption, 0, 100)
	inv.clear()
	for k: String in inventory:
		if int(inventory[k]) > 0:
			inv[k] = int(inventory[k])
