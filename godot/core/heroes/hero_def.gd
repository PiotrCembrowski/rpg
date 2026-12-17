class_name HeroDef
extends RefCounted
## A hero from heroes.json. Stats are 1–10 ratings; there is no Magic attribute.

var id: String
var name: String
var hero_class: String
var hp: int
var strength: int
var defense: int
var speed: int
var faith: int
var faith_anchor: String
var passives: PackedStringArray
var sprite_file: String
var feet_row: int = 60
var title_pos: Vector2i
var animations: AnimationSet


static func from_dict(d: Dictionary, feet_row: int = 60) -> HeroDef:
	var h := HeroDef.new()
	h.id = str(d.get("id", ""))
	h.name = str(d.get("name", ""))
	h.hero_class = str(d.get("class", ""))
	var st: Dictionary = d.get("stats", {})
	h.hp = int(st.get("hp", 0))
	h.strength = int(st.get("strength", 0))
	h.defense = int(st.get("defense", 0))
	h.speed = int(st.get("speed", 0))
	h.faith = int(st.get("faith", 0))
	h.faith_anchor = str(d.get("faithAnchor", ""))
	h.passives = PackedStringArray(d.get("passives", []))
	h.sprite_file = str(d.get("file", ""))
	h.feet_row = feet_row
	var ts: Dictionary = d.get("titleScreen", {})
	h.title_pos = Vector2i(int(ts.get("x", 0)), int(ts.get("y", 0)))
	h.animations = AnimationSet.for_sprite(h.sprite_file)
	return h


static func get_def(hero_id: String) -> HeroDef:
	return from_dict(Data.hero(hero_id), int(Data.doc("heroes").get("feetRow", 60)))
