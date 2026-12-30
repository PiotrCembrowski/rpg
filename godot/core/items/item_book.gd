class_name ItemBook
extends RefCounted
## Consumables. items.json gives each one its identity and look (name, category, rarity,
## target, icon, description, starting count); balance.json `consumables` gives its numbers
## (healing, Faith and resistance bonuses, duration, stack size, where it can be used).
## def() merges the two. The effects themselves are played by BattleState, in battle and
## out of it (use_outside), so there is one implementation. Pure: no nodes.

const CATEGORIES: Array[String] = ["healing", "protection", "purification"]
const RARITIES: Array[String] = ["common", "uncommon", "rare"]
const TARGETS: Array[String] = ["ally", "fallen_ally"]
const EFFECT_KEYS: Array[String] = [
	"fullHeal", "energy", "regen", "vitality", "healing", "faithBonus", "magicResistanceBonus", "duration", "removesStatus", "corruptionReduction", "revivePct",
]
const FLAG_KEYS: Array[String] = ["maxStack", "usableInCombat", "usableOutsideCombat"]
## The battle status a dose of Holy Water (or Greater Holy Water) sets on its target.
const HOLY_STATUS: String = "holy_water"
## A Holy Water dose lasts until the battle ends; this is its only allowed duration.
const BATTLE_DURATION: String = "battle"

var items_doc: Dictionary
var config: Dictionary
var _defs: Dictionary = {}
var _order: Array[String] = []


func _init(items: Dictionary = {}, balance: Dictionary = {}) -> void:
	items_doc = items
	var cfg_doc: Variant = balance.get("consumables", {})
	config = cfg_doc if cfg_doc is Dictionary else {}
	for it: Variant in items.get("consumables", []):
		if not (it is Dictionary):
			continue
		var id: String = str(it.get("id", ""))
		var d: Dictionary = (it as Dictionary).duplicate(true)
		var cfg: Variant = config.get(id, {})
		if cfg is Dictionary:
			d.merge((cfg as Dictionary).duplicate(true), false)
		_defs[id] = d
		_order.append(id)


static func from_data() -> ItemBook:
	return ItemBook.new(Data.items(), Data.balance())


# --- queries -----------------------------------------------------------------------------

## Consumable ids in items.json order.
func ids() -> Array[String]:
	return _order.duplicate()


func has(id: String) -> bool:
	return _defs.has(id)


## The merged definition of a consumable, or {} for anything else (key items, unknown ids).
func def(id: String) -> Dictionary:
	return _defs.get(id, {})


## The most of one item the pack holds; -1 (no limit) for things that are not consumables.
func max_stack(id: String) -> int:
	return int(def(id).get("maxStack", 20)) if has(id) else -1


func usable_in_combat(id: String) -> bool:
	return bool(def(id).get("usableInCombat", false))


func usable_outside(id: String) -> bool:
	return bool(def(id).get("usableOutsideCombat", false))


func category(id: String) -> String:
	return str(def(id).get("category", ""))


func rarity(id: String) -> String:
	return str(def(id).get("rarity", ""))


## Retired item ids → the item that replaced them (items.json formerIds), for old saves.
func former_ids() -> Dictionary:
	var out: Dictionary = {}
	for id: String in _order:
		for old: Variant in def(id).get("formerIds", []):
			out[str(old)] = id
	return out


## True for Holy Water and Greater Holy Water: a timed Faith and resistance modifier.
static func is_holy(d: Dictionary) -> bool:
	return d.has("faithBonus") or d.has("magicResistanceBonus")


## A dose's strength, for "the stronger replaces the weaker": [resistance bonus, Faith bonus],
## compared in that order. Works on an item def and on the status it sets.
static func holy_strength(d: Dictionary) -> Array[float]:
	return [float(d.get("magicResistanceBonus", d.get("magic_resist", 0.0))), float(d.get("faithBonus", d.get("faith", 0)))]


## True when a new dose `d` would improve on the active one `active` (a holy_water status, or
## {} for none). An equal or weaker dose never replaces, so it is never used up.
static func holy_improves(d: Dictionary, active: Dictionary) -> bool:
	if active.is_empty():
		return true
	var a: Array[float] = holy_strength(d)
	var b: Array[float] = holy_strength(active)
	return a[0] > b[0] + 1e-9 or (absf(a[0] - b[0]) <= 1e-9 and a[1] > b[1])


## The effect in words, built from the numbers (so a number lives only in balance.json):
## "Restores 50 HP." / "Increases Faith by 3 and magic resistance by 15% until the battle ends."
static func effect_text(d: Dictionary) -> String:
	var parts: PackedStringArray = []
	if d.has("fullHeal"):
		parts.append("Restores full HP.")
	if d.has("energy"):
		parts.append("Restores %d class resource points." % d.energy)
	if d.has("regen"):
		parts.append("Restores %d HP over 10 seconds or three combat turns." % d.regen)
	if d.has("vitality"):
		parts.append("+%d%% maximum HP until battle ends." % roundi(d.vitality*100))
	if d.has("healing"):
		parts.append(Data.text("item.effect.heal") % int(d["healing"]))
	if d.has("revivePct"):
		parts.append(Data.text("item.effect.revive") % roundi(float(d["revivePct"]) * 100.0))
	if is_holy(d):
		parts.append(Data.text("item.effect.holy") % [int(d.get("faithBonus", 0)),
				roundi(float(d.get("magicResistanceBonus", 0.0)) * 100.0)])
	if d.get("id","") == "sacred_elixir":
		parts.append("Cleanses harmful conditions.")
	elif d.has("removesStatus"):
		var names: PackedStringArray = []
		for s: Variant in d["removesStatus"]:
			names.append(Data.text("status." + str(s), str(s).capitalize()))
		parts.append(Data.text("item.effect.cure") % ", ".join(names))
	if d.has("corruptionReduction"):
		parts.append(Data.text("item.effect.purify") % int(d["corruptionReduction"]))
	return " ".join(parts)


static var _icons: Dictionary = {}


## The item's icon (16×16; draw it at whole-number scales), cached; null if it has none.
static func icon(d: Dictionary) -> Texture2D:
	var path: String = str(d.get("icon", ""))
	if path.ends_with("phials.png") and d.get("id","") in Apothecary.ICONS:
		var id: String = d.id
		if not _icons.has(id):
			var image := Apothecary.icon(id).get_image()
			image.resize(16,16,Image.INTERPOLATE_LANCZOS)
			_icons[id] = ImageTexture.create_from_image(image)
		return _icons[id]
	if path.is_empty():
		return null
	if not _icons.has(path):
		_icons[path] = load(path) if ResourceLoader.exists(path) else null
	return _icons[path]


# --- validation --------------------------------------------------------------------------

static func validate_doc(data: Node) -> PackedStringArray:
	return validate(data.doc("items"), data.doc("balance"), data.path_of("items"), data.path_of("balance"))


## items.json consumables and balance.json consumables must name the same items, and each
## must hold a known category, rarity and target, an icon that exists and sane numbers.
static func validate(items: Dictionary, balance: Dictionary, items_path: String, balance_path: String) -> PackedStringArray:
	var ci := DataCheck.new(items_path)
	var cb := DataCheck.new(balance_path)
	var list: Array = ci.arr(items.get("consumables"), "consumables")
	var cfg_doc: Dictionary = cb.dict(balance.get("consumables"), "consumables")
	var seen: Dictionary = {}
	for i: int in list.size():
		var f: String = "consumables[%d]" % i
		var it: Dictionary = ci.dict(list[i], f)
		var id: String = ci.str_of(it, "id", f)
		if id.is_empty():
			continue
		if seen.has(id):
			ci.fail(f + ".id", "duplicate id " + id)
		seen[id] = true
		ci.str_of(it, "name", f)
		ci.str_of(it, "description", f)
		var cat: String = ci.str_of(it, "category", f)
		if not cat.is_empty() and not CATEGORIES.has(cat):
			ci.fail(f + ".category", "unknown category %s (expected one of %s)" % [cat, ", ".join(CATEGORIES)])
		var rar: String = ci.str_of(it, "rarity", f)
		if not rar.is_empty() and not RARITIES.has(rar):
			ci.fail(f + ".rarity", "unknown rarity %s (expected one of %s)" % [rar, ", ".join(RARITIES)])
		var tgt: String = ci.str_of(it, "target", f)
		if not tgt.is_empty() and not TARGETS.has(tgt):
			ci.fail(f + ".target", "unknown target " + tgt)
		var icon: String = ci.str_of(it, "icon", f)
		if not icon.is_empty():
			ci.res_file(icon, f + ".icon")
		var start: float = ci.num(it, "start", f, true)
		if start < 0 or start != floorf(start):
			ci.fail(f + ".start", "expected a whole number ≥ 0")
		for old: Variant in it.get("formerIds", []):
			if not (old is String):
				ci.fail(f + ".formerIds", "expected strings")
		# --- the numbers ---
		var bf: String = "consumables." + id
		if not cfg_doc.has(id):
			cb.fail(bf, "missing: every items.json consumable needs its numbers here")
			continue
		var cfg: Dictionary = cb.dict(cfg_doc[id], bf)
		for k: String in cfg:
			if not EFFECT_KEYS.has(k) and not FLAG_KEYS.has(k) and k != "note":
				cb.fail(bf + "." + k, "unknown key")
		var stack: float = cb.num(cfg, "maxStack", bf)
		if stack < 1 or stack != floorf(stack):
			cb.fail(bf + ".maxStack", "expected a whole number ≥ 1")
		elif start > stack:
			ci.fail(f + ".start", "more than maxStack (%d)" % int(stack))
		var in_combat: bool = cb.boolean(cfg, "usableInCombat", bf, false)
		var outside: bool = cb.boolean(cfg, "usableOutsideCombat", bf, false)
		if not in_combat and not outside:
			cb.fail(bf, "usable nowhere: set usableInCombat or usableOutsideCombat")
		var effects: int = 0
		for k: String in EFFECT_KEYS:
			if cfg.has(k):
				effects += 1
		if effects == 0:
			cb.fail(bf, "no effect (one of %s)" % ", ".join(EFFECT_KEYS))
		for k: String in ["healing", "corruptionReduction","energy","regen"]:
			if cfg.has(k):
				var n: float = cb.num(cfg, k, bf)
				if n <= 0 or n != floorf(n):
					cb.fail(bf + "." + k, "expected a whole number above 0")
		if cfg.has("revivePct"):
			var p: float = cb.num(cfg, "revivePct", bf)
			if p <= 0.0 or p > 1.0:
				cb.fail(bf + ".revivePct", "expected 0 < revivePct ≤ 1")
			if tgt != "fallen_ally":
				ci.fail(f + ".target", "a revive item targets fallen_ally")
			if outside:
				cb.fail(bf + ".usableOutsideCombat", "no hero is down outside battle")
		elif tgt == "fallen_ally":
			ci.fail(f + ".target", "only a revive item (revivePct) targets fallen_ally")
		if is_holy(cfg):
			for k: String in ["faithBonus", "magicResistanceBonus", "duration"]:
				cb.has(cfg, k, bf)
			var fb: float = cb.num(cfg, "faithBonus", bf, true)
			if fb < 0 or fb != floorf(fb):
				cb.fail(bf + ".faithBonus", "expected a whole number ≥ 0")
			var mr: float = cb.num(cfg, "magicResistanceBonus", bf, true)
			if mr < 0.0 or mr >= 1.0:
				cb.fail(bf + ".magicResistanceBonus", "a share: 0.15 is +15 percentage points (expected 0 ≤ x < 1)")
			if str(cfg.get("duration", "")) != BATTLE_DURATION or not (cfg.get("duration") is String):
				cb.fail(bf + ".duration", "expected \"battle\": Holy Water lasts until the battle ends, not a number of turns")
			if outside:
				cb.fail(bf + ".usableOutsideCombat", "a battle-long modifier cannot be used outside battle")
		elif cfg.has("duration"):
			cb.fail(bf + ".duration", "only a Holy Water item (faithBonus) has a duration")
		if cfg.has("removesStatus"):
			var sl: Array = cb.arr(cfg["removesStatus"], bf + ".removesStatus")
			if sl.is_empty():
				cb.fail(bf + ".removesStatus", "empty")
			for s: Variant in sl:
				if not BattleState.IMPLEMENTED_STATUSES.has(str(s)):
					cb.fail(bf + ".removesStatus", "unknown status " + str(s))
	for id: String in cfg_doc:
		if id != "note" and not seen.has(id):
			cb.fail("consumables." + id, "not an items.json consumable")
	for i: int in list.size():
		if list[i] is Dictionary:
			for old: Variant in (list[i] as Dictionary).get("formerIds", []):
				if seen.has(str(old)):
					ci.fail("consumables[%d].formerIds" % i, "%s is still a current item" % str(old))
	var out := PackedStringArray()
	out.append_array(ci.errors)
	out.append_array(cb.errors)
	return out
