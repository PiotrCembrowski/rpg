class_name DataCheck
extends RefCounted
## Collects validation errors as "file: field: problem" lines.

var file: String
var errors: PackedStringArray = PackedStringArray()


func _init(p_file: String) -> void:
	file = p_file


func fail(field: String, problem: String) -> void:
	errors.append("%s: %s: %s" % [file, field, problem])


func ok() -> bool:
	return errors.is_empty()


func dict(v: Variant, field: String) -> Dictionary:
	if v is Dictionary:
		return v
	fail(field, "expected an object, got %s" % type_string(typeof(v)))
	return {}


func arr(v: Variant, field: String) -> Array:
	if v is Array:
		return v
	fail(field, "expected an array, got %s" % type_string(typeof(v)))
	return []


func has(d: Dictionary, key: String, field: String) -> bool:
	if d.has(key):
		return true
	fail(field + "." + key, "missing")
	return false


func str_of(d: Dictionary, key: String, field: String, optional: bool = false) -> String:
	if not d.has(key):
		if not optional:
			fail(field + "." + key, "missing")
		return ""
	if d[key] is String:
		return d[key]
	fail(field + "." + key, "expected a string")
	return ""


func num(d: Dictionary, key: String, field: String, optional: bool = false, fallback: float = 0.0) -> float:
	if not d.has(key):
		if not optional:
			fail(field + "." + key, "missing")
		return fallback
	if d[key] is float or d[key] is int:
		return float(d[key])
	fail(field + "." + key, "expected a number")
	return fallback


func boolean(d: Dictionary, key: String, field: String, optional: bool = true, fallback: bool = false) -> bool:
	if not d.has(key):
		if not optional:
			fail(field + "." + key, "missing")
		return fallback
	if d[key] is bool:
		return d[key]
	fail(field + "." + key, "expected true or false")
	return fallback


func vec(v: Variant, n: int, field: String) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	if not (v is Array) or (v as Array).size() != n:
		fail(field, "expected %d numbers" % n)
		out.resize(n)
		return out
	for x: Variant in v:
		if x is float or x is int:
			out.append(float(x))
		else:
			fail(field, "expected numbers")
			out.append(0.0)
	return out


func res_file(path: String, field: String) -> void:
	if path.is_empty():
		fail(field, "empty path")
	elif not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		fail(field, "file not found: " + path)
