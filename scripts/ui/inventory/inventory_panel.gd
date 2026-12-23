extends "res://scripts/ui/components/item_slots.gd"
## Pack, equipped armour and shortcuts share the inventory model's slot indices.
signal spellbook_requested()
signal close_requested()
signal focused(index: int)
signal clicked(index: int)
signal activated(index: int)
signal moved(source: int, dest: int)

const PACK_TAB := 0
const ARMOUR_TAB := 1
const BOOK_TAB := 2
const CLOSE := 3
const PAGE_SIZE := 14
const ROW_HEIGHT := 46.0 / 1.5
const LIST_TOP := 149.0

var _slots: Array = []
var _selected := 0
var _active := -1
var _opened := false
var _message := ""
var _inset := 0.0
var _tab := PACK_TAB
var _order: Array[int] = []
var _rows: Array[int] = []
var _rects: Dictionary[int, Rect2] = {}
var _scroll := 0
var _source := -1
var _origin: Vector2
var _cursor: Vector2
var _dragging := false
var _pressed := -1
var _pickup := ""


func set_pickup_hint(id: String) -> void:
	if _pickup != id:
		_pickup = id
		queue_redraw()


func render(slots: Array, selected: int, opened: bool, active: int, message: String) -> void:
	_slots = slots
	_selected = selected
	_active = active
	_opened = opened
	_message = message
	mouse_filter = MOUSE_FILTER_STOP if opened else MOUSE_FILTER_IGNORE
	if opened:
		if selected < BAR:
			_tab = PACK_TAB if selected < PACK else ARMOUR_TAB
		_layout_rows()
	else:
		_source = -1
		_dragging = false
		_pressed = -1
		_cursor = Vector2.ZERO
		mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()


func set_bottom_inset(pixels: float) -> void:
	_inset = pixels
	queue_redraw()


func _group(item: Dictionary) -> int:
	if item.has("pool"):
		return 1
	if item.has("hand"):
		return 3
	if item.has("slot"):
		return 4
	if item.get("category") in ["Weapon", "Tool"]:
		return 0
	return 2


## Group the initial loadout once. Re-sorting on refresh would undo manual
## swaps. Reveal vacant destinations during a drag without moving filled rows.
func _layout_rows() -> void:
	if _order.is_empty():
		var groups := [[], [], [], [], []]
		for i in PACK:
			groups[_group(_slots[i])].append(i)
		for group in groups:
			_order.append_array(group)
	_rows.clear()
	var empty: Array[int] = []
	for i in _order:
		if _slots[i].is_empty():
			empty.append(i)
		else:
			_rows.append(i)
	if _dragging:
		_rows.append_array(empty)
	elif _selected in empty:
		_rows.append(_selected)
	elif _rows.is_empty():
		_rows.append(empty[0])
	_scroll = mini(_scroll, maxi(0, _rows.size() - PAGE_SIZE))
	if _selected < PACK:
		var row := _rows.find(_selected)
		_scroll = clampi(_scroll, row - PAGE_SIZE + 1, row)
	_place_rows()


func _place_rows() -> void:
	_rects.clear()
	var top := LIST_TOP
	var gaps := 0
	var previous := -1
	for row in range(_scroll, mini(_scroll + PAGE_SIZE, _rows.size())):
		var index := _rows[row]
		var group := _group(_slots[index])
		if previous != -1 and previous != group and gaps < 3:
			top += 8
			gaps += 1
		_rects[index] = Rect2(20, top, 440, ROW_HEIGHT)
		top += ROW_HEIGHT
		previous = group


func _spellbook_rect() -> Rect2:
	return _inventory_tab_rect(BOOK_TAB)


func _belt_inset() -> float:
	return 0.0 if _opened else _inset - _offset().y / _scale_factor() - 5


func _slot_rect(index: int) -> Rect2:
	if index >= BAR:
		return _belt_rect(index, _belt_inset())
	if index >= PACK:
		if _tab == ARMOUR_TAB:
			return Rect2(20, 168 + (index - PACK) * 99.33, 490, 83)
		return Rect2()
	return _rects.get(index, Rect2()) if _tab == PACK_TAB else Rect2()


func neighbor(index: int, direction: Vector2i) -> int:
	if index >= BAR:
		if direction.y < 0:
			return BAR - 1 if _tab == ARMOUR_TAB else _rows.back()
		return clampi(index + direction.x, BAR, SLOTS - 1)
	if index >= PACK:
		if direction.x < 0:
			return _rows[_scroll]
		return clampi(index + direction.y, PACK, BAR)
	if direction.x > 0:
		return _slots[index].get("slot", PACK)
	var row := _rows.find(index) + direction.y
	return BAR if row >= _rows.size() else _rows[maxi(row, 0)]


func _hit(at: Vector2) -> int:
	for i in _slots.size():
		if _slot_rect(i).has_point(at):
			return i
	return -1


func _button_at(at: Vector2) -> int:
	if INVENTORY_CLOSE_RECT.has_point(at):
		return CLOSE
	for tab in 3:
		if _inventory_tab_rect(tab).has_point(at):
			return tab
	return -1


func _switch_tab(tab: int) -> void:
	match tab:
		PACK_TAB:
			focused.emit(_rows[_scroll])
		ARMOUR_TAB:
			focused.emit(PACK)
		BOOK_TAB:
			spellbook_requested.emit()
		CLOSE:
			close_requested.emit()


## Hover a tab while carrying armour to choose a specific target, or release
## on the tab itself for the matching equipment slot / first free pack row.
func _drop_target(button: int) -> int:
	if button == ARMOUR_TAB:
		return _slots[_source].get("slot", -1)
	if button == PACK_TAB and _source >= PACK:
		return _slots.slice(0, PACK).find({})
	return _hit(_cursor)


func _wheel(step: int) -> void:
	if _tab != PACK_TAB:
		return
	_scroll = clampi(_scroll + step, 0, maxi(0, _rows.size() - PAGE_SIZE))
	_place_rows()
	var index := _hit(_cursor)
	if index < 0 or index >= PACK:
		var row := clampi(_rows.find(_selected), _scroll, _scroll + PAGE_SIZE - 1)
		index = _rows[mini(row, _rows.size() - 1)]
	focused.emit(index)
	queue_redraw()


func _motion(button: int) -> void:
	if _source >= 0 and not _dragging and not _slots[_source].is_empty() and _cursor.distance_to(_origin) > 5:
		_dragging = true
		_layout_rows()
	var index := _hit(_cursor)
	if _dragging and button in [PACK_TAB, ARMOUR_TAB] and button != _tab:
		index = _drop_target(button)
		if index < 0:
			_switch_tab(button)
	if index >= 0 and index != _selected:
		focused.emit(index)
	if _dragging:
		queue_redraw()


func _release(button: int) -> void:
	var target := _drop_target(button) if _dragging else _hit(_cursor)
	var source := _source
	var pressed := _pressed
	var dragged := _dragging
	_pressed = -1
	_source = -1
	_dragging = false
	_layout_rows()
	queue_redraw()
	if pressed >= 0 and pressed == button:
		_switch_tab(button)
	elif dragged and target >= 0 and target != source:
		moved.emit(source, target)
	elif not dragged and target >= 0 and target == source:
		clicked.emit(target)


func _gui_input(event: InputEvent) -> void:
	if not _opened or not event is InputEventMouse:
		return
	var previous := _button_at(_cursor)
	_cursor = (event.position - _offset()) / _scale_factor()
	var button := _button_at(_cursor)
	if button != previous:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if button >= 0 else CURSOR_ARROW
		queue_redraw()
	if event is InputEventMouseMotion:
		_motion(button)
	elif event is InputEventMouseButton:
		if not event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_release(button)
			return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_wheel(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			return
		if event.button_index == MOUSE_BUTTON_LEFT and button >= 0:
			_pressed = button
			return
		var index := _hit(_cursor)
		# A single click already toggles a spell.
		if index < 0 or _dragging or (event.double_click and _slots[index].has("hand")):
			return
		if event.button_index == MOUSE_BUTTON_RIGHT or (event.button_index == MOUSE_BUTTON_LEFT and event.double_click):
			_source = -1
			focused.emit(index)
			activated.emit(index)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_source = index
			_origin = _cursor


func _pack_list() -> void:
	for index in _rects:
		var item: Dictionary = _slots[index]
		var rect := _rects[index]
		var center := rect.get_center().y
		var chosen := index == _selected
		if chosen:
			_highlight(rect)
		if item.is_empty():
			_diamond(Vector2(77, center), 3, RULE)
			_serif("Empty", 103, center + 6, 280, 19, SILVER)
			continue
		var color := VIOLET if item.has("hand") else PAPER
		if chosen:
			color = GOLD
		if _dragging and _source == index:
			color.a = 0.4
		_glyph(item.id, Rect2(67, center - 10, 20, 20), color)
		_serif(item.name, 103, center + 6, 242, 19, color, HORIZONTAL_ALIGNMENT_LEFT, chosen)
		var hand: String = item.get("hand", "")
		if hand != "":
			var label := "Both hands" if hand == "LR" else ("Left hand" if hand == "L" else "Right hand")
			_caps(label, 285, center + 4, 122, 10, VIOLET, HORIZONTAL_ALIGNMENT_RIGHT)
		elif item.equipped:
			_caps("Equipped", 320, center + 4, 87, 10, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		elif item.count > 1:
			_text("×  %d" % item.count, 351, center + 5, 56, 14, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	if _rows.size() > PAGE_SIZE:
		var unit := 452.0 / _rows.size()
		draw_rect(Rect2(449, LIST_TOP, 1, 452), RULE)
		draw_rect(Rect2(448, LIST_TOP + _scroll * unit, 2, PAGE_SIZE * unit), Color(GOLD, 0.7))


func _armour_list() -> void:
	for index in range(PACK, BAR):
		var item: Dictionary = _slots[index]
		var rect := _slot_rect(index)
		var center := rect.get_center().y
		var chosen := index == _selected
		if chosen:
			_highlight(rect)
		if item.is_empty():
			_glyph(ICONS[ICONS.find("helm") + index - PACK], Rect2(78, center - 26, 52, 52), RULE)
		else:
			_portrait(item.id, Rect2(68, center - 35, 74, 70))
		_caps(ARMOR[index - PACK], 160, center - 11, 270, 11, GOLD if chosen else SILVER)
		_serif(item.get("name", "Empty"), 160, center + 17, 320, 23,
				GOLD if chosen else PAPER, HORIZONTAL_ALIGNMENT_LEFT, chosen)


func _details() -> void:
	var item: Dictionary = _slots[_selected]
	if not item.is_empty():
		_portrait(item.id, Rect2(695, 52, 524, 355))
		_item_caption(item.category, item.name, item.description)
		return
	if _selected >= BAR:
		var key := (_selected - BAR + 1) % 10
		_item_caption("Empty slot", "Shortcut %d" % key, "Drag an item here or point at one and press its shortcut number.")
	elif _selected >= PACK:
		_item_caption("Empty slot", ARMOR[_selected - PACK], "Equip matching armour from your pack.")
	else:
		_item_caption("Empty slot", "Pack", "Drag an item here to move it.")


func _hints() -> void:
	var item: Dictionary = _slots[_selected]
	if _selected >= BAR and not item.is_empty():
		_key_hint("Del", "Clear shortcut", Vector2(67, 655))
	else:
		_key_hint("1 – 9, 0", "Assign shortcut", Vector2(67, 655))
	if item.has("hand"):
		_key_hint("J", "Left hand", Vector2(1092, 655), HORIZONTAL_ALIGNMENT_RIGHT)
		_key_hint("K", "Right hand", Vector2(1213, 655), HORIZONTAL_ALIGNMENT_RIGHT)
	elif not item.is_empty():
		var action := "Use"
		if item.has("slot") or item.category in ["Weapon", "Tool"]:
			action = "Unequip" if item.equipped else "Equip"
		elif item.has("spawn"):
			action = "Spawn"
		_key_hint("Enter", action, Vector2(1213, 655), HORIZONTAL_ALIGNMENT_RIGHT)
	if not _message.is_empty():
		_text(_message, 594, 607, 660, 16, GOLD, HORIZONTAL_ALIGNMENT_CENTER)


func _draw() -> void:
	if _slots.size() != SLOTS:
		return
	_begin_layout(true)
	if _opened:
		_menu_background()
		_heading("Inventory")
		_inventory_close(INVENTORY_CLOSE_RECT.has_point(_cursor))
		_inventory_tabs(_slots, _tab, _button_at(_cursor))
		if _tab == PACK_TAB:
			_pack_list()
		else:
			_armour_list()
		_details()
		_hints()
	else:
		var margin := _offset() / _scale_factor()
		var start := Vector2(40 - margin.x, 658 + margin.y)
		var width := _key_hint("I", "Inventory", start)
		_key_hint("B", "Spellbook", start + Vector2(width + 16, 0))
		_key_hint("O", "Forms", start - Vector2(0, 38))
		if not _message.is_empty():
			var top := _slot_rect(BAR).position.y - 52
			_banner(Rect2(430, top, 420, 34), _message)
		elif ItemCatalog.ITEMS.has(_pickup):
			var prompt: String = ("Gather " if _pickup == "flower" else "Take ") + ItemCatalog.ITEMS[_pickup].name
			var width_px := _measure(prompt, 21, true)
			var left := 640 - (width_px + 79) * .5
			var shade := Color("080e12d7")
			_shade(Rect2(left - 84, 461, 84, 46), shade, false, true)
			draw_rect(Rect2(left, 461, width_px + 79, 46), shade)
			_shade(Rect2(left + width_px + 79, 461, 84, 46), shade)
			_key_hint("G", "", Vector2(left, 484))
			_glyph(_pickup, Rect2(left + 35, 470, 28, 28), GOLD)
			_serif(prompt, left + 79, 491, width_px + 2, 21, PAPER)
	_belt(_slots, _selected if _opened else -1, _active, _belt_inset(), _source if _dragging else -1)
	if _dragging and not _slots[_source].is_empty():
		_glyph(_slots[_source].id, Rect2(_cursor - Vector2(23, 23), Vector2(46, 46)), GOLD)
