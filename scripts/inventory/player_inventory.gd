class_name PlayerInventory
extends RefCounted
## A shortcut refers to either a physical item or a learned spell by ID.
## Both survive rearrangement, stack merges and equipping armour.

signal changed

const PACK := 24
const BAR := 28
const SLOTS := 38
const ITEMS := ItemCatalog.ITEMS

var _items: Array[String] = []
var _counts: Array[int] = []
var _shortcuts: Array[String] = []
var _learned: Array[String] = []
var _cell_keys: Dictionary[int, bool] = {}


func _init() -> void:
	_items.resize(BAR)
	_counts.resize(BAR)
	_shortcuts.resize(SLOTS - BAR)


func stock() -> void:
	_learned.assign(ItemCatalog.LEARNED)
	for id: String in ItemCatalog.STARTER:
		add(id, ItemCatalog.STARTER[id])
	for i in ItemCatalog.SHORTCUTS.size():
		move(_items.find(ItemCatalog.SHORTCUTS[i]), BAR + i)


func item(index: int) -> String:
	if index < 0 or index >= SLOTS:
		return ""
	return _items[index] if index < BAR else _shortcuts[index - BAR]


func is_spell(index: int) -> bool:
	return ITEMS.get(item(index), {}).has("default_left")


func quantity(id: String) -> int:
	if id in _learned:
		return 1
	var total := 0
	for i in BAR:
		if _items[i] == id:
			total += _counts[i]
	return total


## One physical ring holds all the pairs found this session. Unlocking a
## cell does not consume its key, even when a chunk is streamed back in.
func has_cell_keys(site_seed: int) -> bool:
	return _cell_keys.has(site_seed)


func take_cell_keys(site_seed: int) -> bool:
	if _cell_keys.is_empty() and not add("oreic_keys"):
		return false
	_cell_keys[site_seed] = true
	return true


## Add the whole pickup or leave it in the world.
func add(id: String, amount := 1) -> bool:
	if not ITEMS.has(id) or id in ItemCatalog.LEARNED or amount <= 0:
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


## Physical slot, or -1 for an empty slot or learned spell.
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
			if id == "oreic_keys":
				_cell_keys.clear()
			clear_shortcut(_shortcuts.find(id) + BAR, false)
	changed.emit()
	return true


## Rebinding preserves both ownership and hand assignments.
func bind_spell(id: String, index: int) -> bool:
	if index < BAR or index >= SLOTS or not ITEMS.get(id, {}).has("default_left"):
		return false
	return quantity(id) > 0 and _bind(id, index, false)


func _bind(id: String, destination: int, from_belt: bool) -> bool:
	if item(destination) == id:
		return true
	var source_spell: bool = ITEMS[id].has("default_left")
	var destination_spell := is_spell(destination)
	if destination_spell and not source_spell:
		return false
	var old := _shortcuts.find(id)
	if old >= 0:
		# Swap like-for-like shortcuts only. Moving a spell over an item
		# must never put that item into the vacated spell slot.
		var swap := from_belt and source_spell == destination_spell
		_shortcuts[old] = item(destination) if swap else ""
	_shortcuts[destination - BAR] = id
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
		return _bind(id, destination, source >= BAR)
	source = resolve(source)
	if source < 0:
		return false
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


func snapshot(weapon: String, left_spell := &"", right_spell := &"") -> Array:
	var result := []
	for i in SLOTS:
		var id := item(i)
		var data := {}
		if id != "":
			data = ITEMS[id].duplicate()
			data.id = id
			data.count = _counts[i] if i < BAR else quantity(id)
			data.equipped = id == weapon or resolve(i) >= PACK
			if data.has("default_left"):
				data.hand = ("L" if id == left_spell else "") + ("R" if id == right_spell else "")
				data.equipped = data.hand != ""
		result.append(data)
	return result
