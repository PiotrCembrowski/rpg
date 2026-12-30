class_name CityHunt
extends RefCounted
## Only the kill ledger and quest decisions are permanent. Never use a battle
## slot as a save key: the formation closes ranks after a retreat.
const ID := "ashford_restless_dead"
const CAPTAIN := Vector2(1936, 2724)
const ZONES := {
	"gate": preload("res://hunt/gate.tres"),
	"graves": preload("res://hunt/graves.tres"),
	"bank": preload("res://hunt/bank.tres"),
	"trail": preload("res://hunt/trail.tres"),
	"park": preload("res://hunt/park.tres")
}
const STATS := {
	"skeleton": {"hp":42,"attack":22,"xp":6,"silver":Vector2i(2,5)},
	"zombie": {"hp":70,"attack":31,"speed":3,"xp":10,"silver":Vector2i(4,8),
		"actions":[{"id":"rend","type":"slash","power":1.55,"weight":3,"windup":1,
			"tell":"The corpse draws back to strike {target}…","breakWith":["stunned","interruptsChannel"]},
			{"id":"frenzy","type":"slash","power":0.6,"hits":2,"weight":1}]},
	"drowned": {"hp":54,"attack":28,"xp":8,"silver":Vector2i(3,7)}
}
const XP := 45
const PAY := 32
const SUPPLIES := {"health_potion":3,"holy_water":2}

signal fallen(uid: String, coins: int, xp: int)
signal cleared(zone: String)

var slots := {}
var earned := 0
var experience := 0
var territory: HuntTerritory


static func total(gs: Node) -> Vector2i:
	var result := Vector2i.ZERO
	for z: HuntTerritory in ZONES.values():
		result.y += z.residents.size()
		result.x += z.residents.size()-z.survivors(gs).size()
	return result


static func progress(gs: Node) -> String:
	var n := total(gs)
	return "%d/%d" % [n.x,n.y]


static func safe(gs: Node) -> bool:
	var n := total(gs)
	return n.x == n.y


static func accept() -> void:
	if not GameState.flag("ashford_accepted"):
		GameState.set_flag("ashford_accepted")


static func claim() -> bool:
	if not GameState.flag("ashford_accepted") or GameState.flag("ashford_safe") or not safe(GameState):
		return false
	GameState.flags.silver = Campaign.silver()+PAY
	GameState.flags.ashford_reputation = int(GameState.flags.get("ashford_reputation",0))+10
	GameState.flags.watch_supplies = SUPPLIES.duplicate()
	Progression.from_data().award_victory(GameState.party,XP)
	GameState.set_flag("ashford_safe")
	collect()
	return true


## Anything that would overflow an item stack stays with the watch.
static func collect() -> void:
	var bag: Dictionary = GameState.flags.get("watch_supplies",{})
	for item: String in bag.keys():
		bag[item] -= GameState.give_item(item,int(bag[item]))
		if bag[item] <= 0:
			bag.erase(item)


static func battle(z: HuntTerritory, pos: Vector3) -> Dictionary:
	var ids := z.survivors(GameState)
	var types := ids.map(func(uid): return z.residents[uid][0])
	return {"battle":{"enemies":types,"arena":z.arena,"banner":z.title},
		"hunt":z.id,"return":{"scene":"ashford","position":[pos.x,pos.y,pos.z],"retreat":true}}


func bind(state: BattleState, zone: String) -> void:
	territory = ZONES[zone]
	var ids := territory.survivors(GameState)
	for enemy: Combatant in state.enemies():
		for uid: String in ids:
			if territory.residents[uid][0] == enemy.def_id:
				slots[enemy.id] = uid
				ids.erase(uid)
				break
	state.enemy_defeated.connect(_death)


func _death(enemy: Combatant) -> void:
	if not slots.has(enemy.id):
		return
	var uid: String = slots[enemy.id]
	var dead: Dictionary = GameState.flags.get("ashford_fallen",{})
	if dead.has(uid):
		return
	dead[uid] = true
	var loot: Vector2i = STATS[enemy.def_id].silver
	var coins := randi_range(loot.x,loot.y)
	earned += coins
	experience += enemy.xp
	GameState.flags.silver = Campaign.silver()+coins
	GameState.set_flag("ashford_fallen",dead)
	fallen.emit(uid,coins,enemy.xp)
	if territory.survivors(GameState).is_empty():
		cleared.emit(territory.id)
