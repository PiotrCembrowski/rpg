class_name Palette
extends RefCounted
## Colours of the shared UI kit, read from the theme (type "Ashen").

static var _theme: Theme = null


static func c(key: String) -> Color:
	if _theme == null:
		_theme = load("res://ui/theme/ashen_theme.tres") as Theme
	if _theme.has_color(key, "Ashen"):
		return _theme.get_color(key, "Ashen")
	push_error("Palette: no colour '%s'" % key)
	return Color.MAGENTA


static func regular() -> Font:
	return load("res://ui/theme/pixelify_regular.tres") as Font


static func bold() -> Font:
	return load("res://ui/theme/pixelify_bold.tres") as Font


static func display() -> Font:
	return load("res://ui/theme/jacquard.tres") as Font
