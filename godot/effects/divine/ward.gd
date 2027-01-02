extends "art.gd"
## Reflect the existing Faith and sacrament statuses without absorbing damage.
var actor: BattleActor
var patient: Combatant
var t := 0.0
var ripple := 1.0
var contact := Vector2.ZERO


func setup(body: BattleActor,c: Combatant) -> void:
	actor = body
	patient = c


func strike(point: Vector2) -> void:
	if not patient.has_status("divine_protection"): return
	ripple = 0
	contact = point-Vector2(actor.draw_feet())


func _process(delta: float) -> void:
	if actor.dead or not (patient.has_status("holy_water") or patient.has_status("divine_protection") or patient.has_status("sacrament")):
		actor.ward = null
		queue_free()
		return
	t += delta*Settings.battle_speed_mult()
	ripple = minf(1,ripple+delta*2.7*Settings.battle_speed_mult())
	position = Vector2(actor.draw_feet())
	visible = not actor.pose
	if visible: queue_redraw()


func _draw() -> void:
	var pulse := .5+.5*sin(t*2.5)*Settings.motion_level
	if patient.has_status("divine_protection"):
		var a := (1-ripple)*radiance()
		var p := Vector2(-26,-63)
		stamp(GLASS,p,Vector2(58,110),-.05,.14+pulse*.11+.52*a)
		light(p,42,SPARK,.23*a+.1,1.35)
		if a>0:
			light(contact,47,SPARK,a)
			crucifix(contact,22+26*ripple,a)
			for i in 5:
				var d := Vector2.from_angle(2.1+i*.7)
				ribbon(contact,contact+d*48,7,1,t*6,SPARK,a,1,ripple)
				glint(contact+d*44*ripple,4,WARM,a)
	if patient.has_status("sacrament"):
		crucifix(Vector2(19,-103),17,.45+.26*pulse)
	if patient.has_status("holy_water"):
		var greater: bool = patient.statuses.holy_water.get("item","")=="greater_holy_water"
		for i in (7 if greater else 4):
			var u := fposmod(t*.47*Settings.motion_level+i*.62,1)
			glint(Vector2(22*sin(5*i+u*3),-13-u*52),2.6,SPARK if greater else BLUE,sin(u*PI)*.74)
