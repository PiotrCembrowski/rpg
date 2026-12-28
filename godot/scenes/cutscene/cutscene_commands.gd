class_name CutsceneCommands
extends RefCounted
## The cutscene commands, one small class each (timings: legacy 4_prologue_cutscene.md §1).


## A temporary shot in another room without visiting it or changing the party's save location.
class Backdrop extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		if is_instance_valid(ctx.player.backdrop):
			ctx.player.backdrop.queue_free()
		if d.room == "":
			return
		var room := Data.scene_json(d.room)
		var shot := Node2D.new()
		shot.z_index = 45
		ctx.player.backdrop = shot
		ctx.scene.stage.add_to_stage(shot)
		var bg := Sprite2D.new()
		bg.centered = false
		bg.texture = load(JsonIO.sibling(room._path, room.layers.background))
		shot.add_child(bg)
		var cast := Node2D.new()
		cast.y_sort_enabled = true
		shot.add_child(cast)
		var front := Node2D.new()
		shot.add_child(front)
		FlatScene.add_props(room, cast, front)
		for id: String in d.actors:
			var a := FlatActor.new(id, ctx.cast(id).sprite)
			var pos: Array = d.actors[id]
			a.place(Vector2(pos[0],pos[1]))
			cast.add_child(a)
		var candles := FlatAmbient.new()
		shot.add_child(candles)
		candles.setup(room.get("lights", {}), hash(d.room))


class Black extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		await ctx.set_black(1.0)


class PlaceActor extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		apply_skip(ctx)

	func apply_skip(ctx: CutsceneContext) -> void:
		var a: FlatActor = ctx.actor(str(d["actor"]))
		if a != null:
			a.place(ctx.mark(str(d["at"])))
			a.facing = str(d.get("face", "S")).to_lower()
			ctx.scene.make_room_for(a)


class Move extends CutsceneCommand:
	func blocking() -> bool:
		return bool(d.get("wait", true))

	func run(ctx: CutsceneContext) -> void:
		var a: FlatActor = ctx.actor(str(d["actor"]))
		if a == null:
			return
		var to: Vector2 = ctx.mark(str(d["to"]))
		var path: PackedVector2Array
		if ctx.scene.nav.segment_clear(a.sim_pos, to):
			path = PackedVector2Array([to])
		else:
			path = ctx.scene.nav.find_path(a.sim_pos, to)
			if path.is_empty():
				path = PackedVector2Array([to])
		a.walk_path(path, float(d.get("speed", 40)))
		while not a.path.is_empty() and not ctx.skipping:
			await ctx.frame()
		if ctx.skipping:
			apply_skip(ctx)

	func apply_skip(ctx: CutsceneContext) -> void:
		var a: FlatActor = ctx.actor(str(d["actor"]))
		if a != null:
			a.place(ctx.mark(str(d["to"])))


class FadeIn extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		await ctx.fade(0.0, float(d["seconds"]))

	func apply_skip(ctx: CutsceneContext) -> void:
		ctx.set_black(0.0)


class FadeOut extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		await ctx.fade(1.0, float(d["seconds"]))


class Caption extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		await ctx.caption(str(d["text"]), float(d["seconds"]))


class Say extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		await ctx.say(str(d["who"]), str(d["text"]))


class Choice extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		var labels: Array[String] = []
		for o: Dictionary in d["options"]:
			labels.append(str(o["text"]))
		var i: int = await ctx.choose(str(d["who"]), labels)
		if ctx.skipping:
			apply_skip(ctx)
			return
		var opt: Dictionary = d["options"][i]
		ctx.apply_set(opt.get("set", {}))
		await ctx.run_list(opt.get("then", []))

	func skip_after_interrupt() -> bool:
		return false

	## Skipping takes the first option.
	func apply_skip(ctx: CutsceneContext) -> void:
		var opt: Dictionary = d["options"][0]
		ctx.apply_set(opt.get("set", {}))
		for c: Dictionary in opt.get("then", []):
			CutsceneCommand.make(c).apply_skip(ctx)


class Spotlight extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		await ctx.spotlight(str(d["hotspot"]), float(d["seconds"]))


class Sfx extends CutsceneCommand:
	func blocking() -> bool:
		return int(d.get("repeat", 1)) > 1 and d.has("gap")

	func run(ctx: CutsceneContext) -> void:
		var n: int = int(d.get("repeat", 1))
		for i: int in n:
			Audio.sfx(str(d["id"]))
			if d.has("gap") and i < n - 1:
				await ctx.wait(float(d["gap"]))
				if ctx.skipping:
					return


class Music extends CutsceneCommand:
	func blocking() -> bool:
		return false

	func run(_ctx: CutsceneContext) -> void:
		Audio.music(str(d["id"]), float(d.get("fade", 1.0)))

	func apply_skip(_ctx: CutsceneContext) -> void:
		Audio.music(str(d["id"]), 0.5)


class TitleCard extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		await ctx.title_card(str(d["text"]), float(d["seconds"]))


class SetFlag extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		apply_skip(ctx)

	func apply_skip(ctx: CutsceneContext) -> void:
		ctx.apply_set({str(d["flag"]): d.get("value", true)})


class Quest extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		apply_skip(ctx)
		ctx.toast(Data.text("toast.new_quest"), str(Data.quest(str(d["id"])).get("title", d.get("title", ""))))

	func apply_skip(ctx: CutsceneContext) -> void:
		QuestLogic.activate(GameState, str(d["id"]))
		ctx.scene.refresh_objective()


class GiveControl extends CutsceneCommand:
	func run(ctx: CutsceneContext) -> void:
		apply_skip(ctx)

	func apply_skip(ctx: CutsceneContext) -> void:
		ctx.give_control(str(d["actor"]))
