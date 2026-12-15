class_name FlatStageUI
extends Node2D
## In-stage UI of a flat scene: move marker, keyboard hotspot outline, exit chevrons,
## and the debug overlays (walk grid, exits, hotspots).

var scene: FlatScene
var _t: float = 0.0


func _ready() -> void:
	Debug.overlays_changed.connect(queue_redraw)


func _process(delta: float) -> void:
	_t += delta
	if _has_chevrons() or not scene.objective_exit.is_empty():
		queue_redraw()


func _has_chevrons() -> bool:
	for e: Dictionary in scene.exits:
		if e["data"].get("chevron", false):
			return true
	return false


func _draw() -> void:
	var ui_cfg: Dictionary = scene.data.get("ui", {}).get("moveMarker", {})
	if scene.marker != Vector2.INF:
		PixelGlyphs.draw(self, PixelGlyphs.MOVE_MARKER, PixelGlyphs.MARKER_ORIGIN, scene.marker,
			{"T": Color(str(ui_cfg.get("color", "#C9A961"))), "r": Color(str(ui_cfg.get("ring", "#786439")))})
	if scene.tab_index >= 0 and scene.tab_index < scene.hotspots.size():
		_outline(scene.hotspots[scene.tab_index]["poly"], Color("#C9A961"))
	for e: Dictionary in scene.exits:
		if e["data"].get("chevron", false):
			var c: Vector2 = FlatRules.polygon_bounds(e["poly"]).get_center().round()
			var bob: int = 0 if Fx.capture_mode else int(floor(_t * 2.0)) % 2
			for i: int in 3:  # a 5-px-wide downward chevron
				draw_rect(Rect2(c.x - 2 + i, c.y - 6 + i + bob, 1, 1), Color("#C9A961"))
				draw_rect(Rect2(c.x + 2 - i, c.y - 6 + i + bob, 1, 1), Color("#C9A961"))
	if not scene.objective_exit.is_empty():
		for e: Dictionary in scene.exits:
			if e["data"]["id"] == scene.objective_exit:
				# a gold arrow pointing down at the exit, bobbing 1 px
				var c: Vector2 = FlatRules.polygon_bounds(e["poly"]).get_center().round()
				var bob: int = 0 if Fx.capture_mode else int(floor(_t * 2.0)) % 2
				var top: float = c.y - 22 + bob
				draw_rect(Rect2(c.x - 1, top, 3, 6), Color("#0A0908"))
				for i: int in 5:
					draw_rect(Rect2(c.x - 4 + i, top + 6 + i, 9 - 2 * i, 1), Color("#C9A961"))
				draw_rect(Rect2(c.x, top, 1, 6), Color("#F2C24E"))
	if Debug.show_walk:
		var g: NavGrid = scene.nav
		for cy: int in g.rows:
			for cx: int in g.cols:
				if not g.is_walkable_cell(Vector2i(cx, cy)):
					draw_rect(Rect2(cx * g.cell, cy * g.cell, g.cell, g.cell), Color(0.8, 0.1, 0.1, 0.25))
	if Debug.show_exits:
		for e: Dictionary in scene.exits:
			_outline(e["poly"], Color("#4FA3D9"))
	if Debug.show_hotspots:
		for h: Dictionary in scene.hotspots:
			_outline(h["poly"], Color("#7AB06A"))
			draw_rect(Rect2((h["point"] as Vector2).round(), Vector2.ONE), Color.WHITE)


## A 1-px outline of a polygon, drawn pixel by pixel so it stays crisp.
func _outline(poly: PackedVector2Array, col: Color) -> void:
	for i: int in poly.size():
		var a: Vector2 = poly[i].round()
		var b: Vector2 = poly[(i + 1) % poly.size()].round()
		var n: int = int(maxf(absf(b.x - a.x), absf(b.y - a.y)))
		for k: int in n + 1:
			var p: Vector2 = a.lerp(b, float(k) / maxf(1.0, n)).round()
			draw_rect(Rect2(p, Vector2.ONE), col)
