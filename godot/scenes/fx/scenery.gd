class_name Scenery
extends RefCounted
## Dress existing locations after their logical data is loaded. Render-only additions
## never enter the navigation, interaction or AI collections.
const ROOM := preload("res://shaders/gallery.gdshader")
const PATINA := preload("res://shaders/patina.gdshader")
const MASK := preload("res://shaders/prop_mask.gdshader")


static func relief(bg: Node2D, scene: BakedScene) -> void:
	var stone := Paint.sheet("stone")
	var surfaces: Dictionary[Sprite2D,ShaderMaterial] = {}
	for s: Sprite2D in bg.get_children():
		var mat := ShaderMaterial.new()
		mat.shader = PATINA
		var sz := s.texture.get_size()
		var crop := scene.depth.crop_image(int(s.position.x),int(s.position.y),int(sz.x),int(sz.y))
		mat.set_shader_parameter("relief",ImageTexture.create_from_image(crop))
		mat.set_shader_parameter("material_sheet",stone)
		mat.set_shader_parameter("projection",Vector2(scene.proj.ox,scene.proj.oy))
		mat.set_shader_parameter("corner",s.position)
		mat.set_shader_parameter("street",scene.scene_id == "ashford")
		surfaces[s] = mat
	# Additive soft spill around actual projected warm light sources.
	var lights := Node2D.new()
	lights.name = "Lanterns"
	scene.world_root.add_child(lights)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var falloff := GradientTexture2D.new()
	falloff.width = 96
	falloff.height = 96
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5,0.5)
	falloff.fill_to = Vector2(1,0.5)
	falloff.gradient = Gradient.new()
	falloff.gradient.offsets = PackedFloat32Array([0,0.28,1])
	falloff.gradient.colors = PackedColorArray([Color("#ffbc60"),Color("#e46f292d"),Color("#a13b1100")])
	for l: Dictionary in scene.lights:
		if not BakedRules.is_warm(l) or float(l.color[0]) < 0.65:
			continue
		var s := Sprite2D.new()
		s.texture = falloff
		s.material = additive
		s.position = BakedRules.project(scene.proj,Vector3(l.x,l.y,l.z))
		s.scale = Vector2.ONE*clampf(float(l.radius)/216.0,0.34,1.5)
		s.modulate.a = 0.29
		lights.add_child(s)
	var sync := func() -> void:
		lights.visible = Settings.graphics == "high"
		for surface: Sprite2D in surfaces:
			surface.material = surfaces[surface] if lights.visible else null
	Settings.changed.connect(sync)
	lights.tree_exiting.connect(func() -> void: Settings.changed.disconnect(sync))
	sync.call()


static func gallery(scene: FlatScene, bg: Sprite2D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = ROOM
	var node := LocationGraph.shared().node(scene.manor_node)
	var basement: bool = node.get("floor") == "basement"
	var outside: bool = node.get("kind") == "outdoor"
	var chapel := Vector2(0,0)
	var study := Vector2(0,1)
	var crypt := Vector2(1,0)
	mat.set_shader_parameter("origin",PlaceholderRoom.ORIGIN)
	mat.set_shader_parameter("distance_view",Paint.sheet("undercroft" if basement else "manor_foyer"))
	mat.set_shader_parameter("plinth",Vector2(-100,-100))
	if node.has("description"):
		mat.set_shader_parameter("plinth",PlaceholderRoom.PLINTH)
		var lectern := Lectern.new()
		lectern.position = PlaceholderRoom.PLINTH
		scene.sorted_root.add_child(lectern)
	mat.set_shader_parameter("span",PlaceholderRoom.TILES * 16.0)
	mat.set_shader_parameter("height",PlaceholderRoom.WALL_H)
	mat.set_shader_parameter("outside",outside)
	mat.set_shader_parameter("left",crypt if basement else (study if hash(scene.manor_node)%2 else chapel))
	mat.set_shader_parameter("right",crypt if basement else (chapel if node.get("kind") == "corridor" else study))
	mat.set_shader_parameter("masonry",Paint.sheet("stone"))
	mat.set_shader_parameter("relief",Paint.sheet("walls"))
	mat.set_shader_parameter("lantern",Color("#58b3a5") if basement else Color("#ffb064"))
	bg.material = mat
	for exit: Dictionary in scene.data.exits:
		if int(exit.edge) >= 2 or outside:
			continue
		var anchor := Vector2(exit.labelAt[0],exit.labelAt[1]+40)
		var door := Paint.place_image(bg,Paint.cell("walls",3,2,2),Rect2(0,0,36,48))
		var slope := -0.5 if exit.edge == 0 else 0.5
		var size := door.texture.get_size()
		door.transform = Transform2D(Vector2(36,36*slope)/size.x,Vector2(0,48)/size.y,anchor-Vector2(18,48+18*slope))


static func decorate(scene: FlatScene, bg: Sprite2D) -> void:
	if scene.scene_id.is_empty():
		gallery(scene,bg)
		return
	var square := scene.scene_id == "chapel_square"
	var file := "square" if square else scene.scene_id
	if not ResourceLoader.exists("res://assets/paint/%s.png" % file):
		return
	bg.texture = Paint.sheet(file)
	# Align the grave and chapel stairs with their hotspots, keeping the skyline intact.
	var extent := Vector2(640,396) if square else Vector2(FlatScene.STAGE)
	bg.scale = extent / bg.texture.get_size()
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var roles := ["oldwoman","patron","villager","boy","maid"] if square else ["dancer","specter"]
	var person := 0
	for group: Node in [scene.sorted_root,scene.fg_props]:
		for holder: Node in group.get_children():
			if not holder.has_meta("prop"):
				continue
			var prop: Dictionary = holder.get_meta("prop")
			var spr: Sprite2D = holder.get_child(0)
			var mat := ShaderMaterial.new()
			if prop.id.begins_with("figure"):
				mat.shader = preload("res://shaders/actor.gdshader")
				Paint.dress(mat,roles[person%roles.size()],spr.texture.get_size())
				person += 1
				spr.material = mat
				continue
			mat.shader = MASK
			mat.set_shader_parameter("plate",bg.texture)
			mat.set_shader_parameter("corner",Vector2(prop.x,prop.y))
			mat.set_shader_parameter("extent",extent)
			spr.material = mat


## An open book at the original description hotspot. A Y-sorted node lets the
## player walk behind the pages in all procedurally laid out manor rooms.
class Lectern:
	extends Node2D

	func _draw() -> void:
		draw_set_transform(Vector2(1,0),0,Vector2(1,0.35))
		draw_circle(Vector2.ZERO,14,Color("#040407aa"))
		draw_set_transform(Vector2.ZERO)
		var trim := Color("#af8347")
		for side: int in [-1,1]:
			draw_set_transform(Vector2.ZERO,0,Vector2(side,1))
			var wood := Color("#543427") if side < 0 else Color("#211b1c")
			draw_colored_polygon(PackedVector2Array([Vector2(0,4),Vector2(9,0),
					Vector2(5,-5),Vector2(5,-16),Vector2(11,-20),Vector2(0,-15)]),wood)
			draw_line(Vector2(0,3),Vector2(9,-1),trim,0.7,true)
			draw_line(Vector2(3,0),Vector2(3,-14),trim,0.7,true)
			draw_line(Vector2(0,-14),Vector2(11,-19),trim,1,true)
			var page := PackedVector2Array([Vector2(0,-16),Vector2(10,-20),
				Vector2(8,-26),Vector2(2,-24),Vector2(0,-22)])
			draw_colored_polygon(page,Color("#ffdf99") if side < 0 else Color("#bb935b"))
			for i: int in 3:
				draw_line(Vector2(2,-18-i*1.6),Vector2(8,-20-i*1.6),wood,0.6,true)
		draw_set_transform(Vector2.ZERO)
		draw_line(Vector2(0,-21),Vector2(-1,-10),Color("#922624"),1.25,true)
		for i: int in 5:
			draw_circle(Vector2(0,-21),4.0+i*4.0,Color("#ffae4112"))
