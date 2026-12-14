extends Place
## A 640×360 test pattern: 1-px checker corners, a border, grids and colour bars.
## Shows whether the stage lands crisp on whole physical pixels at every scale.


func enter(t: Dictionary) -> void:
	super.enter(t)
	var size_px: Vector2i = Vector2i(640, 360)
	if t.get("stage") is Array:
		size_px = Vector2i(int(t["stage"][0]), int(t["stage"][1]))
	make_stage(size_px)
	var img := pattern(size_px)
	var spr := Sprite2D.new()
	spr.centered = false
	spr.texture = ImageTexture.create_from_image(img)
	stage.add_to_stage(spr)
	var label := Label.new()
	label.text = "test pattern %dx%d · scale %d×" % [size_px.x, size_px.y, stage.stage_scale()]
	label.position = Vector2(24, 16)
	if not Fx.capture_mode:
		ui.add_child(label)


func allows_autosave() -> bool:
	return false


func allows_pause() -> bool:
	return false


static func pattern(size_px: Vector2i) -> Image:
	var img := Image.create(size_px.x, size_px.y, false, Image.FORMAT_RGBA8)
	img.fill(Color("#101014"))
	for y: int in size_px.y:
		for x: int in size_px.x:
			var c: Color = Color("#101014")
			if x == 0 or y == 0 or x == size_px.x - 1 or y == size_px.y - 1:
				c = Color("#F2C24E")
			elif x < 32 and y < 32:
				c = Color.WHITE if (x + y) % 2 == 0 else Color.BLACK
			elif x % 32 == 0 or y % 32 == 0:
				c = Color("#3A3640")
			elif y > size_px.y - 40 and y < size_px.y - 8:
				var bars: Array[Color] = [Color("#ECE4D3"), Color("#C9A961"), Color("#B5473A"), Color("#7AB06A"), Color("#9AA6B8"), Color("#8E6F34")]
				c = bars[(x * bars.size()) / size_px.x]
			img.set_pixel(x, y, c)
	return img
