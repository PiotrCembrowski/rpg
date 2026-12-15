class_name TimeOfDay
extends RefCounted
## day 6–18, dusk 18–20, night 20–24, midnight 0–6.

const ORDER: Array[String] = ["day", "dusk", "night", "midnight"]


static func phase(hours: float) -> String:
	var h: float = fposmod(hours, 24.0)
	if h >= 6.0 and h < 18.0:
		return "day"
	if h >= 18.0 and h < 20.0:
		return "dusk"
	if h >= 20.0:
		return "night"
	return "midnight"


## "time>=dusk": dusk, night and midnight count as at or after dusk; day does not.
static func at_or_after(hours: float, phase_name: String) -> bool:
	var want: int = ORDER.find(phase_name)
	if want < 0:
		return false
	return ORDER.find(phase(hours)) >= want


static func clock_text(hours: float) -> String:
	var total: int = int(floor(fposmod(hours, 24.0) * 60.0 + 0.5)) % (24 * 60)
	return "%02d:%02d" % [total / 60, total % 60]


static func duration_text(hours: float) -> String:
	var total: int = int(round(hours * 60.0))
	var h: int = total / 60
	var m: int = total % 60
	if h == 0:
		return "%d min" % m
	if m == 0:
		return "%d h" % h
	return "%d h %d min" % [h, m]
