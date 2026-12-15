class_name LockRules
extends RefCounted
## Lock text → condition (data/design/locks.json): flag:<id>, item:<id>, time>=<phase>,
## quest:<id>.done | quest:<id>.<step>, never. Unknown text counts as locked and is logged once.

static var _logged: Dictionary[String, bool] = {}


static func condition_for(text: String) -> String:
	var locks: Dictionary = Data.locks().get("locks", {})
	if locks.has(text):
		return str(locks[text])
	if not _logged.has(text):
		_logged[text] = true
		push_warning("locks.json has no condition for lock text: \"%s\" (treated as locked)" % text)
	return "never"


## A null or empty lock is open.
static func is_open(gs: Node, lock_text: Variant) -> bool:
	if lock_text == null or str(lock_text).is_empty():
		return true
	return evaluate(gs, condition_for(str(lock_text)))


static func evaluate(gs: Node, cond: String) -> bool:
	if cond == "never" or cond.is_empty():
		return false
	if cond.begins_with("time>="):
		return TimeOfDay.at_or_after(gs.time_hours, cond.substr(6))
	var parts: PackedStringArray = cond.split(":", true, 1)
	if parts.size() != 2:
		return false
	match parts[0]:
		"flag":
			return gs.flag(parts[1])
		"item":
			return gs.has_item(parts[1])
		"quest":
			var qs: PackedStringArray = parts[1].split(".", true, 1)
			var st: Dictionary = gs.quests.get(qs[0], {})
			if qs.size() == 1 or qs[1] == "done":
				return st.get("state", "") == "done"
			return st.get("steps", {}).get(qs[1], "todo") == "done"
	return false
