class_name PixelStage
extends Control
## A fixed-size SubViewport shown at the largest whole-number scale that fits
## the window, on whole physical pixels. Smaller windows fit down with Linear filtering.

@export var stage_size: Vector2i = Vector2i(640, 360)
@export var stage_clear: Color = Color("#050505")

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
	display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if l["fit"] else CanvasItem.TEXTURE_FILTER_NEAREST
	display.position = _rect.position - global_position
	display.size = _rect.size
	# Brightness (Settings, 0–100, ±25 %) tints only the game view, never the UI layered above.
	var b: float = get_node("/root/Settings").brightness_mult() if has_node("/root/Settings") else 1.0
	display.self_modulate = Color(b, b, b, 1.0)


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
