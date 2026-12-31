class_name PlaceTargets
extends RefCounted
## Converts a saved GameState.location into a Router target and back, and builds the
## targets of exits onto the world map (world2.json spawns).

## Old world-map node ids (world.json, saves before the explorable map) → world2 spawns.
const LEGACY_WORLD_SPAWNS: Dictionary[String, String] = {
	"ashford": "ashford_gate_east",
	"saint_jude": "undercroft_stairs",
	"undercroft": "undercroft_stairs",
	"morlaine": "morlaine_gate",
}
const DEFAULT_WORLD_SPAWN: String = "ashford_gate_east"


static func from_location(loc: Dictionary) -> Dictionary:
	var kind: String = str(loc.get("kind", ""))
	var p: Variant = loc.get("position")
	match kind:
		"shop":
			return {"shop":loc.shop,"back":loc.back,"feet":loc.feet}
		"campaign":
			if loc.get("area","") == "ending":
				return {"campaign":"ending"}
			# Older chapter saves had no return point. Resume on the street.
			return loc.get("return_to",{"scene":"ashford","spawn":"gate_east"})
		"flat", "baked":
			var t: Dictionary = {"scene": str(loc.get("scene_id", ""))}
			if p is Vector3:
				t["position"] = [p.x, p.y, p.z]
			elif p is Vector2:
				t["position"] = [p.x, p.y]
			if loc.has("manor_node"):
				t["manor"] = loc["manor_node"]
			return t
		"world":
			if loc.get("world") is Dictionary:
				return {"world": (loc["world"] as Dictionary).duplicate(true)}
			return {"world": {"spawn": legacy_spawn(str(loc.get("world_node", "ashford")))}}
		"manor":
			var m: Dictionary = {"manor": str(loc.get("manor_node", "E1"))}
			if p is Vector2:
				m["position"] = [p.x, p.y]
			return m
	# TODO(design): a save without a place starts at Ashford's chapel square.
	return {"scene": "chapel_square"}


## The world2 spawn standing in for an old world-map node.
static func legacy_spawn(node_id: String) -> String:
	return LEGACY_WORLD_SPAWNS.get(node_id, DEFAULT_WORLD_SPAWN)


## The target of an exit with "to": "world": {"world": {"spawn": worldSpawn}}.
static func world_exit(d: Dictionary) -> Dictionary:
	return {"world": {"spawn": str(d.get("worldSpawn", DEFAULT_WORLD_SPAWN))}}


## The world spawn a road out of a place leads to: the location's returnSpawn.
static func return_spawn(location_id: String) -> String:
	var l: Dictionary = World2Rules.location(Data.doc("world2"), location_id)
	return str(l.get("returnSpawn", legacy_spawn(location_id)))


## Validation of an exit onto the world map: worldSpawn names a world2.json spawn.
static func check_world_spawn(c: DataCheck, e: Dictionary, f: String) -> void:
	var s: String = c.str_of(e, "worldSpawn", f)
	if not s.is_empty() and not Data.doc("world2").get("spawns", {}).has(s):
		c.fail(f + ".worldSpawn", "unknown world2 spawn " + s)
