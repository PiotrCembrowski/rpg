extends Node2D
## Deterministic local effects. Timed by the action clock, never combat RNG.
const TUNE = preload("feedback.tres")
const PALETTE := {
	"bone":Color("#efdfba"), "metal":Color("#ffc86e"), "flesh":Color("#ca5341"),
	"water":Color("#80dacc"), "spirit":Color("#b994ff"), "ward":Color("#ffe28d"),
	"wood":Color("#c99153"), "stone":Color("#afa799"), "shield":Color("#adcef7")
}
var surface: String
var direction: Vector2
var emphasis: float
var t := 0.0
var light: Color
var count: int
var strength: float


static func material_for(foe: Combatant) -> String:
	if foe.has_status("divine_protection") or foe.has_status("sacrament"):
		return "ward"
	if foe.has_status("guard") or foe.has_status("braced"):
		return "shield"
	match foe.def_id:
		"skeleton": return "bone"
		"drowned","drowned_fisherman": return "water"
		"marine_ghost","wraith","necromancer": return "spirit"
		"aldric","garron","revenant","bandit": return "metal"
	return "flesh"


func setup(at: Vector2,axis: Vector2,kind: String,accent: float,hot: Color) -> void:
	position = at
	surface = kind
	direction = axis
	emphasis = accent
	light = hot
	strength = Settings.motion_level
	count = int((8+accent*6)*strength*(0.5 if Settings.graphics=="low" else 1))


func step(p: float) -> void:
	t = p
	queue_redraw()
	if p>=1:
		queue_free()


func _draw() -> void:
	var pop := pow(1-t,6)*strength*TUNE.flash_strength
	var r := 35.0+emphasis*24
	draw_texture_rect(World2Fx.halo(),Rect2(-r,-r,r*2,r*2),false,Color(light,pop))
	for i in 4:
		var axis := direction.rotated(0.55+i*PI/4)
		var length := r*(0.35 if i else 1.0)*pop
		draw_line(-axis*length,axis*length,Color(light,pop),1.2,true)
	if surface in ["shield","ward","water","stone"] or emphasis>1:
		draw_arc(Vector2.ZERO,4+sqrt(t)*r*0.68,0,TAU,48,Color(light,pop*0.65),1.5,true)
	for i in count:
		var seed_angle := i*2.39996
		var axis := direction.rotated(seed_angle)
		var d := axis*(12+fmod(i*13.8,46)) + direction*12
		var p := d*(1-pow(1-t,3))
		p.y += (42 if surface not in ["spirit","ward"] else -26)*t*t
		var color := Color(light if i%3==0 else PALETTE[surface],1-t)
		if surface in ["bone","wood","stone"] and i%2==0:
			var a := axis.rotated(t*9)*2.8
			draw_colored_polygon(PackedVector2Array([p+a,p-a,p+a.orthogonal()*0.72]),color)
		elif surface in ["water","flesh","spirit"] and i%3:
			draw_circle(p,1.9-t,color)
		else:
			draw_line(p,p-d*0.24*(1-t),color,1.3,true)
