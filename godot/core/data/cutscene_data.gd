class_name CutsceneData
extends RefCounted
## Validates a cutscene script: known commands, required fields, cast and marks.

const FIELDS: Dictionary = {
	"backdrop": ["room"], "black": [], "place": ["actor", "at"], "move": ["actor", "to"], "fade_in": ["seconds"],
	"fade_out": ["seconds"], "caption": ["text", "seconds"], "say": ["who", "text"],
	"choice": ["who", "options"], "spotlight": ["hotspot", "seconds"], "sfx": ["id"], "music": ["id"],
	"title_card": ["text", "seconds"], "set_flag": ["flag"], "quest": ["id"], "control": ["actor"],
}


static func validate(d: Dictionary, c: DataCheck) -> void:
	c.str_of(d, "scene", "")
	var cast: Dictionary = c.dict(d.get("cast"), "cast")
	var marks: Dictionary = c.dict(d.get("marks"), "marks")
	for id: String in cast:
		var m: Dictionary = c.dict(cast[id], "cast." + id)
		c.str_of(m, "name", "cast." + id)
		if m.get("sprite") != null:
			c.res_file(str(m["sprite"]), "cast.%s.sprite" % id)
		if m.get("portrait") != null:
			c.vec(m["portrait"], 4, "cast.%s.portrait" % id)
	for k: String in marks:
		c.vec(marks[k], 2, "marks." + k)
	var script: Array = c.arr(d.get("script"), "script")
	commands(script, cast, marks, c, "script")
	var has_control: bool = false
	for cmd: Variant in script:
		if cmd is Dictionary and cmd.get("cmd") == "control":
			has_control = true
	if not has_control:
		c.fail("script", "needs a control command at the end")


static func commands(list: Array, cast: Dictionary, marks: Dictionary, c: DataCheck, field: String) -> void:
	for i: int in list.size():
		var f: String = "%s[%d]" % [field, i]
		var cmd: Dictionary = c.dict(list[i], f)
		var kind: String = c.str_of(cmd, "cmd", f)
		if not FIELDS.has(kind):
			c.fail(f + ".cmd", "unknown command " + kind)
			continue
		for k: String in FIELDS[kind]:
			c.has(cmd, k, f)
		if cmd.has("actor") and not cast.has(str(cmd["actor"])):
			c.fail(f + ".actor", "not in cast: " + str(cmd["actor"]))
		if cmd.has("who") and not cast.has(str(cmd["who"])):
			c.fail(f + ".who", "not in cast: " + str(cmd["who"]))
		for mk: String in ["at", "to"]:
			if cmd.has(mk) and kind in ["place", "move"] and not marks.has(str(cmd[mk])):
				c.fail("%s.%s" % [f, mk], "unknown mark " + str(cmd[mk]))
		if kind == "choice":
			var opts: Array = c.arr(cmd.get("options"), f + ".options")
			if opts.is_empty():
				c.fail(f + ".options", "needs at least one option")
			for j: int in opts.size():
				var o: Dictionary = c.dict(opts[j], "%s.options[%d]" % [f, j])
				c.str_of(o, "text", "%s.options[%d]" % [f, j])
				commands(c.arr(o.get("then", []), "%s.options[%d].then" % [f, j]), cast, marks, c, "%s.options[%d].then" % [f, j])
