class_name HumanRules
extends RefCounted
## Bandits on the world-map roads (world2.json encounters.bandits) and hooligan gangs in
## Ashford at night (town_hooligans.json): when they come, who comes, and what a battle with
## townsfolk leaves behind (the counters for Aldric's arc). Pure rules over GameState-like
## values; WorldScene, BakedScene and the battle call these.

const FLAG_GONE: String = "hooligans_gone_tonight"
## Hooks for Aldric's arc: townsmen sent home (Lord's Command, a talk, Lose Heart) or killed.
## TODO(design): Aldric's arc reads these (and the Thief's thief_spared / thief_killed); no Faith
## or Corruption change yet.
const COUNT_SENT_HOME: String = "townsfolk_sent_home"
const COUNT_KILLED: String = "townsfolk_killed"
const TOWNSFOLK: String = "townsfolk"


static func town_cfg() -> Dictionary:
	return Data.doc("town_hooligans")


# --- bandits on the roads ---------------------------------------------------------------------

## encounters.bandits of world2.json.
static func bandits(d: Dictionary) -> Dictionary:
	return d.get("encounters", {}).get("bandits", {})


## A road or paved cell (roadTerrains).
static func on_road(d: Dictionary, terrain_code: int) -> bool:
	return (bandits(d).get("roadTerrains", ["road", "paved"]) as Array).has(World2Rules.terrain_name(terrain_code))


## Bandits may come here: on a road (when onRoadOnly), in a region not in noRegions, danger ≥ 1.
static func bandits_allowed(d: Dictionary, region: Dictionary, terrain_code: int) -> bool:
	var b: Dictionary = bandits(d)
	if b.is_empty():
		return false
	if bool(b.get("onRoadOnly", true)) and not on_road(d, terrain_code):
		return false
	if (b.get("noRegions", []) as Array).has(str(region.get("id", ""))):
		return false
	return int(region.get("danger", 0)) >= 1


## The bandit share of fights at this time of day (share[phase]; 0 when not listed).
static func share(d: Dictionary, phase: String) -> float:
	return float(bandits(d).get("share", {}).get(phase, 0.0))


## A fight that is not a drowned one: "bandits" with probability share[phase] where bandits are
## allowed, else "region" (the usual pool).
static func pool_choice(d: Dictionary, region: Dictionary, terrain_code: int, phase: String, roll: float) -> String:
	if bandits_allowed(d, region, terrain_code) and roll < share(d, phase):
		return "bandits"
	return "region"


## A bandit group from pools[danger], danger clamped to 1–3.
static func pick_bandits(d: Dictionary, danger: int, rng: RandomNumberGenerator) -> Array:
	var forms: Array = bandits(d).get("pools", {}).get(str(clampi(danger, 1, 3)), [])
	return forms[rng.randi_range(0, forms.size() - 1)] if not forms.is_empty() else []


static func intro(d: Dictionary, rng: RandomNumberGenerator) -> String:
	var lines: Array = bandits(d).get("intro", [])
	return str(lines[rng.randi_range(0, lines.size() - 1)]) if not lines.is_empty() else ""


## The arena id for a road fight ("road"; BattleStage falls back to the graveyard until it exists).
static func arena(d: Dictionary) -> String:
	return str(bandits(d).get("arena", {}).get("id", "graveyard"))


# --- hooligans in Ashford -----------------------------------------------------------------------

## The gang stands outside the tavern: Ashford, at night or midnight, after the prologue, from
## fromNight on, not again on a night that already ended with them.
static func can_appear(scene_id: String, hours: float, flags: Dictionary, c: Dictionary = {}) -> bool:
	if c.is_empty():
		c = town_cfg()
	if scene_id != str(c.get("scene", "ashford")):
		return false
	var ap: Dictionary = c.get("appears", {})
	if not (ap.get("timeOfDay", []) as Array).has(TimeOfDay.phase(hours)):
		return false
	if not ThiefRules._truthy(flags.get(str(ap.get("afterFlag", "prologue_done")), false)):
		return false
	if ThiefRules.night_index(flags) < int(ap.get("fromNight", 2)):
		return false
	return not ThiefRules._truthy(flags.get(str(ap.get("notWhileFlag", FLAG_GONE)), false))


## The gang for a night (gangByNight): an exact night's list, or for "N+" (that night and later) a
## random one of its lists. Nights before the first key: [].
static func gang_for_night(night: int, rng: RandomNumberGenerator, c: Dictionary = {}) -> Array:
	if c.is_empty():
		c = town_cfg()
	var g: Dictionary = c.get("gangByNight", {})
	if g.has(str(night)):
		return g[str(night)]
	var best: int = 0
	var opts: Array = []
	for k: String in g:
		if k.ends_with("+") and int(k.trim_suffix("+")) <= night and int(k.trim_suffix("+")) >= best:
			best = int(k.trim_suffix("+"))
			opts = g[k]
	if opts.is_empty():
		return []
	return opts[rng.randi_range(0, opts.size() - 1)]


## What the gang does about Aldric at `dist` world units: "charge" (within chargeUnits, or
## running within chargeIfRunningWithin), "warn" (within warnUnits: a bark), or "".
static func approach(dist: float, running: bool, c: Dictionary = {}) -> String:
	if c.is_empty():
		c = town_cfg()
	var r: Dictionary = c.get("radii", {})
	if dist <= float(r.get("chargeUnits", 112)):
		return "charge"
	if running and dist <= float(c.get("chargeIfRunningWithin", r.get("warnUnits", 192))):
		return "charge"
	if dist <= float(r.get("warnUnits", 192)):
		return "warn"
	return ""


static func can_talk(dist: float, c: Dictionary = {}) -> bool:
	if c.is_empty():
		c = town_cfg()
	return dist <= float(c.get("radii", {}).get("talkUnits", 192))


## "Go home": a gang with a member listed in the choice's unlessMember (the brawler) refuses.
static func refuses(gang: Array, c: Dictionary = {}) -> bool:
	if c.is_empty():
		c = town_cfg()
	for ch: Dictionary in c.get("talk", {}).get("choices", []):
		if str(ch.get("result", "")) == "sent_home" and ch.has("unlessMember"):
			return gang.has(str(ch["unlessMember"]))
	return false


## The gang went home after a talk: every member counts as sent home; gone for the night.
static func talked_home(gs: Node, n: int) -> void:
	gs.flags[COUNT_SENT_HOME] = int(gs.flags.get(COUNT_SENT_HOME, 0)) + n
	gs.flags[FLAG_GONE] = true
	gs.changed.emit()


## 06:00 ends the night: the gang may stand outside the tavern again the next night.
static func on_time_passed(flags: Dictionary, before: float, h: float) -> void:
	if ThiefRules.dawns_between(before, h) > 0:
		flags.erase(FLAG_GONE)


# --- after a battle -------------------------------------------------------------------------------

## Counts the townsfolk in a finished battle: sent home (Lord's Command) and runners (Lose Heart)
## in townsfolk_sent_home, the dead in townsfolk_killed; a fight with townsfolk ends the gang's
## night. Returns {sent_home, killed}.
static func after_battle(state: BattleState, gs: Node) -> Dictionary:
	var sent: int = 0
	var killed: int = 0
	var any: bool = false
	for e: Combatant in state.enemies():
		if not e.has_tag(TOWNSFOLK):
			continue
		any = true
		if e.left == "sent_home" or e.left == "ran":
			sent += 1
		elif e.left.is_empty() and e.hp <= 0:
			killed += 1
	if not any:
		return {"sent_home": 0, "killed": 0}
	var flags: Dictionary = gs.flags
	flags[FLAG_GONE] = true
	if sent > 0:
		flags[COUNT_SENT_HOME] = int(flags.get(COUNT_SENT_HOME, 0)) + sent
	if killed > 0:
		flags[COUNT_KILLED] = int(flags.get(COUNT_KILLED, 0)) + killed
	gs.changed.emit()
	return {"sent_home": sent, "killed": killed}
