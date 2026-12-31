extends RefCounted
## Cut lines in Paint.figure source pixels. The pivots are in bind-pose space.
## Separate the weapon from the glove, so the wrist can turn without stretching it.
const PLATES := {
"aldric":{
	"cape":[20,218,101,96,116,52,151,35,180,69,178,252,117,310,30,310],
	"boot":[171,190,206,173,226,245,225,279,256,309,197,311,184,257],
	"leg":[144,157,184,170,151,237,139,311,110,311,115,239],
	"body":[118,63,148,40,198,49,222,87,206,109,218,189,200,215,181,190,169,172,137,182,133,123,111,85],
	"head":[145,6,216,1,209,59,190,76,151,52],
	"upper":[108,96,126,56,151,54,181,74,154,100,141,127,111,120],
	"lower":[113,110,142,117,139,148,149,164,119,171,108,138],
	"hand":[116,149,138,150,149,170,137,183,120,176],
	"shield":[202,101,239,82,272,106,254,214,238,238,214,181],
	"blade":[115,196,129,181,130,165,141,161,146,179,161,172,164,181,151,187,198,302,188,306,134,193,119,202]},
"garron":{
	"leg":[91,192,146,201,125,263,112,312,77,311,84,252],
	"boot":[142,211,194,205,192,267,219,299,215,311,164,311,158,266],
	"body":[92,71,122,44,174,56,199,92,193,140,211,241,167,248,142,231,123,248,78,243,102,170,93,123],
	"head":[127,12,187,11,190,67,170,81,130,53],
	"upper":[74,113,94,65,123,64,142,88,123,122,109,139,80,136],
	"lower":[78,114,108,119,124,165,94,184,75,151],
	"hand":[92,162,112,158,125,178,105,195,90,183],
	"grip":[205,105,223,99,233,122,219,132,205,124],
	"blade":[203,43,219,0,234,43,224,53,223,109,214,108,214,55]},
"elira":{
	"cape":[36,232,116,80,91,36,145,27,153,58,126,126,121,208,99,287,39,310],
	"leg":[134,198,171,207,146,251,145,312,111,311,115,253],
	"boot":[165,195,205,179,207,266,239,303,227,310,181,309,174,243],
	"body":[120,67,152,45,185,61,208,102,197,130,218,196,179,215,168,195,136,215,123,201,140,129],
	"head":[136,13,203,8,195,57,176,77,141,51],
	"upper":[122,127,133,80,155,72,170,93,150,129],
	"lower":[127,119,148,119,156,163,137,170,129,149],
	"hand":[134,158,153,154,158,177,142,185,135,174],
	"grip":[216,159,230,151,242,164,233,179,220,174]},
"malachai":{
	"cape":[32,270,99,62,149,31,149,73,108,148,104,224,163,301,37,310],
	"boot":[135,220,194,221,214,308,148,308],
	"leg":[93,216,144,234,133,304,52,305],
	"body":[101,66,135,45,167,61,191,90,200,182,210,302,165,306,123,293,76,308,94,167],
	"head":[123,10,183,15,192,113,163,90,134,66],
	"upper":[86,140,101,69,129,72,142,127,102,160],
	"lower":[99,141,108,118,131,117,143,166,123,176],
	"hand":[116,159,134,159,144,182,134,191,120,183],
	"grip":[201,98,220,94,230,111,220,124,204,120],
	"blade":[179,37,199,22,208,0,223,0,234,23,248,32,237,51,223,58,230,88,218,98,210,90,201,63,208,54]}
}

# Shoulder, elbow, wrist, far hand and neck. Near arm is always in front of the chest.
const JOINTS := {
	"aldric":[Vector2(144,77),Vector2(126,117),Vector2(133,166),Vector2(226,138),Vector2(176,52)],
	"elira":[Vector2(150,87),Vector2(138,121),Vector2(145,169),Vector2(229,165),Vector2(168,50)],
	"garron":[Vector2(115,86),Vector2(91,124),Vector2(107,177),Vector2(219,116),Vector2(151,57)],
	"malachai":[Vector2(114,89),Vector2(118,131),Vector2(131,173),Vector2(215,109),Vector2(151,58)]
}

# Borrow adjacent folds of cloth or cuirass to cover the resting hand
# where the moving sleeve uncovers the original painted figure.
const UNDERLAY := {
	"malachai":[[101,82,130,79,149,201,97,240],[68,223,105,215,134,283,88,286]],
	"elira":[[127,98,158,97,166,188,128,196],[160,99,187,97,191,185,158,185]],
	"garron":[[92,76,131,68,135,190,96,206,87,131],[128,73,167,73,168,190,125,195,126,118]],
	"aldric":[[123,86,149,77,159,175,134,184],[155,80,183,82,187,173,149,171]]
}

var points := {}
var uv := {}
var texture: Texture2D


func _init(role: String) -> void:
	var figure: AtlasTexture = Paint.figure(role)
	texture = figure.atlas
	var cover: Array = UNDERLAY[role]
	points["lining"] = PackedVector2Array()
	uv["lining"] = PackedVector2Array()
	for i in range(0,cover[0].size(),2):
		points.lining.append(Vector2(cover[0][i],cover[0][i+1]))
		var texel := Vector2(cover[1][i],cover[1][i+1])
		uv.lining.append((figure.region.position+texel)/texture.get_size())
	for key: String in PLATES[role]:
		var data: Array = PLATES[role][key]
		var xy := PackedVector2Array()
		var coords := PackedVector2Array()
		for i in range(0,data.size(),2):
			var p := Vector2(data[i],data[i+1])
			xy.append(p)
			# Keep the resting sword outside the boot and rear greave samples.
			if role=="aldric" and key=="leg":
				p.x = [136,144,148,139,110,115][i/2]
			if role=="aldric" and key=="boot":
				p.x = [166,206,226,225,249,199,196][i/2]
			coords.append((figure.region.position+p)/texture.get_size())
		points[key] = xy
		uv[key] = coords
