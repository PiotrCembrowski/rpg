extends Resource

@export_range(0,100) var light_ms := 30.0
@export_range(0,100) var standard_ms := 44.0
@export_range(0,120) var heavy_ms := 68.0
@export_range(0,120) var critical_ms := 85.0
@export_range(0,130) var finisher_ms := 110.0
@export_range(0,1) var flash_strength := 0.8
@export_range(0.5,2) var ribbon_width := 1.0
@export_range(1,60) var reset_seconds := 22.0

@export_group("Receiving damage")
@export_range(0.01,0.14) var light_threshold := 0.05
@export_range(0.14,0.24) var medium_threshold := 0.15
@export_range(0.24,0.39) var heavy_threshold := 0.25
@export_range(0.39,1) var devastating_threshold := 0.40
@export_range(80,120) var flinch_ms := 105.0
@export_range(120,200) var recoil_ms := 168.0
@export_range(200,300) var twist_ms := 265.0
@export_range(300,450) var stagger_ms := 395.0
@export_range(450,650) var devastating_ms := 555.0

@export_group("Damage lighting")
@export var light_flash_duration: float = 0.06
@export var medium_flash_duration: float = 0.09
@export var heavy_flash_duration: float = 0.12
@export var critical_flash_duration: float = 0.15
@export_range(0,1) var flash_intensity: float = 0.65
@export_range(0,1) var outline_intensity: float = 0.4
@export var enable_damage_flash: bool = true


func severity(ratio: float) -> int:
	if ratio < light_threshold: return 0
	if ratio < medium_threshold: return 1
	if ratio < heavy_threshold: return 2
	if ratio < devastating_threshold: return 3
	return 4


func duration(tier: int) -> float:
	return [flinch_ms,recoil_ms,twist_ms,stagger_ms,devastating_ms][tier]


func pause(tier: int, critical: bool, fatal: bool) -> float:
	if not Settings.impact_pauses: return 0
	if fatal: return finisher_ms
	if critical: return critical_ms
	return [6.0,light_ms,standard_ms,heavy_ms,heavy_ms+6][tier]
