extends Resource
## Balance only. Per-expedition counters live in GameState.wilderness.
@export_group("Travel")
@export_range(0,20,0.01) var encounter_frequency_multiplier := 4.4
@export_range(1,100) var encounter_check_interval_steps := 1
@export_range(0,200) var minimum_safe_steps := 20
@export_range(1,1000) var maximum_encounter_free_steps := 250
@export var time_factors := {"morning":0.9,"day":1.0,"dusk":1.15,"night":1.35,"midnight":1.5}
@export var terrain_factors := {"forest":1.0,"road":1.0,"open":1.0,"paved":1.0,"marsh":1.0,"mountain":3.5}
@export var region_factors := {"splitwood":1.0,"whispering":1.0,"hollow_ridge":1.0}
@export_group("Woodland parties")
@export var wooded_regions := ["whispering","splitwood"]
@export var min_size := [1,2,2,3,3]
@export var max_size := [2,3,4,4,4]
@export var rare_weight := 3.0
@export var groups := {
	"bandit":15,"bandit bandit":25,"bandit bandit bandit":10,
	"bandit bandit_crossbow":4,"bandit bandit bandit_crossbow":4,
	"skeleton skeleton":10,"skeleton zombie":8,"zombie zombie skeleton":8,
	"skeleton skeleton ghoul":5,"bandit bandit bandit bandit_crossbow":3,
	"skeleton zombie zombie ghoul":5}
@export var rare_groups := ["wraith","skeleton wraith","skeleton ghoul wraith","ghoul skeleton wraith revenant"]
@export_group("Wilderness reinforcements")
@export var ranged_from_level := 5
@export var full_group_from_level := 8
@export var early_road_groups := [["bandit"],["bandit","bandit"]]
@export var early_water_groups := [["drowned"],["drowned","skeleton"]]
@export_group("Ordinary woodland bandits")
@export_range(0.1,2,0.01) var health := 0.85
@export_range(0.1,2,0.01) var damage := 0.85
@export_range(0.1,2,0.01) var armor := 0.9
@export_range(0.1,2,0.01) var attack_speed := 0.95
@export_range(0,1,0.01) var accuracy := 0.95
@export_range(0,2,0.01) var critical := 0.8
@export var windup_delay := 1.12
@export var miss_delay := 1.18
@export var spacing := 0.12


func bandit_overrides(definitions: Dictionary) -> Dictionary:
	var result := {}
	for id in ["bandit","bandit_crossbow"]:
		var base: Dictionary = definitions[id]
		result[id] = {"woodland":true,"hp":maxi(1,roundi(base.hp*health)),
			"attack":roundi(base.attack*damage),"defense":roundi(base.defense*armor),
			"speed":base.speed*attack_speed}
	return result
