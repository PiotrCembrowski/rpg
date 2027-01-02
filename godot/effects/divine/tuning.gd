extends Resource
@export_range(0.5,6) var burn_duration := 3.5
@export_range(0.05,0.5) var ignition_duration := 0.3
@export_range(0,2) var burn_intensity := 1.0
@export_range(0.4,2) var flame_height := 1.2
@export var core_color := Color("#fffdf0")
@export var flame_color := Color("#ffd76a")
@export var ember_color := Color("#ffb52e")
@export_range(0.6,3) var dissolve_duration := 1.8
@export_range(40,320) var illumination_radius := 180.0
@export var enable_corruption_smoke := true
@export var enable_divine_lighting := true
@export_range(0,1) var bloom := 0.72
