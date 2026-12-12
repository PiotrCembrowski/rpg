class_name FlatRoomFx
extends RefCounted
## Scene-specific touches for flat rooms (filled in with Morlaine House at M4).


static func attach(scene: FlatScene) -> void:
	match scene.scene_id:
		"chapel_square":
			# After the prologue the companions wait on their marks until the party leaves.
			scene.restore_story_cast("prologue_chapel", "prologue_done", "party_left_square")
