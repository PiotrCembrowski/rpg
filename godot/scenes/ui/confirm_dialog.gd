class_name ConfirmDialog
extends Modal
## A question with Yes / No. `answered` carries true for Yes.

signal answered(yes: bool)

var list: ChoiceList


func _init(question: String = "", yes_text: String = "Yes", no_text: String = "No", default_yes: bool = false) -> void:
	super._init(Rect2(510, 380, 900, 320))
	var q := Label.new()
	q.text = question
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q.position = Vector2(48, 40)
	q.size = Vector2(804, 120)
	q.add_theme_font_size_override("font_size", 32)
	q.add_theme_color_override("font_color", Color("#DDD5C4"))
	panel.add_child(q)
	list = ChoiceList.new()
	list.font_size = 36
	list.spacing = 52.0
	list.position = Vector2(110, 170)
	list.size = Vector2(500, 104)
	panel.add_child(list)
	list.set_items([yes_text, no_text], [], 0 if default_yes else 1)
	list.chosen.connect(func(i: int) -> void: _answer(i == 0))
	list.cancelled.connect(func() -> void: _answer(false))


func _answer(yes: bool) -> void:
	answered.emit(yes)
	close()


## Shows the dialog over `parent` and waits for the answer.
static func ask(parent: Node, question: String) -> bool:
	var d := ConfirmDialog.new(question, Data.text("confirm.yes"), Data.text("confirm.no"))
	parent.add_child(d)
	var yes: bool = await d.answered
	return yes
