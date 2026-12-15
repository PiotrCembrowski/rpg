class_name Place
extends Node
## Base of every place the Router can load: title, flat scene, baked scene,
## world map, battle, manor placeholder. Holds a stage layer and a UI layer (layer 10).

var target: Dictionary = {}
var stage_layer: CanvasLayer
var ui_layer: CanvasLayer
var ui: Control
var stage: PixelStage


func _init() -> void:
	stage_layer = CanvasLayer.new()
	stage_layer.name = "StageLayer"
	stage_layer.layer = 0
	add_child(stage_layer)
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UILayer"
	ui_layer.layer = 10
	add_child(ui_layer)
	ui = Control.new()
	ui.name = "UI"
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(ui)


func make_stage(size_px: Vector2i, clear: Color = Color("#050505")) -> PixelStage:
	stage = PixelStage.new(size_px)
	stage.stage_clear = clear
	stage.name = "PixelStage"
	stage_layer.add_child(stage)
	return stage


## Called by the Router after the node joins the tree, before the fade-in. May await.
func enter(t: Dictionary) -> void:
	target = t


## Called by the Router once the fade-in has finished.
func arrived() -> void:
	pass


## True to stay black after entering (a cutscene fades in by itself).
func wants_black_entry() -> bool:
	return false


func allows_autosave() -> bool:
	return true


func allows_save() -> bool:
	return true


## True where the pause menu offers Rest (a rest point, outside cutscenes).
func can_rest() -> bool:
	return false


## False where Esc / Tab must not open the pause menu or quest log (title, Game Over).
func allows_pause() -> bool:
	return true


## A Router target that brings the player back here as they are now (after a battle).
func return_target() -> Dictionary:
	return target


## Freezes animation for capture mode.
func freeze_for_capture() -> void:
	pass
