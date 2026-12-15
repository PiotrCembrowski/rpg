class_name JsonIO
extends RefCounted
## Reads JSON through FileAccess, the path that also works in exported builds.

static var last_error: String = ""


static func read(path: String) -> Variant:
	last_error = ""
	if not FileAccess.file_exists(path):
		last_error = "%s: file not found" % path
		return null
	var text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var err: Error = json.parse(text)
	if err != OK:
		last_error = "%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()]
		return null
	return json.data


static func write_atomic(path: String, data: Variant) -> Error:
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data, " "))
	f.close()
	if FileAccess.file_exists(path):
		var rm: Error = DirAccess.remove_absolute(path)
		if rm != OK:
			return rm
	return DirAccess.rename_absolute(tmp, path)


## Resolves a file name from a scene.json relative to that file's folder.
static func sibling(json_path: String, file: String) -> String:
	if file.begins_with("res://") or file.begins_with("user://"):
		return file
	return json_path.get_base_dir().path_join(file).simplify_path()
