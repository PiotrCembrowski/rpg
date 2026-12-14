class_name ExportCheck
extends RefCounted
## `--verify-export`: proves an exported build carries its data. Reads every JSON under
## res://data through FileAccess (as the game does), every .bin under res://assets, and every
## data image (walk masks, light maps, water mask) through load().get_image(). Also checks
## that Data validated cleanly. Returns {ok, json, bin, images, errors}.

const DATA_IMAGES: Array[String] = ["walkmask.png", "lightmap.png", "walk.png", "floor.png", "water_mask.png"]


static func run() -> Dictionary:
	var files: Array[String] = []
	_walk("res://data", files)
	_walk("res://assets", files)
	var errors: Array[String] = []
	var n_json: int = 0
	var n_bin: int = 0
	var n_img: int = 0
	for p: String in files:
		if p.ends_with(".json"):
			n_json += 1
			if JsonIO.read(p) == null:
				errors.append("%s: %s" % [p, JsonIO.last_error])
		elif p.ends_with(".bin"):
			n_bin += 1
			if FileAccess.get_file_as_bytes(p).is_empty():
				errors.append("%s: empty or missing" % p)
		else:
			var base: String = p.trim_suffix(".import").trim_suffix(".remap")
			if base.get_file() in DATA_IMAGES and p.ends_with(".import"):
				n_img += 1
				var tex: Texture2D = load(base) as Texture2D
				if tex == null or tex.get_image() == null:
					errors.append("%s: cannot read the image" % base)
	if n_json == 0:
		errors.append("no JSON files in res://data")
	if n_bin == 0:
		errors.append("no .bin files in res://assets")
	for e: String in Data.errors:
		errors.append("Data: " + e)
	return {"ok": errors.is_empty(), "json": n_json, "bin": n_bin, "images": n_img, "errors": errors}


## Lists files recursively. In an export, imported files appear as `x.png.import`.
static func _walk(dir: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for f: String in da.get_files():
		out.append(dir.path_join(f))
	for d: String in da.get_directories():
		_walk(dir.path_join(d), out)
