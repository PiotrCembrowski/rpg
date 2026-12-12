class_name PixelScale
extends RefCounted
## Integer scaling of a pixel stage against physical window pixels.

const DESIGN: Vector2 = Vector2(1920, 1080)


## Canvas scale and letterbox offset of the 1920×1080 design canvas
## (canvas_items stretch, keep aspect), as Godot computes them.
static func canvas_transform(phys: Vector2i) -> Transform2D:
	var f: float = minf(phys.x / DESIGN.x, phys.y / DESIGN.y)
	var used: Vector2i = Vector2i(int(floor(DESIGN.x * f)), int(floor(DESIGN.y * f)))
	var offset: Vector2i = (phys - used) / 2
	return Transform2D(0.0, Vector2(f, f), 0.0, Vector2(offset))


## {scale (int, 0 when fitted), fit (bool), phys_pos (Vector2i), phys_size (Vector2i)}.
static func layout(phys: Vector2i, stage: Vector2i, max_scale: int) -> Dictionary:
	var sx: float = float(phys.x) / stage.x
	var sy: float = float(phys.y) / stage.y
	if sx < 1.0 or sy < 1.0:
		var f: float = minf(sx, sy)
		var size := Vector2i(int(floor(stage.x * f)), int(floor(stage.y * f)))
		return {"scale": 0, "fit": true, "phys_size": size, "phys_pos": (phys - size) / 2}
	var s: int = clampi(int(floor(minf(sx, sy))), 1, maxi(1, max_scale))
	var sz: Vector2i = stage * s
	var pos := Vector2i(int(floor((phys.x - sz.x) / 2.0)), int(floor((phys.y - sz.y) / 2.0)))
	return {"scale": s, "fit": false, "phys_size": sz, "phys_pos": pos}


## The stage rect in canvas (UI design) units, so it lands on whole physical pixels.
static func canvas_rect(phys: Vector2i, stage: Vector2i, max_scale: int, xf: Transform2D) -> Rect2:
	var l: Dictionary = layout(phys, stage, max_scale)
	var inv: Transform2D = xf.affine_inverse()
	var p0: Vector2 = inv * Vector2(l["phys_pos"])
	var p1: Vector2 = inv * Vector2(l["phys_pos"] + l["phys_size"])
	return Rect2(p0, p1 - p0)
