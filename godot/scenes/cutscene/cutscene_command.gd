class_name CutsceneCommand
extends RefCounted
## One cutscene command. run() plays it (awaitable); apply_skip() applies only its side effects.

var d: Dictionary


func _init(data: Dictionary = {}) -> void:
	d = data


## Whether the script waits for this command before the next one.
func blocking() -> bool:
	return true


func run(_ctx: CutsceneContext) -> void:
	pass


func apply_skip(_ctx: CutsceneContext) -> void:
	pass


## After a skip interrupts run(), apply_skip() runs for this command too (not for a choice
## that was already made: its own reply commands are skipped one by one instead).
func skip_after_interrupt() -> bool:
	return true


static func make(data: Dictionary) -> CutsceneCommand:
	match str(data.get("cmd", "")):
		"backdrop":
			return CutsceneCommands.Backdrop.new(data)
		"black":
			return CutsceneCommands.Black.new(data)
		"place":
			return CutsceneCommands.PlaceActor.new(data)
		"move":
			return CutsceneCommands.Move.new(data)
		"fade_in":
			return CutsceneCommands.FadeIn.new(data)
		"fade_out":
			return CutsceneCommands.FadeOut.new(data)
		"caption":
			return CutsceneCommands.Caption.new(data)
		"say":
			return CutsceneCommands.Say.new(data)
		"choice":
			return CutsceneCommands.Choice.new(data)
		"spotlight":
			return CutsceneCommands.Spotlight.new(data)
		"sfx":
			return CutsceneCommands.Sfx.new(data)
		"music":
			return CutsceneCommands.Music.new(data)
		"title_card":
			return CutsceneCommands.TitleCard.new(data)
		"set_flag":
			return CutsceneCommands.SetFlag.new(data)
		"quest":
			return CutsceneCommands.Quest.new(data)
		"control":
			return CutsceneCommands.GiveControl.new(data)
	push_error("cutscene: unknown command %s" % JSON.stringify(data))
	return CutsceneCommand.new(data)
