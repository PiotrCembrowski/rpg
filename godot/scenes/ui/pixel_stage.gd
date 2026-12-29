class_name PixelStage
extends Control
## Stable logical stage for camera and picking. Graded scenes fill the canvas on Auto.
## Painted stages can render at higher resolution independently of their input grid.

@export var stage_size: Vector2i = Vector2i(640, 360)
@export var stage_clear: Color = Color("#050505")

@export var look: ShaderMaterial = preload("res://scenes/fx/nocturne.tres")

var grade: ShaderMaterial
var weather: Weather
var painted := false
var _time := 0.0
var viewport: SubViewport
var display: TextureRect
var _scale: int = 1
var _rect: Rect2 = Rect2()


func _init(size_px: Vector2i = Vector2i(640, 360)) -> void:
	stage_size = size_px
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.size = stage_size
	viewport.transparent_bg = false
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.snap_2d_transforms_to_pixel = true
	viewport.snap_2d_vertices_to_pixel = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	viewport.gui_disable_input = true
	add_child(viewport)
	var bg := ColorRect.new()
	bg.name = "StageClear"
	bg.color = stage_clear
	bg.size = Vector2(stage_size)
	bg.z_index = -4000
	viewport.add_child(bg)
	display = TextureRect.new()
	display.name = "Display"
	display.texture = viewport.get_texture()
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(display)


func _ready() -> void:
	(viewport.get_child(0) as ColorRect).color = stage_clear
	viewport.size = stage_size
	get_tree().root.size_changed.connect(relayout)
	if Engine.has_singleton("Settings") or has_node("/root/Settings"):
		get_node("/root/Settings").changed.connect(relayout)
	relayout()


func add_to_stage(n: Node) -> void:
	viewport.add_child(n)


func relayout() -> void:
	var win: Window = get_tree().root
	var phys: Vector2i = win.size
	var max_s: int = 1000
	if has_node("/root/Settings"):
		max_s = get_node("/root/Settings").max_scale
	var l: Dictionary = PixelScale.layout(phys, stage_size, max_s)
	_scale = l["scale"]
	var xf: Transform2D = win.get_final_transform()
	if xf.get_scale().x <= 0.0 or DisplayServer.get_name() == "headless":
		xf = PixelScale.canvas_transform(phys)
	_rect = PixelScale.canvas_rect(phys, stage_size, max_s, xf)
	if grade and max_s == 1000:
		# Automatic mode fills the design canvas even at fractional display scales.
		_rect = Rect2(Vector2.ZERO,PixelScale.DESIGN)
	display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if l["fit"] or grade else CanvasItem.TEXTURE_FILTER_NEAREST
	display.position = _rect.position - global_position
	display.size = _rect.size
	# Brightness (Settings, 0–100, ±25 %) tints only the game view, never the UI layered above.
	var b: float = get_node("/root/Settings").brightness_mult() if has_node("/root/Settings") else 1.0
	display.self_modulate = Color(b, b, b, 1.0)
	if grade:
		_configure()


func illuminate(scene: String, high_resolution := false) -> void:
	painted = high_resolution
	grade = look.duplicate()
	display.material = grade
	weather = Weather.new()
	weather.scene = scene
	display.add_child(weather)
	if scene in ["world2","ashford","forest","lakeshore","graveyard"]:
		grade.set_shader_parameter("fog",0.30)
		grade.set_shader_parameter("mist_color",Color("#789a9f"))
	elif scene == "manor_bedroom":
		grade.set_shader_parameter("mist_color",Color("#ab6373"))
	elif scene == "title":
		grade.set_shader_parameter("fog",0.09)
		grade.set_shader_parameter("rays",0.0)
	elif scene == "undercroft" or scene.begins_with("B"):
		grade.set_shader_parameter("mist_color",Color("#6cc3a4"))
	grade.set_shader_parameter("patina",0.0 if painted else 1.0)
	relayout()


func _configure() -> void:
	var high := Settings.graphics == "high"
	var moving := 0.0 if Fx.capture_mode else Settings.motion_level
	grade.set_shader_parameter("enhanced",high)
	grade.set_shader_parameter("motion",moving)
	weather.visible = high and moving == 1.0
	weather.scale = display.size/Vector2(640,360)
	set_process(high and moving > 0.0)
	# Scale the render target, never the navigation grid, camera or mouse transform.
	if painted:
		viewport.size_2d_override = stage_size
		viewport.size_2d_override_stretch = true
		var limit := 6 if stage_size.x == 320 else 2
		var factor := _scale
		if Settings.pixel_scale == "auto":
			factor = ceili(float(get_window().size.x)/stage_size.x)
		viewport.size = stage_size * clampi(factor,1,limit if high else 1)
		display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func set_view_origin(p: Vector2) -> void:
	if grade:
		var uv := p/Vector2(stage_size)
		grade.set_shader_parameter("origin",uv)
		weather.drift = uv * Vector2(640,360)


func _process(delta: float) -> void:
	if not grade:
		return
	_time += delta * Settings.motion_level
	grade.set_shader_parameter("clock",_time)
	if weather.visible:
		weather.clock = _time
		weather.queue_redraw()


func stage_scale() -> int:
	return _scale


## Stage pixel → UI design unit.
func stage_to_ui(p: Vector2) -> Vector2:
	return _rect.position + p * (_rect.size / Vector2(stage_size))


## UI design unit → stage pixel (for mouse picking).
func ui_to_stage(p: Vector2) -> Vector2:
	return (p - _rect.position) / (_rect.size / Vector2(stage_size))


func stage_rect_ui() -> Rect2:
	return _rect


func stage_mouse() -> Vector2:
	return ui_to_stage(get_global_mouse_position())
