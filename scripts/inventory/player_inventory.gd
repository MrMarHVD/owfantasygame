class_name PlayerInventory
extends RefCounted
## Only the pack and armour slots own items. Shortcuts refer to item IDs
## so they survive rearrangement, stack merges and equipping armour.

signal changed

const PACK := 24
const BAR := 28
const SLOTS := 38
const ITEMS := ItemCatalog.ITEMS

var _items: Array[String] = []
var _counts: Array[int] = []
var _shortcuts: Array[String] = []


func _init() -> void:
	_items.resize(BAR)
	_counts.resize(BAR)
	_shortcuts.resize(SLOTS - BAR)


func stock() -> void:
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


## The spellbook binds a spell the player owns. Rebinding only moves the
## shortcut, leaving the spell in the pack and its hand assignments intact.
func bind_spell(id: String, index: int) -> bool:
	var source := _items.find(id)
	return index >= BAR and is_spell(source) and move(source, index)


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
		if item(destination) == id:
			return true
		var source_spell := is_spell(source)
		var destination_spell := is_spell(destination)
		if destination_spell and not source_spell:
			return false
		var old := _shortcuts.find(id)
		if old >= 0:
			# Swap like-for-like shortcuts only. Moving a spell over an item
			# must never put that item into the vacated spell slot.
			var swap := source >= BAR and source_spell == destination_spell
			_shortcuts[old] = item(destination) if swap else ""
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
