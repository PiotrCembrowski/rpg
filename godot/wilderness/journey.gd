extends World2Rules.EncounterClock
## Save walking progress and formation history separately from ambient FX randomness.
const CONFIG = preload("balance.tres")
const RECOVERY = preload("res://recovery/recovery.tres")
var balance := CONFIG
var memory: Dictionary
var random := RandomNumberGenerator.new()


func _init(saved: Dictionary, initial_seed: int) -> void:
	super(RECOVERY.step_distance)
	memory = saved
	random.seed = initial_seed
	if memory.has("rng"):
		# A string keeps all 64 bits intact through JSON.
		random.state = int(memory.rng)
	walked = fposmod(float(memory.get("walked",0)),every)


func save_state() -> void:
	memory.rng = str(random.state)
	memory.walked = walked


func protected() -> bool:
	return int(memory.get("steps",0)) < balance.minimum_safe_steps


func pace(steps: int) -> float:
	var since := steps-balance.minimum_safe_steps
	if since<=0:
		return 0.0
	if since<=40:
		return 0.75
	if steps<=150:
		return 1.0
	return 1.25 if steps<=200 else 1.5


func risk(data: Dictionary, region: Dictionary, code: int, zone: bool, hour: float, rate: float) -> float:
	var danger := int(region.get("danger",0))
	if danger<=0 or rate<=0:
		return 0.0
	var base := World2Rules.water_chance(data,danger,code,zone,World2Rules.is_night(data,hour))
	var phase := "morning" if fposmod(hour,24)>=6 and fposmod(hour,24)<10 else TimeOfDay.phase(hour)
	var factor := float(balance.time_factors.get(phase,1))*float(balance.region_factors.get(region.get("id",""),1))
	factor *= float(balance.terrain_factors.get(World2Rules.terrain_name(code),1))
	# Existing terrain probabilities are per 48 ground units. Convert survival
	# probability to one actual healing step, applying the multiplier once.
	var exposure := every/float(data.encounters.rollEveryUnits)*factor*rate*balance.encounter_frequency_multiplier
	return 1.0-pow(1.0-base,maxf(0,exposure)) if exposure>0 else 0.0


func travel(distance: float, probability: float, hostile: bool) -> bool:
	if distance<=0 or not is_finite(distance):
		return false
	walked += distance
	while walked+0.0002>=every:
		walked = maxf(0,walked-every)
		var steps := int(memory.get("steps",0))+1
		memory.steps = steps
		var weight := pace(steps)
		if probability<=0 or weight<=0:
			continue
		# Each eligible step contributes its own hazard, even across a terrain change.
		memory.hazard = 1-(1-float(memory.get("hazard",0)))*pow(1-probability,weight)
		memory.check = int(memory.get("check",0))+1
		var forced := hostile and steps>=balance.maximum_encounter_free_steps
		if forced or memory.check>=balance.encounter_check_interval_steps:
			var hit: bool = forced or random.randf()<memory.hazard
			memory.hazard = 0.0
			memory.check = 0
			if hit:
				walked = 0
				save_state()
				return true
	save_state()
	return false


static func signature(group: Array) -> String:
	var sorted := group.duplicate()
	sorted.sort()
	return " ".join(sorted)


func remember(group: Array) -> void:
	var key := signature(group)
	memory.repeat = int(memory.get("repeat",0))+1 if memory.get("last")==key else 1
	memory.last = key
	save_state()


func choose(options: Array, weights: Array) -> Array:
	var choices := PackedFloat32Array(weights)
	if int(memory.get("repeat",0))>=1:
		var allowed := choices.duplicate()
		var any := false
		for i in options.size():
			if signature(options[i])==memory.last:
				allowed[i] *= 0.35 if memory.repeat==1 else 0.0
			elif allowed[i]>0:
				any = true
		if any:
			choices = allowed
	return options[random.rand_weighted(choices)]


func pool(forms: Array, night: bool) -> Array:
	var weights := []
	for form: Array in forms:
		weights.append(1.8 if night and form.has("wraith") else 1.0)
	return choose(forms,weights)


func forest(level: int, danger: int, night: bool) -> Array:
	var tier := 0 if level<3 else (1 if level<5 else (2 if level<8 else (3 if level<11 else 4)))
	var low := clampi(balance.min_size[tier],1,4)
	var high := clampi(balance.max_size[tier],low,4)
	var options := []
	var weights := []
	var table := balance.groups.duplicate()
	for key in balance.rare_groups:
		table[key] = balance.rare_weight
	for key: String in table:
		var group := Array(key.split(" ",false))
		if group.size()<low or group.size()>high or table[key]<=0:
			continue
		if group.has("bandit_crossbow") and level<balance.ranged_from_level:
			continue
		if group.has("revenant") and (level<11 or danger<2):
			continue
		if group.has("wraith") and level<3:
			continue
		var weight := float(table[key])
		if night:
			weight *= 0.65 if group.has("bandit") else (2.5 if group.has("wraith") else 1.6)
		if group.size()==high:
			weight *= [0.6,1.0,1.4][clampi(danger,1,3)-1]
		options.append(group)
		weights.append(weight)
	return choose(options,weights) if not options.is_empty() else ["skeleton"]
