extends Node2D
## A visual layer below an action pose in priority. Never owns the slot, actor
## offset, turn clock, status timers, or rules HP.
const TUNE = preload("../strikes/feedback.tres")
const Hero = preload("hero.gd")
const Monster = preload("monster.gd")
const Contact = preload("../strikes/contact.gd")
var actor: BattleActor
var figure: Node2D
var light := ShaderMaterial.new()
var fx := Contact.new()
var veil: ColorRect
var wounded := false
var fatigue := 0.0
var breath := 0.0
var pulse := 0.0
var tier := 0
var critical := false
var guarded := false
var fatal := false
var element := ""
var weapon := ""
var age := 0.0
var length := 0.0
var pause := 0.0
var flash := 0.0
var axis := Vector2.ZERO
var previous := Vector2.ZERO
var force := Vector2.ZERO
var snap := 0.0
var drag := 0.0
var weight := 0.0
var power := 0.0
var facing := 1.0
var hero := false
var owner_state: Combatant


func setup(body: BattleActor, c: Combatant, stage: BattleStage) -> void:
	owner_state = c
	actor = body
	body.reaction = self
	hero = c.is_hero()
	facing = -1.0 if body.sprite.flip_h else 1.0
	stage.layer("actors").add_child(self)
	stage.layer("vfx").add_child(fx)
	if hero:
		var h := Hero.new()
		h.setup(body,"wound",body.feet+Vector2.LEFT,0,1,2,0,false,false,false)
		figure = h
		wounded = c.hp>0 and c.hp*4<c.max_hp
	else:
		var m := Monster.new()
		m.bind(body,"wound",0,0)
		figure = m
	add_child(figure)
	figure.position = Vector2.ZERO
	figure.scale.x = absf(figure.scale.x)*facing
	light.shader = preload("wound.gdshader")
	figure.material = light
	if c.id=="aldric":
		veil = ColorRect.new()
		veil.size = Vector2(640,360)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		veil.material = ShaderMaterial.new()
		veil.material.shader = preload("peril.gdshader")
		stage.layer("vignette").add_child(veil)
	hide()


func take(hit: Dictionary) -> void:
	if actor.dead or actor.gone: return
	fx.emit_hit(hit)
	if hit.tick or hit.outcome in ["immune","ward","miss"]: return
	previous = force
	tier = hit.tier
	element = hit.element
	weapon = hit.weapon
	critical = hit.crit
	fatal = hit.fatal
	guarded = hit.outcome=="block"
	age = 0
	length = 185.0 if fatal else TUNE.duration(tier)
	pause = minf(hit.pause,length*0.22)
	axis = hit.axis*Vector2(facing,1)
	power = [0.18,0.35,0.57,0.82,1.05][tier]
	if actor.burn and element=="holy":
		power = maxf(power,0.65)
		if not fatal: length = maxf(length,480)
	if critical: power = maxf(0.8,power*1.22)
	if guarded: power *= 0.5
	if actor.sprite_id in ["necromancer","werewolf"]:
		power *= 0.76 if critical or tier>=3 else 0.43
	if actor.sprite_id=="vampire" and element=="holy": power *= 1.36
	if weapon in ["hammer","greatsword","axe","crossbow"]: power *= 1.1
	if weapon in ["dagger","arrow","bite"]: power *= 0.91
	power *= lerpf(0.35,1,Settings.motion_level)
	flash = TUNE.critical_flash_duration if critical else (TUNE.heavy_flash_duration if tier>=3 else (TUNE.medium_flash_duration if tier==2 else TUNE.light_flash_duration))
	light.set_shader_parameter("point",hit.point)
	light.set_shader_parameter("direction",hit.axis)
	light.set_shader_parameter("hue",Color("#fff2c7") if critical else hit.color.lightened(0.38))
	light.set_shader_parameter("rim",TUNE.outline_intensity)
	light.set_shader_parameter("radius",30+8*tier)
	if critical and Settings.damage_flashes: pulse = 0.5*Settings.motion_level
	step(0)


func clear() -> void:
	length = 0
	fatigue = 0
	pulse = 0
	force = Vector2.ZERO
	hide()
	actor.sprite.self_modulate.a = 1
	if veil: veil.hide()


func step(dt: float) -> void:
	if actor.dead or actor.gone:
		if visible or fatigue>0 or length>0: clear()
		return
	if length==0 and not wounded and not visible and pulse<=0 and fatigue==0: return
	age += dt
	fatigue = move_toward(fatigue,1 if wounded else 0,dt/380.0)
	breath = (0.5+0.5*sin(actor.phase+actor._stage.stage_t*4.6))*fatigue
	pulse = maxf(0,pulse-dt/700.0)
	if veil:
		veil.visible = fatigue+pulse>0
		if veil.visible:
			veil.material.set_shader_parameter("weight",minf(0.68,0.37*fatigue+0.09*breath*Settings.motion_level+pulse))
	if age>=length:
		length = 0
		force = Vector2.ZERO
	if actor.pose or owner_state.has_status("stunned") or (length==0 and fatigue==0) or not actor.sprite.visible:
		if visible:
			hide()
			actor.sprite.self_modulate.a = 1
		return
	var u := clampf((age-pause)/maxf(1,length-pause),0,1) if length>0 else 1.0
	# Immediate compression, torso apex, loose equipment overshoot, settle.
	var rise := 0.30+0.70*Timeline.ease_out_quad(minf(1,u/0.29))
	weight = power*rise*(1-smoothstep(0.36,1,u))
	snap = power*(0.6+0.4*smoothstep(0,0.15,u))*(1-smoothstep(0.19,0.79,u))
	drag = power*sin(PI*u)*sin(PI*(u-0.18)*1.58)
	force = axis*weight+previous*(1-smoothstep(0,0.22,u))
	var strength := 0.0
	if TUNE.enable_damage_flash and Settings.damage_flashes and length>0:
		strength = TUNE.flash_intensity*Settings.motion_level*(1-smoothstep(0,flash*1000,age))
	light.set_shader_parameter("strength",strength)
	position = Vector2(actor.draw_feet())
	var blend := maxf(fatigue,1-smoothstep(0.76,1,u))
	actor.sprite.self_modulate.a = 1-blend
	modulate.a = blend
	show()
	figure.queue_redraw()
