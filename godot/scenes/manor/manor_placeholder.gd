class_name ManorPlaceholder
extends FlatScene
## A Morlaine House node without art: FlatScene over a room built by PlaceholderRoom.
## Exits carry the target's name; key items lying here are offered with a Take choice.

const LABEL_SIZE: int = 21

var _labels: Control


func _load(t: Dictionary) -> void:
	manor_node = str(t.get("manor", "E1"))
	scene_id = ""
	data = PlaceholderRoom.build(manor_node, LocationGraph.shared())


func _texture(key: String) -> Texture2D:
	return ImageTexture.create_from_image(data["_images"][key])


func enter(t: Dictionary) -> void:
	await super.enter(t)
	_labels = Control.new()
	_labels.name = "ExitLabels"
	_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_labels.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(_labels)
	ui.move_child(_labels, 0)
	_refresh_labels()


## Exit names in the UI layer, centred on each exit's label point; locked ones dimmed.
func _refresh_labels() -> void:
	for c: Node in _labels.get_children():
		c.queue_free()
	var f: Font = Palette.regular()
	for e: Dictionary in exits:
		var d: Dictionary = e["data"]
		var l := Label.new()
		l.text = str(d["label"])
		l.add_theme_font_override("font", f)
		l.add_theme_font_size_override("font_size", LABEL_SIZE)
		var open: bool = LockRules.is_open(GameState, d.get("locked"))
		l.add_theme_color_override("font_color", Color("#EAC989") if open else Color("#A49B90"))
		l.add_theme_constant_override("outline_size", 5)
		l.add_theme_color_override("font_outline_color", Color("#09090B"))
		l.add_theme_color_override("font_shadow_color", Color("#0A0908"))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 2)
		var w: float = f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
		var at: Vector2 = stage.stage_to_ui(Vector2(float(d["labelAt"][0]), float(d["labelAt"][1])))
		l.position = (at - Vector2(w / 2.0, LABEL_SIZE / 2.0)).round()
		_labels.add_child(l)


func _update_location() -> void:
	GameState.location = {"kind": "manor", "manor_node": manor_node, "position": hero.sim_pos,
		"name": str(data.get("name", manor_node))}


func examine_hotspot(h: Dictionary) -> void:
	var left: Array[Dictionary] = _items_left(h)
	if left.is_empty():
		show_examine(h["text"], h["bounds"])
		return
	var k: Dictionary = left[0]
	var dv := DialogueView.new()
	dv.standalone = true
	ui.add_child(dv)
	await get_tree().process_frame
	await dv.say(str(data.get("name", "")), str(h["text"]))
	var opts: Array[String] = ["%s %s" % [Data.text("prompt.take"), k["item"]], Data.text("prompt.leave")]
	var pick: int = await dv.choose(str(data.get("name", "")), opts)
	dv.queue_free()
	if pick == 0:
		take(k)


func take(k: Dictionary) -> void:
	GameState.set_flag(taken_flag(manor_node, str(k["id"])))
	GameState.give_item(str(k["id"]))
	Toast.show_on(ui, Data.text("manor.taken") % str(k["item"]))
	_refresh_labels()


static func taken_flag(node_id: String, item_id: String) -> String:
	return "taken_%s_%s" % [item_id, node_id]


func _items_left(h: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for hs: Dictionary in data.get("hotspots", []):
		if hs["id"] == h["id"]:
			for k: Dictionary in hs.get("take", []):
				if not str(k["id"]).is_empty() and not GameState.flag(taken_flag(manor_node, str(k["id"]))):
					out.append(k)
	return out
