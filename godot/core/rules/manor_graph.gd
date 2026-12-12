class_name ManorGraph
extends RefCounted
## Morlaine House as a graph (filled in at M4).


static func scene_for(node_id: String) -> String:
	for id: String in Data.scene_ids("flat"):
		if str(Data.scene_entry(id).get("manorNode", "")) == node_id:
			return id
	return ""
