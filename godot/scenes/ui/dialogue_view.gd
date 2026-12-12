class_name DialogueView
extends Control
## Dialogue box at x 48–1872, y 792–1044 (UI units): portrait at 6× in a gold frame,
## speaker name, typewriter text (40 chars/s, pauses after . ? !), a blinking ▼ when done,
## and choices inside the box with a gold ">" cursor.

signal advanced
signal choice_made(index: int)

const RECT := Rect2(48, 792, 1824, 252)
const CPS: float = 40.0
const PUNCT_PAUSE: float = 0.22
const PORTRAIT_SCALE: int = 6

var speaker: String = ""
var lines := PackedStringArray()
var shown: float = 0.0  # characters revealed
var total: int = 0
var done: bool = false
var choices: Array[String] = []
var choice_index: int = 0
var speed_mult: float = 1.0  # fast-forward (hold confirm) ×4
var paused: bool = false
var portrait: TextureRect
## Outside cutscenes (talking to people) the box reads confirm/cancel itself.
var standalone: bool = false
var _pause_left: float = 0.0
var _blink: float = 0.0
var _font: Font
var _bold: Font
var _text_x: float = 210.0


func _init() -> void:
	position = RECT.position
	size = RECT.size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = Palette.regular()
	_bold = Palette.bold()
	portrait = TextureRect.new()
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.position = Vector2(30, 42)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portrait)


func cps() -> float:
	var base: float = CPS * (2.0 if Settings.text_speed == "fast" else 1.0)
	return base * speed_mult


## Shows a line and waits until the player advances past it.
func say(who_name: String, text: String, tex: Variant = null, crop: Variant = null) -> void:
	show_line(who_name, text, tex, crop)
	await advanced


func show_line(who_name: String, text: String, tex: Variant = null, crop: Variant = null) -> void:
	speaker = who_name
	choices = []
	_set_portrait(tex, crop)
	lines = DialogueLayout.wrap(text, _font, DialogueLayout.FONT_SIZE, size.x - _text_x - 48)
	total = 0
	for l: String in lines:
		total += l.length()
	shown = 0.0
	done = false
	_pause_left = 0.0
	visible = true
	queue_redraw()


## Shows options inside the box; returns the chosen index.
func choose(who_name: String, options: Array[String], tex: Variant = null, crop: Variant = null) -> int:
	speaker = who_name
	_set_portrait(tex, crop)
	lines = PackedStringArray()
	choices = options
	choice_index = 0
	done = true
	visible = true
	queue_redraw()
	var i: int = await choice_made
	return i


func _set_portrait(tex: Variant, crop: Variant) -> void:
	if tex is Texture2D and crop is Array and (crop as Array).size() == 4:
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(float(crop[0]), float(crop[1]), float(crop[2]), float(crop[3]))
		portrait.texture = at
		portrait.size = at.region.size * PORTRAIT_SCALE
		portrait.visible = true
		_text_x = portrait.position.x + portrait.size.x + 36
	else:
		portrait.visible = false
		_text_x = 48.0


## Confirm: completes a typing line first, then advances.
func advance() -> void:
	if not visible:
		return
	if not choices.is_empty():
		choice_made.emit(choice_index)
		return
	if not done:
		shown = total
		done = true
		queue_redraw()
		return
	advanced.emit()


func move_choice(dir: int) -> void:
	if choices.is_empty():
		return
	choice_index = posmod(choice_index + dir, choices.size())
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_blink += delta
	if paused or done:
		queue_redraw()
		return
	if _pause_left > 0.0:
		_pause_left -= delta * speed_mult
		return
	var before: int = int(shown)
	shown = minf(total, shown + delta * cps())
	var after: int = int(shown)
	if after > before:
		var ch: String = _char_at(after - 1)
		if ch in [".", "?", "!"] and after < total:
			_pause_left = PUNCT_PAUSE
	if after >= total:
		done = true
	queue_redraw()


func _char_at(i: int) -> String:
	var n: int = i
	for l: String in lines:
		if n < l.length():
			return l[n]
		n -= l.length()
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if not standalone or not visible:
		return
	if not choices.is_empty() and (event.is_action_pressed("move_up", true) or event.is_action_pressed("move_down", true)):
		move_choice(-1 if event.is_action_pressed("move_up", true) else 1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("confirm") or event.is_action_pressed("interact") or event.is_action_pressed("cancel"):
		advance()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not choices.is_empty():
		var i: int = _choice_at(event.position)
		if i >= 0 and i != choice_index:
			choice_index = i
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not choices.is_empty():
			var i: int = _choice_at(event.position)
			if i >= 0:
				choice_index = i
				choice_made.emit(i)
		else:
			advance()
		accept_event()


func _choice_at(p: Vector2) -> int:
	var y0: float = 76.0
	var i: int = int(floor((p.y - y0 + 8) / DialogueLayout.LINE_H))
	return i if i >= 0 and i < choices.size() and p.x > _text_x - 40 else -1


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(3.0), Color("#0A0908"))
	draw_rect(r, Color(10 / 255.0, 9 / 255.0, 8 / 255.0, 0.9))
	draw_rect(r.grow(-1.5), Color("#4A4128"), false, 3.0)
	if portrait.visible:
		draw_rect(Rect2(portrait.position - Vector2(6, 6), portrait.size + Vector2(12, 12)), Color("#8E6F34"))
		draw_rect(Rect2(portrait.position, portrait.size), Color("#0A0908"))
	var y: float = 30.0 + _bold.get_ascent(DialogueLayout.NAME_SIZE)
	if not speaker.is_empty():
		draw_string(_bold, Vector2(_text_x, y), speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, DialogueLayout.NAME_SIZE, Color("#D8BC78"))
	var ty: float = 76.0 + _font.get_ascent(DialogueLayout.FONT_SIZE)
	if not choices.is_empty():
		for i: int in choices.size():
			var col: Color = Color("#F2C24E") if i == choice_index else Color("#A89F8E")
			if i == choice_index:
				draw_string(_font, Vector2(_text_x - 30, ty + i * DialogueLayout.LINE_H), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, DialogueLayout.FONT_SIZE, Color("#C9A961"))
			draw_string(_font, Vector2(_text_x, ty + i * DialogueLayout.LINE_H), choices[i], HORIZONTAL_ALIGNMENT_LEFT, -1, DialogueLayout.FONT_SIZE, col)
		return
	var left: int = int(shown)
	for i: int in lines.size():
		if left <= 0:
			break
		var part: String = lines[i].substr(0, left)
		left -= lines[i].length()
		draw_string(_font, Vector2(_text_x, ty + i * DialogueLayout.LINE_H), part, HORIZONTAL_ALIGNMENT_LEFT, -1, DialogueLayout.FONT_SIZE, Color("#DDD5C4"))
	if done and int(_blink * 2.5) % 2 == 0:
		var c := Vector2(size.x - 42, size.y - 34)
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(18, 0), c + Vector2(9, 12)]), Color("#C9A961"))
