class_name PlayerInventory
extends RefCounted
## Only the pack and armour slots own items. Shortcuts refer to item IDs
## so they survive rearrangement, stack merges and equipping armour.

signal changed

const PACK := 24
const BAR := 28
const SLOTS := 38
const ITEMS := {
	"longsword": {"name": "Longsword", "category": "Weapon", "description": "A two-handed blade for sweeping cuts and thrusts."},
	"axe": {"name": "Felling axe", "category": "Tool", "description": "A broad edge for cutting through timber."},
	"apple": {"name": "Wild apple", "category": "Food", "description": "Eat to restore 100 health.", "max": 10, "pool": &"hp", "amount": 100},
	"tonic": {"name": "Herbal tonic", "category": "Drink", "description": "Drink to restore 250 stamina.", "max": 5, "pool": &"stamina", "amount": 250},
	"hide": {"name": "Tanned hide", "category": "Material", "description": "Supple leather for crafting.", "max": 20},
	"wood": {"name": "Timber", "category": "Material", "description": "Seasoned wood for crafting.", "max": 20},
	"helm": {"name": "Iron helm", "category": "Head", "description": "An open-faced helm with a padded lining.", "slot": 24},
	"cuirass": {"name": "Leather cuirass", "category": "Chest", "description": "Hardened leather plates bound with steel.", "slot": 25},
	"greaves": {"name": "Iron greaves", "category": "Legs", "description": "Curved plates secured by leather straps.", "slot": 26},
	"boots": {"name": "Trail boots", "category": "Feet", "description": "Stout leather boots with reinforced toes.", "slot": 27},
}

var _items: Array[String] = []
var _counts: Array[int] = []
var _shortcuts: Array[String] = []


func _init() -> void:
	_items.resize(BAR)
	_counts.resize(BAR)
	_shortcuts.resize(SLOTS - BAR)


func stock() -> void:
	var amounts := {"apple": 4, "tonic": 2, "hide": 3, "wood": 8}
	for id: String in ITEMS:
		add(id, amounts.get(id, 1))
	for i in 4:
		move(i, BAR + i)


func item(index: int) -> String:
	if index < 0 or index >= SLOTS:
		return ""
	return _items[index] if index < BAR else _shortcuts[index - BAR]


func quantity(id: String) -> int:
	var total := 0
	for i in BAR:
		if _items[i] == id:
			total += _counts[i]
	return total


## Add the whole pickup or leave it in the world.
func add(id: String, amount := 1) -> bool:
	if not ITEMS.has(id) or amount <= 0:
		return false
	var limit: int = ITEMS[id].get("max", 1)
	var space := 0
	for i in PACK:
		if _items[i] == "" or _items[i] == id:
			space += limit - _counts[i]
	if amount > space:
		return false
	for match_id in [id, ""]:
		for i in PACK:
			if _items[i] != match_id:
				continue
			var taken := mini(amount, limit - _counts[i])
			_items[i] = id
			_counts[i] += taken
			amount -= taken
			if amount == 0:
				changed.emit()
				return true
	return false


func resolve(index: int) -> int:
	var id := item(index)
	if id == "":
		return -1
	return index if index < BAR else _items.rfind(id)


func remove(index: int, amount := 1) -> bool:
	var source := resolve(index)
	if source < 0 or amount <= 0 or amount > _counts[source]:
		return false
	var id := item(source)
	_counts[source] -= amount
	if _counts[source] == 0:
		_items[source] = ""
		if not _items.has(id):
			clear_shortcut(_shortcuts.find(id) + BAR, false)
	changed.emit()
	return true


func clear_shortcut(index: int, notify := true) -> void:
	if index >= BAR and index < SLOTS:
		_shortcuts[index - BAR] = ""
		if notify:
			changed.emit()


func _fits(id: String, index: int) -> bool:
	return id == "" or index < PACK or ITEMS[id].get("slot", -1) == index


func move(source: int, destination: int) -> bool:
	var id := item(source)
	if id == "" or destination < 0 or destination >= SLOTS:
		return false
	if destination >= BAR:
		var old := _shortcuts.find(id)
		if old >= 0:
			_shortcuts[old] = item(destination) if source >= BAR else ""
		_shortcuts[destination - BAR] = id
		changed.emit()
		return true
	source = resolve(source)
	if source == destination:
		return true
	var other := item(destination)
	if not _fits(id, destination) or not _fits(other, source):
		return false
	if id == other and ITEMS[id].has("max"):
		var transfer := mini(_counts[source], ITEMS[id].max - _counts[destination])
		if transfer == 0:
			return false
		_counts[destination] += transfer
		return remove(source, transfer)
	_items[source] = other
	_items[destination] = id
	var count := _counts[source]
	_counts[source] = _counts[destination]
	_counts[destination] = count
	changed.emit()
	return true


func toggle_armour(index: int) -> bool:
	var id := item(index)
	if id == "" or not ITEMS[id].has("slot"):
		return false
	var destination: int = ITEMS[id].slot
	if resolve(index) == destination:
		destination = _items.find("")
		if destination >= PACK or destination < 0:
			return false
	return move(index, destination)


func snapshot(weapon: String) -> Array:
	var result := []
	for i in SLOTS:
		var id := item(i)
		var data := {}
		if id != "":
			data = ITEMS[id].duplicate()
			data.id = id
			data.count = _counts[i] if i < BAR else quantity(id)
			data.equipped = id == weapon or resolve(i) >= PACK
		result.append(data)
	return result
