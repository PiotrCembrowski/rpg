class_name DialogueLayout
extends RefCounted
## Greedy word wrap with the real font metrics (the box shows at most 3 lines).

const MAX_LINES: int = 3
const FONT_SIZE: int = 32
const NAME_SIZE: int = 32
const TEXT_W: float = 1500.0
const LINE_H: float = 46.0


static func wrap(text: String, font: Font, size: int = FONT_SIZE, width: float = TEXT_W) -> PackedStringArray:
	var lines := PackedStringArray()
	var cur: String = ""
	for word: String in text.split(" ", false):
		var trial: String = word if cur.is_empty() else cur + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width or cur.is_empty():
			cur = trial
		else:
			lines.append(cur)
			cur = word
	if not cur.is_empty():
		lines.append(cur)
	return lines
