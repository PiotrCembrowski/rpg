class_name ItemsModel
extends RefCounted
## What the Items screen shows, from the pack and the party: consumables grouped by
## category (Healing, Protection, Purification) with their counts, and, for one item, which
## heroes it can be used on now. Key items are not consumables and are left out.


## [{category, label, items: [entry]}] for the categories that hold anything, in
## ItemBook.CATEGORIES order; inside a category, items.json order. An entry:
## {id, name, count, max, rarity, rarity_label, category, icon, description, effect,
##  outside (usable outside battle), in_combat}.
static func groups(inv: Dictionary, book: ItemBook = null) -> Array[Dictionary]:
	if book == null:
		book = ItemBook.from_data()
	var out: Array[Dictionary] = []
	for cat: String in ItemBook.CATEGORIES:
		var items: Array[Dictionary] = []
		for id: String in book.ids():
			var n: int = int(inv.get(id, 0))
			if n <= 0 or book.category(id) != cat:
				continue
			items.append(entry(id, n, book))
		if not items.is_empty():
			out.append({"category": cat, "label": Data.text("item.category." + cat), "items": items})
	return out


static func entry(id: String, n: int, book: ItemBook) -> Dictionary:
	var d: Dictionary = book.def(id)
	return {
		"id": id, "name": str(d.get("name", id)), "count": n, "max": book.max_stack(id),
		"rarity": book.rarity(id), "rarity_label": Data.text("item.rarity." + book.rarity(id)),
		"category": book.category(id), "icon": str(d.get("icon", "")),
		"description": str(d.get("description", "")), "effect": ItemBook.effect_text(d),
		"outside": book.usable_outside(id), "in_combat": book.usable_in_combat(id),
	}


## The entries of groups() in display order.
static func flat(groups_list: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: Dictionary in groups_list:
		for e: Dictionary in g["items"]:
			out.append(e)
	return out


## One row per hero for using `item_id` outside battle: {id, name, hp, max_hp, corruption,
## on (the item would do something for them)}.
static func hero_rows(item_id: String, party: Dictionary, inv: Dictionary) -> Array[Dictionary]:
	var s := BattleState.for_party(party, inv)
	var helps: Array[Combatant] = s.item_targets(item_id)
	var out: Array[Dictionary] = []
	for c: Combatant in s.heroes():
		out.append({"id": c.id, "name": c.name, "hp": c.hp, "max_hp": c.max_hp, "corruption": c.corruption,
				"on": helps.has(c) and not (item_id == "bandages" and party[c.id].has("dressing"))})
	return out


## Why an item cannot be used outside battle right now, as text; "" when it can.
static func blocked_reason(item_id: String, party: Dictionary, inv: Dictionary) -> String:
	var book := ItemBook.from_data()
	if not book.usable_outside(item_id):
		return Data.text("items.reason.combat_only")
	for r: Dictionary in hero_rows(item_id, party, inv):
		if r["on"]:
			return ""
	return Data.text("items.reason.target")


## A use's result in words, from BattleState events: "Aldric: +50 HP." etc.
static func result_text(hero_name: String, events: Array) -> String:
	var bits: PackedStringArray = []
	for e: Dictionary in events:
		match str(e.get("t", "")):
			"dressing":
				bits.append("Bandaged for ten seconds.")
			"heal":
				bits.append(Data.text("items.result.heal") % int(e["amount"]))
			"corruption":
				bits.append(Data.text("items.result.corruption") % int(e.get("amount", 0)))
			"status_off":
				bits.append(Data.text("items.result.cured") % Data.text("status." + str(e["status"]), str(e["status"])))
	if bits.is_empty():
		bits.append(Data.text("items.result.nothing"))
	return "%s: %s" % [hero_name, " ".join(bits)]
