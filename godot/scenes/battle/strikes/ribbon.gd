extends RefCounted
## Both rails are taken from the same analytic edge pose used for rendering.
## Sub-frame evaluation avoids straight chords across the fastest part of a cut.
static func draw(canvas: Node2D, sample: Callable, start: float, end: float, now: float,
		life: float, width: float, hot: Color, cold: Color, power: float) -> void:
	var first := maxf(start,now-life)
	var last := minf(now,end)
	if first >= last or power <= 0:
		return
	var count := 12 if Settings.graphics == "low" else 26
	var prev := PackedVector2Array()
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in count+1:
		var u := float(i)/count
		var t := lerpf(first,last,u)
		var edge: Vector4 = sample.call(t)
		var tip := Vector2(edge.x,edge.y)
		var tangent := Vector2(edge.z,edge.w)
		var fade := clampf(1.0-(now-t)/life,0,1)
		var taper := pow(sin(PI*u)*0.999+0.001,0.55)
		var speed := 1.0 if prev.is_empty() else clampf(tip.distance_to(prev[1])*count/(last-first),0.35,1.3)
		var w := taper*speed*width
		var rail := PackedVector2Array([tip+tangent*w*0.19,tip,tip-tangent*w*0.12,tip-tangent*w])
		var intensity := fade*taper*power
		var base := vertices.size()
		vertices.append_array(rail)
		colors.append_array(PackedColorArray([Color(cold,0),Color(hot,intensity),
				Color(cold,intensity*0.55),Color(cold,0)]))
		if i:
			for band in 3:
				var k := base+band
				indices.append_array(PackedInt32Array([k-4,k-3,k+1,k-4,k+1,k]))
		prev = rail
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),indices,vertices,colors)
