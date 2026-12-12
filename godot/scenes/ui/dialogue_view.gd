class_name DialogueView
extends Control
## Placeholder until M3.


func say(_name: String, _text: String, _tex: Variant = null, _crop: Variant = null) -> void:
	await get_tree().process_frame
