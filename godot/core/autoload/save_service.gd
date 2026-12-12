extends Node
## Autoload `SaveService`: slots user://saves/slot_{1,2,3}.json and autosave.json.
## Writes are atomic: .tmp first, then rename.

signal saved(slot: String)

const SLOTS: Array[String] = ["autosave", "1", "2", "3"]

var dir: String = "user://saves"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dir)


func slot_path(slot: String) -> String:
	if slot == "autosave":
		return dir.path_join("autosave.json")
	return dir.path_join("slot_%s.json" % slot)


func has_save(slot: String) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func has_any_save() -> bool:
	for s: String in SLOTS:
		if has_save(s):
			return true
	return false


## The most recently written slot, or "" when there is none.
func latest_slot() -> String:
	var best: String = ""
	var best_t: int = -1
	for s: String in SLOTS:
		if has_save(s):
			var t: int = int(FileAccess.get_modified_time(slot_path(s)))
			var meta: Dictionary = read_meta(s)
			t = max(t, int(meta.get("saved_unix", 0)))
			if t > best_t:
				best_t = t
				best = s
	return best


func save(slot: String) -> Error:
	DirAccess.make_dir_recursive_absolute(dir)
	var loc: Dictionary = GameState.location
	var doc: Dictionary = {
		"meta": {
			"location_name": str(loc.get("name", "")),
			"time_of_day": GameState.time_of_day(),
			"clock": GameState.clock_text(),
			"play_seconds": GameState.play_seconds,
			"saved_unix": int(Time.get_unix_time_from_system()),
		},
		"state": GameState.to_dict(),
	}
	var err: Error = JsonIO.write_atomic(slot_path(slot), doc)
	if err == OK:
		saved.emit(slot)
	else:
		push_error("save %s failed: %s" % [slot, error_string(err)])
	return err


func autosave() -> Error:
	return save("autosave")


func read_meta(slot: String) -> Dictionary:
	var raw: Variant = JsonIO.read(slot_path(slot))
	if raw is Dictionary:
		return raw.get("meta", {})
	return {}


## Loads a slot into GameState. Returns false on a missing or broken file.
func load(slot: String) -> bool:
	var raw: Variant = JsonIO.read(slot_path(slot))
	if not (raw is Dictionary) or not (raw.get("state") is Dictionary):
		push_error("load %s failed: %s" % [slot, JsonIO.last_error])
		return false
	return GameState.from_dict(raw["state"])
