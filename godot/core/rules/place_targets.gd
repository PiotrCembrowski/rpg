class_name PlaceTargets
extends RefCounted
## Converts a saved GameState.location into a Router target and back.


static func from_location(loc: Dictionary) -> Dictionary:
	var kind: String = str(loc.get("kind", ""))
	var p: Variant = loc.get("position")
	match kind:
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
			return {"world": str(loc.get("world_node", "ashford"))}
		"manor":
			var m: Dictionary = {"manor": str(loc.get("manor_node", "E1"))}
			if p is Vector2:
				m["position"] = [p.x, p.y]
			return m
	# TODO(design): a save without a place starts at Ashford's chapel square.
	return {"scene": "chapel_square"}
