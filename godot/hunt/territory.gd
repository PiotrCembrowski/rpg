class_name HuntTerritory
extends Resource

@export var id: String
@export var title: String
@export var arena: String
@export var center: Vector2
## Stable save keys, each with a species and world-space starting point.
@export var residents: Dictionary
@export var patrol_radius := 35.0
@export var sight := {"skeleton":105.0,"zombie":88.0,"drowned":100.0}
@export var assist_range := 175.0
@export var leash := 181.0
@export var peaceful_role := "watchman"


func survivors(gs: Node) -> Array:
	var dead: Dictionary = gs.flags.get("ashford_fallen", {})
	return residents.keys().filter(func(uid): return not dead.has(uid))


func count(gs: Node) -> String:
	return "%d/%d" % [residents.size()-survivors(gs).size(), residents.size()]
