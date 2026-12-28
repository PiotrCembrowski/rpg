class_name Campaign
extends RefCounted
## Each battle is a permanent change to the map. Route gates use victories, never visits.
const REWARD := 16
const CHAPTERS := {
	"town": ["I", "Ashford", "The watch holds the gates. Take the park and graveyard or risk the wolf on Stonebridge."],
	"wood": ["II", "Splitwood", "Beyond the river, two roads lead to Bellhaven. Clear either pair of encounters."],
	"city": ["III", "Bellhaven", "The watch has fallen. Rescue the people in all three districts and drive off the looters."],
	"fork": ["IV", "The old milepost", "A bell sounds to the north. From the cottages to the east comes the crash of splintering doors."],
	"village": ["V", "Hollow End", "Only cottages here. Clear the dead from all three lanes before the shutters give way."],
	"house": ["VI", "Morlaine House", "The door opens at dusk. Something drags a chain across the floor above you."],
	"ending": ["VII", "The Ashen Vow", "The bell falls silent. All along the river the dead turn home, lie down and are still."],
}
const FIGHTS := {
	"chapel": {"title":"Chapel steps", "at":Vector2(150,310), "arena":"graveyard", "party":["zombie","skeleton","zombie"], "text":"The graves open under the feet of the fleeing congregation."},
	"lake": {"title":"Ashford Lake", "at":Vector2(91,86), "arena":"lakeshore", "party":["drowned","zombie"], "text":"A wedding ring glints in the shallows. The ferryman and his bride drowned here last winter."},
	"grove": {"title":"Birch grove", "at":Vector2(234,67), "arena":"forest", "party":["skeleton","skeleton","skeleton","skeleton"], "text":"Behind the lake, bones still wearing the watch's colours march with rusted swords."},
	"park": {"title":"The park", "at":Vector2(363,105), "arena":"forest", "party":["zombie","zombie","wraith"], "text":"A ghost turns the swings. The dead come shambling through the hedges."},
	"graves": {"title":"Graveyard", "at":Vector2(473,183), "arena":"graveyard", "party":["zombie","wraith","zombie","wraith"], "after":"park", "text":"Clear the graves beyond the park. The spirits fear holy attacks."},
	"bridge": {"title":"Stonebridge", "at":Vector2(429,281), "arena":"forest", "party":["werewolf"], "text":"A werewolf guards the crossing. Elira can interrupt its leap with Pinning Shot."},
	"bandits": {"title":"High trail", "at":Vector2(220,92), "arena":"forest", "party":["bandit","skeleton","wraith"], "text":"A cutpurse gives a low whistle. A sword rises from the leaves behind him."},
	"ridge": {"title":"Gallows ridge", "at":Vector2(375,93), "arena":"forest", "party":["bandit_crossbow","skeleton","wraith","skeleton"], "after":"bandits", "text":"A bolt catches Garron's shield. The hanged men begin to stir."},
	"shore": {"title":"Reed beds", "at":Vector2(235,257), "arena":"lakeshore", "party":["zombie","drowned","zombie"], "text":"The reeds part. Three bodies climb the bank, streaming black water."},
	"tide": {"title":"The sunken pier", "at":Vector2(394,242), "arena":"lakeshore", "party":["marine_ghost","zombie","zombie"], "after":"shore", "text":"The marine ghost can strike the whole company. Use holy water before the wave breaks."},
	"market": {"title":"Market square", "at":Vector2(253,188), "arena":"outskirts", "party":["zombie","zombie","wraith"], "text":"The butcher is wielding a broom. Get the dead away from his children."},
	"tenements": {"title":"The tenements", "at":Vector2(130,102), "arena":"outskirts", "party":["bandit","bandit_crossbow","zombie"], "text":"Two looters are prying the doors off a burning house. A woman calls for help inside."},
	"tower": {"title":"Bell tower", "at":Vector2(371,85), "arena":"outskirts", "party":["zombie","skeleton","marine_ghost"], "text":"The bell rope runs into the flooded vault. Cut it and save the last of the watch."},
	"lane": {"title":"Weaver's row", "at":Vector2(137,202), "arena":"outskirts", "party":["zombie","zombie","wraith"], "text":"The weavers pull their looms across the doors. A dead hand slips through."},
	"thatch": {"title":"Thatched roofs", "at":Vector2(290,92), "arena":"outskirts", "party":["skeleton","zombie","skeleton","zombie"], "text":"Garron spots a child hiding in the rafters of the smallest cottage."},
	"cottages": {"title":"Last cottages", "at":Vector2(408,239), "arena":"outskirts", "party":["drowned","wraith","zombie"], "text":"The last families have barricaded themselves in a single room."},
	"foyer": {"title":"First floor", "at":Vector2(275,192), "arena":"manor_foyer", "party":["revenant","revenant","wraith"], "text":"Two mailed corpses guard the stairs. A blood-red chain leads down to the family crypt."},
	"crypt": {"title":"Basement", "at":Vector2(111,237), "arena":"undercroft", "party":["revenant","marine_ghost","skeleton"], "after":"foyer", "text":"Each link bears the name of a victim. Break the seal to open the upper chamber."},
	"count": {"title":"Second floor", "at":Vector2(432,159), "arena":"manor_bedroom", "party":["vampire","necromancer","vampire"], "after":"crypt", "text":"Two vampires flank the Count. 'A vampire, Father? I am a necromancer. Even these two obey my bell.'"},
}
const DISTRICTS := {
	"town":["park","graves","bridge","lake","grove"],
	"wood":["bandits","ridge","shore","tide"],
	"city":["market","tenements","tower"],
	"village":["lane","thatch","cottages"],
	"house":["foyer","crypt","count"],
}
const WEAPONS := {"sun_blade":"aldric", "yew_bow":"elira", "ash_pike":"garron"}
const PRICES := {"sun_blade":24, "yew_bow":24, "ash_pike":24, "health_potion":4,
	"purification_elixir":6, "greater_health_potion":9, "smelling_salts":8}


static func won(id: String) -> bool:
	return GameState.flag("won_" + id)


static func cleared(area: String) -> bool:
	match area:
		"town": return won("bridge") or won("graves")
		"wood": return won("ridge") or won("tide")
	for id: String in DISTRICTS[area]:
		if not won(id):
			return false
	return true


static func accessible(area: String) -> bool:
	match area:
		"town": return won("chapel")
		"wood": return cleared("town")
		"city": return cleared("wood")
		"fork", "village", "house": return cleared("city")
		"ending": return won("count")
	return false


static func available(id: String) -> bool:
	if not FIGHTS.has(id) or won(id):
		return false
	if id == "chapel":
		return true
	for area: String in DISTRICTS:
		if id in DISTRICTS[area] and accessible(area):
			return not FIGHTS[id].has("after") or won(FIGHTS[id].after)
	return false


static func encounter(id: String, area: String) -> Dictionary:
	if not available(id):
		return {}
	var fight: Dictionary = FIGHTS[id]
	var back := {"campaign":area}
	if id == "chapel":
		back = {"scene":"chapel_square"}
	return {"battle":{"enemies":fight.party,"arena":fight.arena,"banner":fight.title,
		"intro":"Morlaine reveals himself as the necromancer!" if id == "count" else ""},
		"mission":id, "return":back, "noFlee":id == "chapel"}


static func victory(id: String, back: Dictionary) -> Dictionary:
	if not available(id):
		return back
	GameState.set_flag("won_" + id)
	GameState.set_flag("silver", silver() + REWARD)
	if cleared("town"):
		GameState.set_flag("crossed")
	if cleared("wood"):
		GameState.set_flag("through_wood")
	if cleared("city"):
		GameState.set_flag("city_saved")
	if id == "chapel":
		GameState.set_flag("party_left_square")
		GameState.time_hours = 6.0
		return {"scene":"ashford","spawn":"chapel_door"}
	if id == "foyer":
		GameState.give_item("gate_key")
		GameState.time_hours = 22.0
	if id == "count":
		return {"campaign":"ending"}
	return back


static func silver() -> int:
	return int(GameState.flags.get("silver", 0))


static func buy(id: String) -> String:
	if not PRICES.has(id) or silver() < PRICES[id]:
		return "Not enough silver."
	if WEAPONS.has(id):
		var gear: Array = GameState.party[WEAPONS[id]].equipment
		if gear.has(id):
			return "Already equipped."
		gear.append(id)
	elif GameState.give_item(id) != 1:
		return "Your pack is full."
	GameState.set_flag("silver", silver() - PRICES[id])
	return "Weapon equipped." if WEAPONS.has(id) else "Added to your pack."
