extends Node
## Opt-in sweep of all pairs, including both directions. Run from godot/
## godot --headless -- --drive=res://tests/tools/profile_routes.gd

func _ready() -> void:
	SaveService.dir = "user://atlas_profile"
	DirAccess.make_dir_recursive_absolute(SaveService.dir)
	await get_tree().create_timer(0.65).timeout
	Router.instant = true
	GameState.reset()
	Debug.encounters_off = true
	await Router.go({"world":{"spawn":"ashford_gate_east"}})
	var scene: WorldScene = Router.current
	var times: Array[float] = []
	var failed := 0
	for origin: Dictionary in scene.locations:
		for destination: Dictionary in scene.locations:
			if origin.id == destination.id:
				continue
			var at := scene.arrival_point(origin)
			var end := scene.arrival_point(destination)
			var start := Time.get_ticks_usec()
			var legs := scene.grid.weighted_path(at,end,scene.body_radius)
			times.append((Time.get_ticks_usec()-start)/1000.0)
			for next: Vector2 in legs:
				if not scene.grid.segment_free(at,next,scene.body_radius):
					break
				at = next
			if at.distance_to(end) >= 0.001:
				push_error("Blocked route from %s to %s" % [origin.id,destination.id])
				failed += 1
	times.sort()
	print("%d/%d routes passed. Search time in ms, median %.2f, max %.2f" % [
		times.size()-failed,times.size(),times[times.size()/2],times[-1]])
	get_tree().quit(1 if failed else 0)
