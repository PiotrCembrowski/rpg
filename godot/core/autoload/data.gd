extends Node
## Autoload `Data`: loads and validates every JSON data file at boot.
## Errors carry the file and the field; debug builds show them on the boot screen.

const FILES: Dictionary[String, String] = {
	"heroes": "res://data/heroes.json",
	"scenes": "res://data/scenes.json",
	"manor": "res://data/manor.json",
	"world2": "res://data/world2.json",
	"formation": "res://data/battle/formation.json",
	"battle_sprites": "res://data/battle/sprites.json",
	"encounters": "res://data/battle/encounters.json",
	"faith": "res://data/design/faith.json",
	"balance": "res://data/design/balance.json",
	"skills": "res://data/design/skills.json",
	"enemies": "res://data/design/enemies.json",
	"items": "res://data/design/items.json",
	"quests": "res://data/design/quests.json",
	"locks": "res://data/design/locks.json",
	"sidebar": "res://data/design/sidebar.json",
	"town_thief": "res://data/design/town_thief.json",
	"town_hooligans": "res://data/design/town_hooligans.json",
	"text": "res://data/text.json",
	"npc_lines": "res://data/npc_lines.json",
}

var errors: PackedStringArray = PackedStringArray()
var _docs: Dictionary[String, Variant] = {}
var _scene_cache: Dictionary[String, Dictionary] = {}
var _cutscenes: Dictionary[String, Dictionary] = {}
var loaded: bool = false


func _ready() -> void:
	load_all()


func load_all() -> void:
	errors.clear()
	_docs.clear()
	_scene_cache.clear()
	_cutscenes.clear()
	for key: String in FILES:
		var doc: Variant = JsonIO.read(FILES[key])
		if doc == null:
			errors.append(JsonIO.last_error)
			_docs[key] = {}
		else:
			_docs[key] = doc
	errors.append_array(DataValidators.validate_all(self))
	loaded = true
	for e: String in errors:
		push_error(e)


func doc(key: String) -> Dictionary:
	var d: Variant = _docs.get(key, {})
	return d if d is Dictionary else {}


func path_of(key: String) -> String:
	return FILES[key]


# --- typed accessors -------------------------------------------------------

func heroes() -> Array:
	return doc("heroes").get("heroes", [])


func hero(id: String) -> Dictionary:
	for h: Dictionary in heroes():
		if h.get("id", "") == id:
			return h
	return {}


func hero_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for h: Dictionary in heroes():
		out.append(h["id"])
	return out


func scene_entry(id: String) -> Dictionary:
	return doc("scenes").get("scenes", {}).get(id, {})


func scene_ids(kind: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	var all: Dictionary = doc("scenes").get("scenes", {})
	for id: String in all:
		if kind.is_empty() or all[id].get("kind", "") == kind:
			out.append(id)
	return out


## The parsed scene.json of a flat or baked scene (cached), with "_path" added.
func scene_json(id: String) -> Dictionary:
	if _scene_cache.has(id):
		return _scene_cache[id]
	var entry: Dictionary = scene_entry(id)
	var path: String = entry.get("json", "")
	var raw: Variant = JsonIO.read(path)
	if not (raw is Dictionary):
		_report("%s (scene %s): %s" % [path, id, JsonIO.last_error])
		return {}
	var d: Dictionary = raw
	d["_path"] = path
	d["_id"] = id
	var check := DataCheck.new(path)
	if entry.get("kind", "") == "flat":
		FlatSceneData.validate(d, check)
	elif entry.get("kind", "") == "baked":
		BakedSceneData.validate(d, check)
	for e: String in check.errors:
		_report(e)
	_scene_cache[id] = d
	return d


func cutscene(id: String) -> Dictionary:
	if _cutscenes.has(id):
		return _cutscenes[id]
	var path: String = "res://data/cutscenes/%s.json" % id
	var raw: Variant = JsonIO.read(path)
	if not (raw is Dictionary):
		_report(JsonIO.last_error)
		return {}
	var d: Dictionary = raw
	var check := DataCheck.new(path)
	CutsceneData.validate(d, check)
	for e: String in check.errors:
		_report(e)
	_cutscenes[id] = d
	return d


func manor() -> Dictionary:
	return doc("manor")


func faith() -> Dictionary:
	return doc("faith")


func balance() -> Dictionary:
	return doc("balance")


func skills() -> Dictionary:
	return doc("skills")


func enemies() -> Dictionary:
	return doc("enemies")


func items() -> Dictionary:
	return doc("items")


func quests() -> Array:
	return doc("quests").get("quests", [])


func quest(id: String) -> Dictionary:
	for q: Dictionary in quests():
		if q.get("id", "") == id:
			return q
	return {}


func locks() -> Dictionary:
	return doc("locks")


func formation() -> Dictionary:
	return doc("formation")


func battle_sprites() -> Dictionary:
	return doc("battle_sprites")


## UI strings that are not in any handoff file (data/text.json).
func text(key: String, fallback: String = "") -> String:
	var v: Variant = doc("text").get(key, fallback if not fallback.is_empty() else key)
	return str(v)


func text_list(key: String) -> Array:
	var v: Variant = doc("text").get(key, [])
	return v if v is Array else []


var _reported: Dictionary[String, bool] = {}


func _report(e: String) -> void:
	if _reported.has(e):
		return
	_reported[e] = true
	errors.append(e)
	push_error(e)
