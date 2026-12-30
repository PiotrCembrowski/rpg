extends Resource
## Shared balance only. Save progress on each party entry, never on this resource.
@export_range(0.1, 200.0, 0.1, "or_greater") var step_distance: float = 14.0
@export_range(0.01, 1.0, 0.01) var recovery_per_night: float = 0.50
@export_range(0, 10000) var room_price: int = 10


func nightly(maximum: int) -> int:
	return maxi(1, ceili(maximum * recovery_per_night))


func nights_required(hp: int, maximum: int) -> int:
	if hp <= 0 or hp >= maximum:
		return 0
	return ceili(float(maximum - hp) / nightly(maximum))


func _heal(entry: Dictionary, hp: int, maximum: int, amount: int) -> int:
	if hp <= 0:
		return 0
	var gain := mini(maximum - hp, amount)
	entry.hp = -1 if hp + gain >= maximum else hp + gain
	if entry.hp == -1:
		entry.erase("walk_distance")
	return gain


func walk(distance: float) -> Dictionary:
	var gains := {}
	if distance <= 0 or not is_finite(distance) or step_distance <= 0:
		return gains
	var interval := step_distance * 2.0
	var stats: BattleState
	for id: String in GameState.party:
		var entry: Dictionary = GameState.party[id]
		if entry.hp <= 0:
			entry.erase("walk_distance")
			continue
		var total := float(entry.get("walk_distance", 0)) + distance
		var points := floori(total / interval + 1e-9)
		entry.walk_distance = maxf(0, total - points * interval)
		if points == 0:
			continue
		if stats == null:
			stats = BattleState.for_party(GameState.party)
		var hero := stats.get_c(id)
		var amount := _heal(entry, hero.hp, hero.max_hp, points)
		if amount > 0:
			gains[id] = amount
	if not gains.is_empty():
		GameState.changed.emit()
	return gains


func estimate(nights: int) -> Dictionary:
	var rows := []
	var needed := 0
	for hero: Combatant in BattleState.for_party(GameState.party).heroes():
		if not hero.alive():
			continue
		var dose := nightly(hero.max_hp)
		var count := nights_required(hero.hp, hero.max_hp)
		needed = maxi(needed, count)
		rows.append({"id":hero.id, "name":hero.name, "hp":hero.hp, "maximum":hero.max_hp,
			"dose":dose, "after":mini(hero.max_hp, hero.hp + maxi(nights, 0)*dose), "needed":count})
	var valid := not rows.is_empty() and nights >= 1 and nights <= maxi(1, needed) and room_price >= 0
	var cost := room_price * nights if valid else 0
	return {"rows":rows, "needed":needed, "cost":cost, "nights":nights,
		"allowed":valid and Campaign.silver() >= cost}


## Resolve the entire booking synchronously. Presentation replays the receipts and can be skipped.
func book(quote: Dictionary) -> Array[Dictionary]:
	var receipts: Array[Dictionary] = []
	var current := estimate(quote.nights)
	if not current.allowed or current != quote or not GameState.busy_reason.is_empty():
		return receipts
	GameState.busy_reason = "lodging"
	GameState.flags.silver = Campaign.silver() - current.cost
	for i: int in current.nights:
		var rows: Array = estimate(1).rows
		for row: Dictionary in rows:
			var entry: Dictionary = GameState.party[row.id]
			row.gain = _heal(entry, row.hp, row.maximum, row.dose)
		GameState.advance_to_morning()
		QuestLogic.refresh(GameState)
		receipts.append({"night":i+1, "rows":rows})
	GameState.busy_reason = ""
	GameState.changed.emit()
	return receipts
