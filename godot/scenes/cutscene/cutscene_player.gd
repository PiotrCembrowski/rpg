class_name CutscenePlayer
extends Node
## Runs a cutscene script over a FlatScene. Confirm or click advances (completing a typing
## line first); holding confirm fast-forwards; Esc asks "Skip scene?". Skipping applies
## every remaining command's side effects, so the end state equals watching.

signal line_done
signal finished

var ctx: CutsceneContext
var overlay: CanvasLayer
var waiting: DialogueView = null
var choice_result: int = 0
var backdrop: Node2D
var spot: CanvasItem = null
var card: Control = null
var _skip_open: bool = false


func start(scene: FlatScene, script: Dictionary) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay = CanvasLayer.new()
	overlay.layer = 55
	add_child(overlay)
	ctx = CutsceneContext.new(self, scene, script)
	scene.begin_cutscene()
	GameState.busy_reason = "cutscene"
	await ctx.run_list(script.get("script", []))
	finished.emit()
	queue_free()


func _process(_delta: float) -> void:
	if waiting != null and is_instance_valid(waiting):
		waiting.speed_mult = 4.0 if ctx.fast() and not _skip_open else 1.0
		waiting.paused = _skip_open


func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.skipping or _skip_open:
		return
	if event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		_ask_skip()
		return
	if waiting == null or not is_instance_valid(waiting):
		return
	if not waiting.choices.is_empty():
		if event.is_action_pressed("move_up", true):
			waiting.move_choice(-1)
		elif event.is_action_pressed("move_down", true):
			waiting.move_choice(1)
		elif event.is_action_pressed("confirm"):
			waiting.advance()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if event.is_action_pressed("confirm") or click:
		if waiting.done:
			line_done.emit()
		else:
			waiting.advance()
		get_viewport().set_input_as_handled()


func _ask_skip() -> void:
	_skip_open = true
	ctx.paused = true
	ctx.scene.frozen = true
	var dlg := ConfirmDialog.new(Data.text("skip.question"), Data.text("confirm.yes"), Data.text("confirm.no"))
	overlay.add_child(dlg)
	var yes: bool = await dlg.answered
	_skip_open = false
	ctx.paused = false
	ctx.scene.frozen = false
	if yes:
		skip()


## Skips the rest of the scene. The running command stops at its next check.
func skip() -> void:
	if ctx.skipping:
		return
	ctx.skipping = true
	if waiting != null:
		line_done.emit()


func cleanup() -> void:
	if is_instance_valid(backdrop):
		backdrop.queue_free()
	if spot != null and is_instance_valid(spot):
		spot.queue_free()
	if card != null and is_instance_valid(card):
		card.queue_free()
	if ctx.dialogue != null and is_instance_valid(ctx.dialogue):
		ctx.dialogue.queue_free()
	for c: Node in overlay.get_children():
		c.queue_free()
