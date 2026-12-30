class_name Apothecary
extends Resource

const ICONS := ["minor_healing","health_potion","greater_health_potion","superior_healing","restoration","minor_mana","greater_mana","antidote","bandages","stamina_tonic","holy_water","blood_purifier","vitality","plague_remedy","sacred_elixir","mortar"]
@export var title: String
@export var merchant: String
@export var greeting: String
@export var rumor: String
@export var disease: String
@export_range(0,2) var portrait := 0
@export var stock: Dictionary[String,int] = {}
@export var prices: Dictionary[String,int] = {}
@export var hours: Dictionary[String,int] = {}
@export_range(0.0,1.0,0.05) var resale := 0.5
@export var gates: Dictionary[String,String] = {}

static func at(city: String) -> Apothecary:
	return load("res://shops/"+city+".tres")

static func icon(id: String) -> Texture2D:
	return Paint.cell("phials",ICONS.find(id),4,4)

func available(id: String) -> bool:
	return stock.has(id) and (not gates.has(id) or GameState.flag(gates[id]))

func ledger() -> Dictionary:
	var key := "dispensary_"+resource_path.get_file().get_basename()
	if not GameState.flags.has(key):
		GameState.flags[key] = {"remaining":{},"due":{},"sold":{}}
	return GameState.flags[key]

func left(id: String, mode: String) -> int:
	if not prices.has(id):
		return 0
	if mode == "Sell":
		# Fonts refill holy water free of charge.
		return 0 if id == "holy_water" else GameState.inventory.get(id,0)
	var book := ledger()
	if mode == "Buy back":
		return int(book.sold.get(id,0))
	if not available(id):
		return 0
	var now := float(GameState.flags.get("trade_hours",0))
	if book.due.has(id) and now >= float(book.due[id]):
		book.remaining.erase(id)
		book.due.erase(id)
	return int(book.remaining.get(id,stock[id]))

func price(id: String, mode: String) -> int:
	return maxi(1,floori(prices[id]*resale)) if mode != "Buy" else maxi(1,prices[id])

func limit(id: String, mode: String) -> int:
	var count := left(id,mode)
	if mode == "Sell":
		return count
	var space: int = ItemBook.from_data().max_stack(id)-GameState.inventory.get(id,0)
	return maxi(0,mini(mini(space,Campaign.silver()/price(id,mode)),count if count >= 0 else space))

func trade(id: String, mode: String, qty: int) -> String:
	if mode not in ["Buy","Sell","Buy back"] or qty < 1 or not prices.has(id) or not ItemBook.from_data().has(id):
		return "Invalid order."
	var count := left(id,mode)
	var selling := mode == "Sell"
	if count >= 0 and qty > count:
		return "Not enough in your pack." if selling else "Out of stock for that quantity."
	if not selling and qty > ItemBook.from_data().max_stack(id)-GameState.inventory.get(id,0):
		return "Inventory full for this medicine."
	var total := price(id,mode)*qty
	if not selling and total > Campaign.silver():
		return "Not enough silver."
	# All checks precede mutation. give_item emits the single change notification.
	var book := ledger()
	if mode != "Buy":
		book.sold[id] = int(book.sold.get(id,0)) + (qty if selling else -qty)
	elif count >= 0:
		book.remaining[id] = count-qty
		if not book.due.has(id):
			book.due[id] = float(GameState.flags.get("trade_hours",0))+maxi(1,hours.get(id,24))
	GameState.flags["silver"] = Campaign.silver() + (total if selling else -total)
	GameState.give_item(id,-qty if selling else qty)
	return ""


func figure(parent: Node, rect: Rect2, building := false, bust := false) -> Sprite2D:
	var texture := Paint.cell("physicians",portrait+(0 if building else 3),3,2)
	if bust:
		texture = Paint.region(Paint.sheet("physicians"),Rect2(portrait*512+120,519,272,228))
	var sprite := Paint.place_image(parent,texture,rect)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shops/cutout.gdshader")
	sprite.material = mat
	return sprite


func pin(parent: Control, pos: Vector2, visit: Callable) -> TextureButton:
	var button := TextureButton.new()
	button.texture_normal = icon("mortar")
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.size = Vector2(56,56)
	button.position = pos-button.size/2
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = "%s\nMedicines & Restoratives\nMerchant: %s\nStatus: Open\n[ Track location ]" % [title,merchant]
	button.pressed.connect(visit)
	parent.add_child(button)
	return button
