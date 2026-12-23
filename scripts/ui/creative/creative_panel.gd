extends "res://scripts/ui/components/item_slots.gd"
## The creative catalogue is a view of physical items. Selecting a shortcut
## also requests the item, so a fresh command takes a single keystroke.
signal item_requested(id: String, shortcut: int)
signal remove_requested(id: String)
signal clear_requested()
signal inventory_requested()
signal close_requested()

enum Page { SPAWN, ARMOUR, SUPPLIES }

const TABS := ["Spawn", "Armour", "Supplies"]
const TAB_RECTS := [Rect2(67, 100, 71, 33), Rect2(206, 100, 90, 33), Rect2(365, 100, 92, 33)]
const ICON_SIZES := [25, 20, 18]
const TITLE_SIZES := [22, 19, 18]
const TITLE_STARTS := [108, 103, 101]
const CLEAR := Rect2(832, 40, 150, 36)
const INVENTORY := Rect2(997, 40, 108, 36)
const CLOSE := INVENTORY_CLOSE_RECT
const ADD := Rect2(1068, 636, 153, 38)
const REMOVE := Rect2(950, 636, 109, 38)
const AZURE := Color("9ccff5")
const RUST := Color("eda784")
const FACTION_CAPTION := 11
const ARMOR_GROUP := {
	"knight": 0, "skeleton": 1, "mage": 2,
	"knight_archer": 0, "skeleton_archer": 1, "soldier": 3, "villager": 4,
}

var _pages: Array = [[], [], []]
var _page := Page.SPAWN
var _selection: Array[int] = [0, 0, 0]
var _supply_offsets: Array[int] = []
var _slots: Array
var _counts: Dictionary = {}
var _equipped: Array[String] = []
var _used := 0
var _message := ""
var _hover := Rect2()
var _confirm_clear := false


func _ready() -> void:
	# Keep the catalogue order inside each group and separate them with whitespace.
	var supplies := [[], [], [], [], []]
	for id: String in ItemCatalog.ITEMS:
		var definition: Dictionary = ItemCatalog.ITEMS[id]
		if id in ItemCatalog.LEARNED or definition.category == "Key":
			continue
		if definition.has("spawn"):
			_pages[Page.SPAWN].append(id)
		elif definition.has("armor_set") or definition.has("garment"):
			_pages[Page.ARMOUR].append(id)
		elif definition.has("slot"):
			supplies[3].append(id)
		else:
			match definition.category:
				"Weapon", "Tool": supplies[0].append(id)
				"Food", "Drink", "Medicine": supplies[1].append(id)
				"Spell": supplies[4].append(id)
				_: supplies[2].append(id)
	for group in supplies.size():
		for id in supplies[group]:
			_pages[Page.SUPPLIES].append(id)
			_supply_offsets.append(group * 6)
	visibility_changed.connect(_reset)


func _reset() -> void:
	_confirm_clear = false
	_hover = Rect2()
	mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()


func render(slots: Array, message: String) -> void:
	_slots = slots
	_message = message
	_counts.clear()
	_equipped.clear()
	_used = 0
	for i in mini(BAR, slots.size()):
		var item: Dictionary = slots[i]
		if item.is_empty():
			continue
		if i < PACK:
			_used += 1
		if item.equipped:
			_equipped.append(item.id)
		_counts[item.id] = _counts.get(item.id, 0) + item.count
	queue_redraw()


func selected_item() -> String:
	return _pages[_page][_selection[_page]]


func _select(page: Page, index: int) -> void:
	_page = page
	_selection[page] = index
	_reset()


func _clear() -> void:
	if _confirm_clear:
		_confirm_clear = false
		clear_requested.emit()
	else:
		_confirm_clear = true
	queue_redraw()


func _take(shortcut := -1) -> void:
	_confirm_clear = false
	item_requested.emit(selected_item(), shortcut)


func _remove() -> void:
	_confirm_clear = false
	remove_requested.emit(selected_item())


func handle_key(key: Key, echo: bool) -> void:
	if key == KEY_LEFT or key == KEY_RIGHT:
		var step := -1 if key == KEY_LEFT else 1
		_select(_page, posmod(_selection[_page] + step, _pages[_page].size()))
	elif key == KEY_UP or key == KEY_DOWN:
		_change_page(-1 if key == KEY_UP else 1)
	elif not echo:
		if key == KEY_TAB:
			_change_page(1)
		elif key >= KEY_0 and key <= KEY_9:
			_take(BAR + (key - KEY_0 + 9) % 10)
		elif key in [KEY_ENTER, KEY_KP_ENTER]:
			_take()
		elif key in [KEY_DELETE, KEY_BACKSPACE]:
			_remove()
		elif key == KEY_X:
			_clear()


## Preserve the arrow shortcut from a command to its outfit. Archers share
## armour, so prefer the previous command when returning to the Spawn tab.
func _change_page(step: int) -> void:
	var next := posmod(_page + step, TABS.size()) as Page
	var index := _selection[next]
	if _page == Page.SPAWN and next == Page.ARMOUR:
		var group := _armor_group(_selection[_page])
		if group >= 0:
			index = group * ARMOR.size()
		else:
			# Commands without an outfit keep their relative position down the list.
			var ratio: float = float(_selection[_page]) / (_pages[_page].size() - 1)
			index = roundi(ratio * (_pages[next].size() - 1))
	elif _page == Page.ARMOUR and next == Page.SPAWN:
		var group := floori(float(_selection[_page]) / ARMOR.size())
		if group != _armor_group(index):
			for i in _pages[Page.SPAWN].size():
				if group == _armor_group(i):
					index = i
					break
	_select(next, index)


func _armor_group(index: int) -> int:
	var command: String = _pages[Page.SPAWN][index]
	return ARMOR_GROUP.get(ItemCatalog.ITEMS[command].spawn, -1)


func _item_rect(page: Page, index: int) -> Rect2:
	if page == Page.SPAWN:
		var row := floori(475.0 / _pages[Page.SPAWN].size())
		return Rect2(31, 145 + index * row, 409, row)
	if page == Page.ARMOUR:
		var gap := floori(float(index) / ARMOR.size()) * 6
		return Rect2(31, 145 + index * 26 + gap, 409, 26)
	var pitch := 37.0 / 1.5
	var top := roundi(index * pitch)
	return Rect2(31, 145 + top + _supply_offsets[index], 409, roundi((index + 1) * pitch) - top)


func _slot_rect(index: int) -> Rect2:
	return _belt_rect(index)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var point: Vector2 = (event.position - _offset()) / _scale_factor()
	var choose: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var rect := _hit(point, choose)
	if _hover != rect:
		_hover = rect
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if rect.has_area() else CURSOR_ARROW
		queue_redraw()


func _hit(point: Vector2, choose: bool) -> Rect2:
	for rect in [CLEAR, INVENTORY, CLOSE, ADD, REMOVE]:
		if rect.has_point(point):
			if choose:
				match rect:
					CLEAR: _clear()
					INVENTORY: inventory_requested.emit()
					CLOSE: close_requested.emit()
					ADD: _take()
					REMOVE: _remove()
			return rect
	for tab in TABS.size():
		if TAB_RECTS[tab].has_point(point):
			if choose:
				_select(tab as Page, _selection[tab])
			return TAB_RECTS[tab]
	for index in _pages[_page].size():
		var rect := _item_rect(_page, index)
		if rect.has_point(point):
			if choose:
				_select(_page, index)
			return rect
	for i in range(BAR, SLOTS):
		var rect := _slot_rect(i)
		if rect.has_point(point):
			if choose:
				_take(i)
			return rect
	return Rect2()


func _draw() -> void:
	if _slots.size() != SLOTS:
		return
	_begin_layout(true)
	_menu_background()
	_heading("Creative catalogue")
	_button(CLEAR, "X", "Confirm clear" if _confirm_clear else "Clear spawns", HEALTH if _confirm_clear else PAPER)
	_button(INVENTORY, "I", "Inventory")
	_inventory_close(_hover == CLOSE)
	_tabs()
	for index in _pages[_page].size():
		_entry(index)
	_details()
	_key_hint("1 – 9, 0", "Add and assign", Vector2(67, 655))
	var hovered := -1
	for i in range(BAR, SLOTS):
		if _hover == _slot_rect(i):
			hovered = i
	_belt(_slots, hovered, -1)
	_button(REMOVE, "DEL", "Remove")
	_button(ADD, "ENTER", "Add to pack")


func _button(rect: Rect2, key: String, caption: String, tint := PAPER) -> void:
	_key_hint(key, caption, rect.get_center(), HORIZONTAL_ALIGNMENT_CENTER, GOLD if _hover == rect else tint)


func _tabs() -> void:
	draw_line(Vector2(67, 133), Vector2(457, 133), RULE, 1)
	for tab in TABS.size():
		var rect: Rect2 = TAB_RECTS[tab]
		_item_tab(rect, TABS[tab], str(_pages[tab].size()), tab == _page, _hover == rect)


func _title(id: String) -> String:
	var title: String = ItemCatalog.ITEMS[id].name
	return title.trim_prefix("Spawn ").capitalize() if title.begins_with("Spawn ") else title


func _entry(index: int) -> void:
	var id: String = _pages[_page][index]
	var definition: Dictionary = ItemCatalog.ITEMS[id]
	var rect := _item_rect(_page, index)
	var y := rect.get_center().y
	var selected := index == _selection[_page]
	var strip := Rect2(25, rect.position.y, 440, rect.size.y)
	if selected:
		_highlight(strip)
	elif _hover == rect:
		_shade(strip, Color(GOLD, 0.12))
	var color := VIOLET if definition.category == "Spell" else PAPER
	if selected or _hover == rect:
		color = GOLD
	var icon_size: int = ICON_SIZES[_page]
	var px: int = TITLE_SIZES[_page]
	var x: int = TITLE_STARTS[_page]
	var title := _title(id)
	_glyph(id, Rect2(67, y - icon_size * 0.5, icon_size, icon_size), color)
	_serif(title, x, y + px * 0.33, 240, px, color, HORIZONTAL_ALIGNMENT_LEFT, selected)
	var title_width := _font(true, selected).get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var after := x + title_width + 13
	if _page == Page.SPAWN:
		var faction: StringName = ItemCatalog.SPAWN_FACTIONS[definition.spawn]
		var tint := PAPER
		match faction:
			&"knight": tint = AZURE
			&"skeleton": tint = RUST
			&"dragon", &"tiamat": tint = HEALTH
		_caps(ItemCatalog.faction_name(faction), 320, y + 4, 90, FACTION_CAPTION, tint, HORIZONTAL_ALIGNMENT_RIGHT)
		for i in range(BAR, SLOTS):
			if _slots[i].get("id") == id:
				_box(Rect2(after, y - 8, 15, 16), Color.TRANSPARENT, RULE, 2)
				_text(str((i - BAR + 1) % 10), after, y + 4, 15, 11, SILVER, HORIZONTAL_ALIGNMENT_CENTER)
				return
	elif _page == Page.ARMOUR:
		_caps(definition.category, 340, y + 4, 82, 10, GOLD if selected else SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	elif id in _equipped:
		_caps("Equipped", 315, y + 4, 92, 10, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	elif _counts.get(id, 0) > 1:
		_text("×  %d" % _counts[id], 340, y + 5, 67, 14, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	if _counts.has(id):
		_diamond(Vector2(after, y), 3, GOLD if id in _equipped else SILVER)


func _details() -> void:
	var id := selected_item()
	var definition: Dictionary = ItemCatalog.ITEMS[id]
	var portrait := Rect2(695, 83, 524, 312)
	if id == "spawn_dragon":
		portrait = Rect2(672, 92, 562, 292)
	elif id == "shortsword":
		portrait = Rect2(798, 114, 346, 289)
	_portrait(id, portrait)
	var category: String = "Reusable command" if definition.has("spawn") else definition.category
	_item_caption(category, _title(id), definition.description)
	var owned := "Equipped" if id in _equipped else "Owned    %d" % _counts.get(id, 0)
	var status := "%s       Pack    %d / %d" % [owned, _used, PACK]
	if _confirm_clear:
		status = "Clear all spawns? Press X again to confirm or select an item to cancel."
	elif not _message.is_empty():
		status = _message
	_text(status, 667, 594, 580, 14, GOLD if _confirm_clear or not _message.is_empty() else SILVER, HORIZONTAL_ALIGNMENT_CENTER)
