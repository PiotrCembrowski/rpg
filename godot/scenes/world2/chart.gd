class_name KingdomChart
extends RefCounted
## Registration points in a 1120 x 630 survey of the existing projected grid.
## The first pair is a point in the simulation. The second is the matching
## feature on the painted terrain. The hero, clicks and triggers never move.
const SCALE := 24.0 / 7.0
const LAND := preload("res://shaders/kingdom.gdshader")
const ANCHORS := [
	[0,0,0,0],[1120,0,1120,0],[0,630,0,630],[1120,630,1120,630],
	[500,0,500,0],[736,0,731,0],[740,10,730,12],[699,81,709,75],[596,67,620,60],[511,86,506,86],[636,74,683,64],
	[716,116,742,112],[700,114,716,110],[655,120,697,106],[625,124,659,114],[604,128,631,119],[575,132,591,128],
	[520,145,518,145],[568,167,562,160],[580,180,577,176],[581,206,575,205],
	[572,227,549,219],[607,236,600,229],[666,232,659,229],[694,248,701,243],
	[746,244,760,244],[786,230,799,223],[815,205,817,196],[823,171,812,162],
	[808,143,800,130],[785,130,778,119],[767,92,782,100],[809,105,826,122],[864,46,874,65],[892,160,905,180],
	[858,80,867,134],[904,105,903,143],[947,126,934,155],[1007,144,968,157],
	[1041,166,1030,165],[1075,115,1075,114],[1070,190,1070,190],
	[352,110,350,105],[334,144,307,142],[395,155,395,149],[468,175,450,179],
	[470,201,465,213],[444,199,435,205],[394,252,385,261],[428,232,408,243],
	[327,304,336,298],[302,302,307,301],[481,255,476,247],[503,296,495,293],
	[554,355,538,343],[566,346,555,353],[583,399,582,396],[564,424,561,424],
	[647,373,644,369],[734,382,739,376],[787,390,789,389],[852,377,865,371],
	[930,331,928,333],[887,260,885,271],[911,296,915,295],[982,244,981,253],
	[235,460,242,471],[412,467,414,466],[462,461,461,457],[533,442,537,443],
	[556,494,565,497],[571,538,567,537],[565,630,558,630],[708,499,705,496],
	[735,464,728,460],[850,463,843,457],[960,520,960,520],[325,349,325,349]
]
## Sprite index, bottom centre, width, height. Foreground pieces use the
## same survey units. The small forests frame clearings and fade at the hero.
const SITES := {
	"ashford":[0,456,196,154,108], "saint_jude":[1,356,124,94,83],
	"morlaine":[2,1040,165,136,112], "watchers_keep":[3,302,312,115,93],
	"drowned_ruins":[4,931,353,136,104], "fallen_shrine":[5,235,467,81,68],
	"old_mill":[6,545,494,57,65], "greenholt":[7,450,454,86,62],
	"travellers_camp":[8,565,159,44,37], "undercroft":[10,318,152,42,38]
}
const TREES := [[376,190,51],[499,229,36],[548,204,36],[295,190,55],[366,238,32],
	[597,278,56],[702,281,42],[738,90,35],[777,75,47],[809,292,55],[942,208,67],
	[994,203,49],[1082,209,59],[442,305,55],[368,369,68],[208,421,44],
	[300,487,44],[376,512,75],[494,568,56],[604,530,43],[652,460,56],[898,405,41],
	[791,475,48],[880,533,59],[1006,493,67],[967,589,74],[754,552,60]]
static var offset_field: Texture2D
static var trails: Texture2D


## Pick up the minor trails missing from the painting. Blur a projected
## one-channel footprint with mipmaps, including the high approaches.
static func road_mask(grid: BakedRules.WalkGrid) -> Texture2D:
	if trails:
		return trails
	var field := Image.create_empty(1120,630,false,Image.FORMAT_L8)
	var extent := Rect2i(0,0,1120,630)
	for i: int in grid.terrain.size():
		if grid.terrain[i] != 1 and grid.terrain[i] != 7:
			continue
		var point := (Vector2(i % grid.cols,i / grid.cols)+Vector2(0.5,0.5))*grid.cell
		var p := World2Rules.project(Vector3(point.x,point.y,grid.floor_z[i]))/SCALE
		field.fill_rect(Rect2i(Vector2i(p)-Vector2i.ONE,Vector2i(3,3)).intersection(extent),Color.WHITE)
	field.generate_mipmaps()
	trails = ImageTexture.create_from_image(field)
	return trails


## Cache a small displacement field shared by all camera chunks. Encoding
## signed displacements instead of absolute UVs keeps subpixel precision.
static func registration() -> Texture2D:
	if offset_field:
		return offset_field
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for a: Array in ANCHORS:
		points.append(Vector2(a[0],a[1])/5.0)
		colors.append(Color(0.5+(a[2]-a[0])/128.0,0.5+(a[3]-a[1])/128.0,0))
	var ids := Geometry2D.triangulate_delaunay(points)
	var field := Image.create_empty(225,127,false,Image.FORMAT_RG8)
	field.fill(Color(0.5,0.5,0))
	for i: int in range(0,ids.size(),3):
		var a := ids[i]
		var b := ids[i+1]
		var c := ids[i+2]
		var tri := Transform2D(points[b]-points[a],points[c]-points[a],points[a]).affine_inverse()
		var start := points[a].min(points[b]).min(points[c]).floor()
		var end := points[a].max(points[b]).max(points[c]).ceil()
		for y: int in range(int(start.y),int(end.y)+1):
			for x: int in range(int(start.x),int(end.x)+1):
				var uv := tri * Vector2(x,y)
				if uv.x >= -0.0001 and uv.y >= -0.0001 and uv.x+uv.y <= 1.0001:
					field.set_pixel(x,y,colors[a]*(1.0-uv.x-uv.y)+colors[b]*uv.x+colors[c]*uv.y)
	offset_field = ImageTexture.create_from_image(field)
	return offset_field


static func decorate(parent: Node, trees := true) -> Array[Sprite2D]:
	var sites: Array[Sprite2D] = []
	for id: String in SITES:
		var s: Array = SITES[id]
		var sprite := piece(parent,s[0],Vector2(s[1],s[2]),Vector2(s[3],s[4]))
		sprite.name = id
		sites.append(sprite)
	if trees:
		for t: Array in TREES:
			sites.append(piece(parent,11 if t[1] > 460 and t[0] > 730 else 9,
					Vector2(t[0],t[1]),Vector2(t[2],t[2])))
	return sites


static func piece(parent: Node, index: int, feet: Vector2, dimensions: Vector2) -> Sprite2D:
	var texture := Paint.cell("landmarks",index,3,4)
	var sprite := Paint.place_image(parent,texture,Rect2((feet-Vector2(dimensions.x/2,dimensions.y))*SCALE,dimensions*SCALE))
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.modulate = Color("#dfe4f2") if index != 9 else Color("#7290ae")
	sprite.set_meta("bounds",Rect2(sprite.position,dimensions*SCALE))
	return sprite
