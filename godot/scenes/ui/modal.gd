class_name Modal
extends Control
## Base for dialogs: a full-screen dimmer and a Panel9 at a fixed rect.

signal closed

var panel: Panel9
var title_label: Label


func _init(rect: Rect2 = Rect2(560, 300, 800, 480), dim: float = 0.55, title: String = "") -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	panel = Panel9.new()
	panel.position = rect.position
	panel.size = rect.size
	add_child(panel)
	if not title.is_empty():
		title_label = Label.new()
		title_label.text = title
		title_label.add_theme_font_override("font", Palette.display())
		title_label.add_theme_font_size_override("font_size", 56)
		title_label.add_theme_color_override("font_color", Color("#ECE4D3"))
		title_label.position = Vector2(48, 24)
		panel.add_child(title_label)


func close() -> void:
	closed.emit()
	queue_free()
