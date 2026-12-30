class_name Paint
extends RefCounted
## Source regions live here, independent of walk masks, collision and battle targeting.
const ROLES := ["aldric","elira","garron","malachai","zombie","skeleton","wraith","werewolf",
	"bandit","bandit_crossbow","drowned","marine_ghost","vampire","necromancer","revenant","ghoul"]
const FACES := [
	Vector2(182,42), Vector2(482,47), Vector2(782,54), Vector2(1096,55),
	Vector2(189,353), Vector2(481,346), Vector2(797,352), Vector2(1164,363),
	Vector2(177,657), Vector2(478,662), Vector2(801,661), Vector2(1127,666),
	Vector2(173,968), Vector2(471,977), Vector2(785,973), Vector2(1157,1001)]
const PEOPLE := ["watchman","priest","oldwoman","boy","maid","patron","herbalist","elder",
	"barkeep","scholar","hooded","villager","dancer","specter","brawler","thief"]
const ALIAS := {"drowned_fisherman":"drowned","hooligan":"bandit"}
const GOODS := ["health_potion","greater_health_potion","purification_elixir","smelling_salts",
	"holy_water","sun_blade","yew_bow","ash_pike"]
const LAND := ["graveyard","forest","lakeshore","outskirts"]
const HOUSE := ["manor_foyer","manor_bedroom","undercroft","manor_library"]
const MAPS := ["town","wood","city","fork","village","house"]


static func sheet(key: String) -> Texture2D:
	return load("res://assets/paint/%s.png" % key) as Texture2D


static func region(tex: Texture2D, rect: Rect2) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = rect
	at.filter_clip = true
	return at


static func cell(file: String, index: int, columns: int, rows: int) -> Texture2D:
	var tex := sheet(file)
	var size := tex.get_size() / Vector2(columns, rows)
	return region(tex, Rect2(size * Vector2(index % columns, index / columns), size).grow(-4.0))


static func arena(id: String) -> Texture2D:
	if id in HOUSE:
		return cell("manor", HOUSE.find(id), 2, 2)
	var scene: String = {"road":"forest","ashford_street":"outskirts","riverbank":"lakeshore"}.get(id,id)
	return cell("outdoor", maxi(0, LAND.find(scene)), 2, 2)


static func icon(id: String, fallback: Texture2D = null) -> Texture2D:
	if id in Apothecary.ICONS:
		return Apothecary.icon(id)
	if id in GOODS:
		return cell("icons", GOODS.find(id), 4, 2)
	return fallback


static func dress(mat: ShaderMaterial, role: String, size: Vector2) -> void:
	var i := PEOPLE.find(role)
	if i < 0:
		return
	mat.set_shader_parameter("citizen",true)
	mat.set_shader_parameter("walker",sheet("citizens"))
	mat.set_shader_parameter("cell",Vector2(i%4,i/4))
	mat.set_shader_parameter("aspect",size.x/size.y)


static func portrait(id: String, fallback: Texture2D = null) -> Texture2D:
	if id in PEOPLE:
		var i := PEOPLE.find(id)
		var center := Vector2(i%4,i/4)*sheet("citizens").get_size()/4 + Vector2(173,57)
		return region(sheet("citizens"), Rect2(center-Vector2(59,55),Vector2(118,118)))
	var i := ROLES.find(ALIAS.get(id,id))
	if i < 0:
		return fallback
	return region(sheet("cast"), Rect2(FACES[i] - Vector2(49,36), Vector2(98,98)))


static func figure(id: String, fallback: Texture2D = null) -> Texture2D:
	if id in PEOPLE:
		return cell("citizens",PEOPLE.find(id),4,4)
	var i := ROLES.find(ALIAS.get(id,id))
	if i < 0:
		return fallback
	var top: int = [0,314,625,931][i/4]
	var bottom: int = [312,623,929,1254][i/4]
	var x: int = [0,311,626,942][i%4]
	return region(sheet("cast"), Rect2(x, top, 310, bottom-top))


static func place_image(parent: Node, tex: Texture2D, rect: Rect2) -> Sprite2D:
	var image := Sprite2D.new()
	image.centered = false
	image.texture = tex
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	image.position = rect.position
	image.scale = rect.size / tex.get_size()
	parent.add_child(image)
	return image


static func stride(mat: ShaderMaterial, facing: String, walking: bool, phase: float) -> void:
	var row := 0
	if "w" in facing:
		row = 3
	elif "e" in facing:
		row = 2
	elif facing == "n":
		row = 1
	mat.set_shader_parameter("cell",Vector2(int(phase)%4 if walking else 0,row))
