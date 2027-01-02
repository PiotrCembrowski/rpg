extends RefCounted
## Registration in the local pixel coordinates of each painted atlas cell.
## Torso and equipment cut lines follow the actual silhouette. Long bones
## use tapered cuts so the same paint can flex at elbows, knees and ankles.
var atlas: Texture2D
var region: Rect2
var mesh := {}
var uv := {}
var bones := {}
var hip: Vector2
var neck: Vector2
var eye: Vector2
var hand: Vector2
var offhand: Vector2
var tip: Vector2
var patches := {}
var weapon := false
var shade: Color
var kind: String
var height: float


func _init(id: String) -> void:
	var figure: AtlasTexture = Paint.figure(id)
	atlas = figure.atlas
	region = figure.region
	height = region.size.y
	match id:
		"skeleton":
			_body("bone","b8d7d1",[151,137,166,43,182,23],
				[116,52,150,32,186,52,192,88,167,105,159,119,181,128,176,166,119,163,125,124,141,111,118,92],
				[144,1,190,0,193,35,180,48,154,40])
			_cut("jaw",[160,32,184,39,184,47,174,49,158,40])
			_cut("shield",[174,102,214,72,239,90,221,219,182,166])
			_cut("cloth",[127,116,169,123,181,194,163,183,140,266,126,217,111,189])
			_arms([131,56,92,100,86,158,21,10,8],[180,65,191,102,207,133,10,8,7])
			_cut("hand",[74,152,87,143,103,156,91,177,71,166])
			_legs([136,149,116,206,90,287,19,10,7],[165,145,185,206,174,280,14,9,7])
			_blade([203,263],[62,153,67,145,96,164,103,157,110,162,107,169,181,230,206,266,92,176,81,192,75,187,86,172])
		"zombie":
			_body("rot","81964d",[143,138,186,42,210,25],
				[123,51,169,30,201,57,177,106,155,113,179,156,203,187,172,221,137,183,106,196,104,144],
				[162,30,186,5,222,6,224,53,203,55,183,46])
			_cut("jaw",[193,35,218,40,218,54,199,50])
			_cut("cloth",[101,166,122,115,166,135,194,178,171,205,147,269,86,254,109,212])
			_arms([146,54,100,92,81,151,23,16,7],[190,68,198,122,231,160,11,8,5])
			_cut("hand",[76,141,88,142,99,167,87,189,60,182,62,162])
			_legs([146,159,135,209,82,284,32,16,8],[163,158,195,198,188,279,24,16,7])
		"drowned","drowned_fisherman":
			_body("tide","46bbc7",[155,158,174,49,195,29],
				[105,58,150,24,183,51,215,75,224,125,211,167,192,199,102,194,87,117],
				[145,28,164,1,207,2,207,54,178,63])
			_cut("cloth",[97,151,211,147,210,211,187,200,158,276,145,233,90,251,70,200])
			_cut("cape",[153,24,106,22,72,90,45,208,27,267,95,217,116,101])
			_arms([125,60,91,125,95,170,23,18,14],[202,80,224,124,238,172,14,9,7])
			_legs([132,181,111,233,102,282,30,20,13],[175,178,177,228,176,278,24,16,12])
			_cut("anchor",[230,165,245,165,243,210,276,225,246,279,202,245,224,210])
		_:
			_others(id)
	# Under the original weapon, borrow the adjacent greave or cloth.
	# Each patch stays attached to the same moving plate, including on recoil.
	if weapon:
		for key: String in ["back0","back1","front0","front1","cloth","cape","chest"]:
			if mesh.has(key):
				_cover(key,"blade",Vector2(-13,15))
	if id=="bandit_crossbow":
		_cover("chest","bow",Vector2(0,22))
	if not mesh.has("hand"):
		_box("hand",hand,Vector2(14,17))


func _body(style: String,hex: String,j: Array,torso: Array,head: Array) -> void:
	kind = style
	shade = Color(hex)
	hip = Vector2(j[0],j[1])
	neck = Vector2(j[2],j[3])
	eye = Vector2(j[4],j[5])
	_cut("chest",torso)
	_cut("head",head)


func _arms(near: Array,far: Array) -> void:
	hand = _chain("arm",near)
	offhand = _chain("far",far)
	_box("farhand",offhand,Vector2(10,12))



func _legs(back: Array,front: Array) -> void:
	for key in ["back","front"]:
		var ankle := _chain(key,back if key=="back" else front)
		_box(key+"foot",ankle+Vector2(10,8),Vector2(30,14))


func _chain(key: String,coords: Array) -> Vector2:
	var end: Vector2
	for i in 2:
		var j := i*2
		var start := Vector2(coords[j],coords[j+1])
		end = Vector2(coords[j+2],coords[j+3])
		var name := key+str(i)
		bones[name] = [start,end]
		var along := (end-start).normalized()
		var n := along.orthogonal()
		var a: Vector2 = start-along*coords[6+i]*0.55
		var b: Vector2 = end+along*coords[7+i]*0.5
		var w: Vector2 = n*coords[6+i]
		var h: Vector2 = n*coords[7+i]
		_register(name,[a-w*0.68,a+w*0.68,start+w,b+h*0.75,b-h*0.75,start-w])
	return end


func _blade(point: Array,line: Array) -> void:
	weapon = true
	tip = Vector2(point[0],point[1])
	_cut("blade",line)


func _box(key: String,center: Vector2,r: Vector2) -> void:
	_register(key,[center-r,center+Vector2(r.x,-r.y),center+r,center+Vector2(-r.x,r.y)])


func _cut(key: String,coords: Array) -> void:
	var points := []
	for i in range(0,coords.size(),2):
		points.append(Vector2(coords[i],coords[i+1]))
	_register(key,points)


func _register(key: String,points: Array) -> void:
	var tex := PackedVector2Array()
	for p: Vector2 in points:
		tex.append((region.position+p.clamp(Vector2.ONE,region.size-Vector2.ONE))/atlas.get_size())
	mesh[key] = PackedVector2Array(points)
	uv[key] = tex


func _others(id: String) -> void:
	match id:
		"bandit","hooligan":
			_body("steel","bfc3ca",[153,141,174,42,195,26],
				[116,53,158,29,203,62,185,121,216,159,165,190,108,159],
				[140,28,165,1,206,0,208,55,193,78,152,55])
			_cut("cape",[163,26,109,49,32,175,53,168,41,227,101,187,154,83])
			_cut("cloth",[129,124,193,136,208,176,174,198,150,178,116,193,103,158])
			_arms([145,64,100,115,98,162,20,15,12],[184,75,199,124,218,168,16,10,9])
			_legs([134,158,116,221,94,283,24,17,13],[182,166,212,214,209,279,25,17,13])
			_blade([220,209],[68,147,78,141,105,159,117,151,121,157,114,165,176,194,225,209,192,218,163,209,110,179,98,189,92,182,98,170])
		"bandit_crossbow":
			_body("bolt","bfc3ca",[151,137,156,46,181,32],
				[110,60,146,27,194,61,195,117,212,168,168,203,99,172],
				[125,36,140,1,194,1,199,18,187,57,162,67])
			_cut("cape",[144,26,100,59,80,150,35,221,69,214,66,273,115,213,147,72])
			_cut("bow",[132,75,172,80,206,92,270,105,282,116,220,114,187,111,135,105])
			_arms([129,66,115,108,184,106,23,16,11],[182,71,193,127,223,119,17,12,9])
			_legs([140,165,119,223,103,286,25,19,12],[178,165,204,217,198,279,23,15,13])
		"werewolf":
			_body("beast","d39b4d",[146,148,199,44,255,41],
				[101,51,169,3,226,32,196,101,164,119,172,155,119,177,89,138],
				[155,16,203,0,248,3,289,44,269,64,262,76,246,74,210,63,183,71])
			_cut("jaw",[229,49,255,53,272,73,262,83,237,67])
			_cut("cape",[187,21,128,26,47,122,104,101,62,158,127,123])
			_cut("cloth",[97,109,159,125,179,174,116,240,126,180,92,170])
			_arms([153,50,82,92,69,153,29,20,15],[183,87,216,142,250,183,21,13,12])
			_cut("hand",[50,138,88,135,105,177,86,201,45,204])
			_legs([128,151,125,195,65,278,33,23,14],[157,156,217,193,190,270,25,19,15])
			_cut("backfoot",[50,243,79,248,102,304,35,306])
		"vampire":
			_body("blood","c3294b",[175,151,176,42,190,26],
				[135,58,172,32,206,59,210,127,202,179,144,191,134,115],
				[135,29,158,1,196,1,205,43,188,57,169,51])
			_cut("cape",[175,42,135,51,9,205,59,192,14,300,88,312,124,283,158,154])
			_cut("cloth",[181,72,211,74,240,242,217,305,192,230])
			_arms([152,80,141,122,151,176,17,12,10],[200,78,214,121,222,174,10,8,7])
			_legs([162,170,140,239,130,300,19,14,11],[186,171,187,235,191,294,15,13,12])
		"necromancer":
			_body("ritual","6bbe71",[162,169,155,65,176,45],
				[113,77,162,43,193,75,215,221,219,314,91,309,134,204,113,139],
				[123,9,169,0,197,72,182,92,152,72,136,60])
			_cut("cape",[143,51,93,76,11,190,63,163,12,248,47,237,16,313,139,308,164,95])
			_cut("cloth",[121,117,164,171,145,309,33,312,87,275])
			_cut("staff",[205,28,222,6,260,6,269,48,244,79,228,161,222,308,212,308,225,147,227,74])
			_arms([128,99,124,146,141,185,24,18,13],[189,98,201,133,232,114,14,12,9])
		"marine_ghost":
			_body("spirit","46bbc7",[164,131,180,55,201,32],
				[122,51,179,37,206,58,209,135,188,184,120,168],
				[134,25,169,1,223,1,219,27,211,32,220,74,186,60])
			_cut("cape",[171,26,103,39,42,130,83,120,24,209,68,181,35,255,118,184])
			_cut("cloth",[110,131,212,144,229,227,191,190,137,260,144,220,55,304])
			_arms([143,73,121,118,121,165,22,17,12],[199,74,216,129,237,166,14,10,9])
			_legs([143,168,137,218,124,283,22,16,12],[187,172,203,221,203,277,19,13,11])
			_blade([254,237],[87,146,100,142,128,164,144,150,148,158,137,171,170,198,211,220,263,237,209,235,155,208,128,182,118,193,109,185,117,175])
		"wraith":
			_body("spirit","7948a8",[151,165,162,51,189,32],
				[119,54,156,28,192,58,217,214,171,239,111,271,145,214,98,239,120,143],
				[140,41,159,3,188,2,205,22,190,73,164,61])
			_cut("cape",[170,31,116,45,9,140,53,117,2,209,76,179,19,251,107,207,150,114])
			_cut("cloth",[115,158,207,127,195,226,158,270,119,294,93,295,57,303,103,244,32,301])
			_arms([147,63,120,98,151,129,19,12,10],[182,66,212,108,245,123,17,12,8])
			_cut("hand",[140,125,155,112,178,134,166,156,139,151])
		"revenant":
			_body("armor","c2a264",[145,157,155,56,177,38],
				[102,63,157,40,189,84,183,145,204,228,129,204,99,159],
				[129,9,164,1,195,13,181,67,153,64,135,41])
			_cut("cape",[149,40,99,59,21,229,68,188,35,291,127,218])
			_cut("cloth",[108,134,178,143,194,224,152,194,135,263,102,246])
			_arms([128,72,99,123,109,180,27,19,12],[181,84,190,134,204,176,15,10,9])
			_legs([136,161,121,227,111,300,25,15,13],[173,171,187,226,187,292,20,14,12])
			_blade([251,313],[72,154,81,149,119,182,133,172,142,179,135,188,233,283,258,321,216,288,120,200,105,213,99,207,110,191])
		"ghoul":
			_body("rot","a36a62",[129,147,203,73,245,61],
				[95,117,124,66,198,46,214,79,174,106,146,146,118,182,91,157],
				[179,63,208,34,258,38,259,92,235,100,213,82])
			_cut("jaw",[225,72,254,79,253,99,229,96])
			_cut("cloth",[87,119,157,149,150,248,125,215,99,246,72,211])
			_arms([165,76,117,128,168,205,23,13,10],[202,98,198,141,249,177,15,10,7])
			_cut("hand",[151,201,173,191,201,247,189,281,151,262])
			_legs([112,158,100,216,43,297,28,21,9],[148,153,212,204,183,287,22,15,11])
		"brawler":
			_body("fist","d39b4d",[146,151,153,37,183,25],
				[100,49,147,28,209,54,180,125,192,172,107,183,111,121],
				[135,20,155,0,204,2,195,57,166,51])
			_arms([119,59,88,104,151,76,23,18,12],[195,65,216,108,230,62,18,14,12])
			_legs([124,153,103,222,80,294,26,20,14],[168,152,199,218,199,281,25,18,14])
		"thief":
			_body("knife","bfc3ca",[155,149,166,49,190,32],
				[113,67,162,34,198,58,197,149,170,180,112,169],
				[128,38,161,3,192,4,218,31,192,33,179,66,141,58])
			_cut("cape",[148,41,94,78,57,244,101,225,140,157])
			_arms([130,68,97,103,106,165,18,12,10],[185,77,201,114,215,175,11,10,7])
			_legs([137,146,119,224,98,293,25,16,13],[175,149,182,216,178,290,24,15,12])
			_blade([144,205],[97,158,105,153,121,167,128,164,130,170,125,174,147,207,111,179,104,184,98,181])


func _cover(key: String,mask: String,shift: Vector2) -> void:
	var expanded := Geometry2D.offset_polygon(mesh[mask],2.5)
	if expanded.is_empty():
		return
	var pieces := Geometry2D.intersect_polygons(mesh[key],expanded[0])
	for poly in pieces:
		if Geometry2D.triangulate_polygon(poly).is_empty():
			continue
		var name := "patch%d"%mesh.size()
		mesh[name] = poly
		var coords := PackedVector2Array()
		for v in poly:
			coords.append((region.position+(v+shift).clamp(Vector2.ONE,region.size-Vector2.ONE))/atlas.get_size())
		uv[name] = coords
		if not patches.has(key):
			patches[key] = []
		patches[key].append(name)
