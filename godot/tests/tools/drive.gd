extends SceneTree
## Dev driver: runs a JSON list of steps against the real game under xvfb.
##   godot --path . --resolution 1920x1080 -s res://tests/tools/drive.gd -- --steps=<file.json>
## Steps: {"go": target}, {"wait": frames}, {"secs": s}, {"press": action}, {"hold": action, "secs": s},
## {"key": "KEY_X"}, {"click": [x, y]}, {"move_mouse": [x, y]}, {"capture": name}, {"eval": "expr"},
## {"print": "expr"}, {"state": {...}} (flags/time/quest like capture mode), {"instant": true},
## {"wait_until": "expr", "timeout": s}, {"ensure_title": true} (open the title if no place is loaded),
## here() / prop(name) in expressions: the current place's name / a property, null-safe.
## {"click_stage": [x, y]} (stage pixels of the current place), {"click_exit": "exit_id"}, {"fps": label}.



func _initialize() -> void:
	var runner: Node = (load("res://tests/tools/drive_runner.gd") as GDScript).new()
	runner.name = "DriveRunner"
	root.add_child.call_deferred(runner)
