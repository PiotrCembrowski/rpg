extends Node
## Run from the project directory with a real display and the debug editor binary.
## godot --windowed --resolution 1280x720 -- --drive=res://tests/tools/profile_visuals.gd
const SAMPLES := 60


func _ready() -> void:
	SaveService.dir = "user://visual_profile"
	DirAccess.make_dir_recursive_absolute(SaveService.dir)
	await get_tree().create_timer(0.65).timeout
	Router.instant = true
	Settings.window_mode = "windowed"
	Settings.pixel_scale = "auto"
	Settings.ambient_motion = "full"
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280,720)
	GameState.reset()
	print(RenderingServer.get_video_adapter_name())
	await measure("square", {"scene":"chapel_square"})
	await measure("street", {"scene":"ashford","spawn":"start"})
	await measure("world", {"world":{"spawn":"ashford_gate_east"}})
	await measure("crypt", {"scene":"undercroft"})
	await measure("battle", {"battle":{"arena":"graveyard","enemies":["zombie","skeleton","zombie"]},"active":"aldric"})
	get_tree().quit()


func measure(id: String, target: Dictionary) -> void:
	await Router.go(target)
	for mode: String in Settings.GRAPHICS:
		Settings.graphics = mode
		Settings.changed.emit()
		for i: int in 15:
			await RenderingServer.frame_post_draw
		var calls := 0.0
		var start := Time.get_ticks_usec()
		for i: int in SAMPLES:
			await RenderingServer.frame_post_draw
			calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var fps := SAMPLES * 1000000.0 / (Time.get_ticks_usec() - start)
		print("PROFILE %s %s %s %.1f FPS %.1f draws" % [id,mode,get_window().size,fps,calls/SAMPLES])
