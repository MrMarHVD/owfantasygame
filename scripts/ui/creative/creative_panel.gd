extends "res://scripts/ui/components/item_slots.gd"
## The creative catalogue is a view of physical items. Selecting a shortcut
## also requests the item, so a fresh command takes a single keystroke.
signal item_requested(id: String, shortcut: int)
signal remove_requested(id: String)
signal clear_requested()
signal inventory_requested()
signal close_requested()

const CLEAR := Rect2(607, 58, 217, 38)
const INVENTORY := Rect2(836, 58, 150, 38)
const CLOSE := Rect2(998, 58, 157, 38)
const ADD := Rect2(811, 459, 176, 42)
const REMOVE := Rect2(996, 459, 159, 42)
const AZURE := Color("9ccff5")
const RUST := Color("eda784")
const VIOLET := Color("d3afff")
const FACTION_CAPTION := 13
const COMMAND_WIDTH := {&"knight_archer": 94, &"skeleton_archer": 107, &"dragon": 85}
const GEAR_LABELS := ["KNIGHT ARMOR", "RUSTED ARMOR", "MAGE ROBES", "SOLDIER ARMOR"]
const ARMOR_PITCH := 161
const ARMOR_GROUP := {
	"knight": 0, "skeleton": 1, "mage": 2,
	"knight_archer": 0, "skeleton_archer": 1, "soldier": 3,
}
const SUPPLY_COLUMNS := 9

var _command_rects: Array[Rect2] = []
var _rows: Array = [[], [], [], []]
var _row := 0
var _column := 0
var _last_command := 0
var _slots: Array
var _message := ""
var _hover := Rect2()
var _confirm_clear := false


func _ready() -> void:
	for id: String in ItemCatalog.ITEMS:
		var definition: Dictionary = ItemCatalog.ITEMS[id]
		if id in ItemCatalog.LEARNED or definition.category == "Key":
			continue
		if definition.has("spawn"):
			var width: int = COMMAND_WIDTH.get(definition.spawn, 63)
			var x: float = 125.0 if _command_rects.is_empty() else _command_rects.back().end.x + 5.0
			_command_rects.append(Rect2(x, 145, width, 85))
			_rows[0].append(id)
		elif definition.has("armor_set"):
			_rows[1].append(id)
		else:
			_rows[2 if _rows[2].size() < SUPPLY_COLUMNS else 3].append(id)
	visibility_changed.connect(_reset)


func _reset() -> void:
	_confirm_clear = false
	_hover = Rect2()
	queue_redraw()


func render(slots: Array, message: String) -> void:
	_slots = slots
	_message = message
	queue_redraw()


func selected_item() -> String:
	return _rows[_row][_column]


func _select(row: int, column: int) -> void:
	_row = row
	_column = column
	if row == 0:
		_last_command = column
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
		_select(_row, posmod(_column + step, _rows[_row].size()))
	elif key == KEY_UP or key == KEY_DOWN:
		var next := posmod(_row + (-1 if key == KEY_UP else 1), _rows.size())
		# Archers share the armour of their faction. Return to the same
		# command when navigating back up from its armour.
		if _row == 0 and next == 1 and _armor_group(_column) >= 0:
			_select(1, _armor_group(_column) * ARMOR.size())
		elif _row == 1 and next == 0:
			var group := floori(float(_column) / ARMOR.size())
			_select(0, _command_for_group(group))
		else:
			_select(next, _closest_column(next))
	elif not echo:
		if key >= KEY_0 and key <= KEY_9:
			_take(BAR + (key - KEY_0 + 9) % 10)
		elif key in [KEY_ENTER, KEY_KP_ENTER]:
			_take()
		elif key in [KEY_DELETE, KEY_BACKSPACE]:
			_remove()
		elif key == KEY_X:
			_clear()


func _armor_group(command: int) -> int:
	return ARMOR_GROUP.get(ItemCatalog.ITEMS[_rows[0][command]].spawn, -1)


func _command_for_group(group: int) -> int:
	if group == _armor_group(_last_command):
		return _last_command
	for command in _rows[0].size():
		if group == _armor_group(command):
			return command
	return _last_command


func _closest_column(row: int) -> int:
	var center := _item_rect(_row, _column).get_center().x
	var distance := INF
	var closest := 0
	for col in _rows[row].size():
		var gap := absf(_item_rect(row, col).get_center().x - center)
		if gap < distance:
			distance = gap
			closest = col
	return closest


func _item_rect(row: int, column: int) -> Rect2:
	if row == 0:
		return _command_rects[column]
	if row == 1:
		var group := floori(float(column) / ARMOR.size())
		return Rect2(125 + group * ARMOR_PITCH + (column % ARMOR.size()) * 39, 259, 36, 64)
	return Rect2(125 + column * 72, 363 if row == 2 else 437, 60, 66)


func _slot_rect(index: int) -> Rect2:
	return Rect2(284 + (index - BAR) * 72, 632, 64, 64)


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
	for row in _rows.size():
		for col in _rows[row].size():
			var rect := _item_rect(row, col)
			if rect.has_point(point):
				if choose:
					_select(row, col)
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
	draw_rect(Rect2(Vector2.ZERO, size), Color("020e16ac"))
	_begin_layout(true)
	_box(Rect2(88, 38, 1104, 540), INK, RULE, 18)
	_crest(Vector2(137, 79), 15, MINT)
	_text("Creative", 168, 91, 300, 34, PAPER)
	_button(CLEAR, "X    Confirm clear" if _confirm_clear else "X    Clear fighters", HEALTH if _confirm_clear else SILVER)
	_button(INVENTORY, "I    Inventory")
	_button(CLOSE, "P / Esc    Close")
	_text("SPAWN COMMANDS", 125, 132, 300, CAPTION, GOLD)
	for group in GEAR_LABELS.size():
		var first := group * ARMOR.size()
		_text(GEAR_LABELS[group], _item_rect(1, first).position.x, 249, ARMOR_PITCH, CAPTION, _tint(_rows[1][first]))
	_text("WEAPONS & SUPPLIES", 125, 353, 300, CAPTION, GOLD)
	for row in _rows.size():
		for col in _rows[row].size():
			_entry(row, col)
	draw_line(Vector2(786, 120), Vector2(786, 501), RULE)
	_details()
	draw_line(Vector2(125, 520), Vector2(1155, 520), RULE)
	var hint := "Click or arrows    Select          Enter    Add to pack          Click a slot or press 1–0    Add and assign"
	if _confirm_clear:
		hint = "Clear every spawned fighter?   Press X or click Confirm clear again.   Select an item to cancel."
	elif not _message.is_empty():
		hint = _message
	_text(hint, 115, 556, 1050, BODY, SILVER if _message.is_empty() else GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_text("QUICK ACCESS", 485, 611, 310, 15, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(BAR, SLOTS):
		var rect := _slot_rect(i)
		_slot(rect, i, _slots[i], rect == _hover, false, false)


func _button(rect: Rect2, label: String, tint := PAPER) -> void:
	_box(rect, ACTIVE if tint == MINT else TILE, GOLD if rect == _hover else RULE)
	_text(label, rect.position.x, rect.get_center().y + 6, rect.size.x, BODY, tint, HORIZONTAL_ALIGNMENT_CENTER)


func _tint(id: String) -> Color:
	var definition: Dictionary = ItemCatalog.ITEMS[id]
	match String(definition.get("spawn", definition.get("armor_set", ""))):
		"knight", "knight_archer": return AZURE
		"skeleton", "skeleton_archer", "rust": return RUST
		"mage": return VIOLET
		"aptyne": return MINT
		"dragon": return HEALTH
		_: return GOLD


func _entry(row: int, col: int) -> void:
	var id: String = _rows[row][col]
	var rect := _item_rect(row, col)
	var selected := row == _row and col == _column
	var tint := _tint(id)
	_box(rect, Color(tint, 0.16) if selected else TILE, tint if selected or _hover == rect else RULE)
	if selected:
		_diamond(Vector2(rect.get_center().x, rect.end.y), 5, tint)
	if row == 0:
		_icon(ICONS.find(id), Rect2(rect.get_center() - Vector2(21, 40), Vector2(42, 42)))
		var definition: Dictionary = ItemCatalog.ITEMS[id]
		var label: String = definition.name
		if label.begins_with("Spawn "):
			label = label.trim_prefix("Spawn ").capitalize()
		_text(label, rect.position.x, rect.end.y - 27, rect.size.x, FACTION_CAPTION, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
		var faction: StringName = ItemCatalog.SPAWN_FACTIONS[definition.spawn]
		var badge := ItemCatalog.faction_name(faction).to_upper()
		_text(badge, rect.position.x, rect.end.y - 10, rect.size.x, FACTION_CAPTION,
				RUST if faction == &"skeleton" else (AZURE if faction == &"knight" else tint), HORIZONTAL_ALIGNMENT_CENTER)
		for i in range(BAR, SLOTS):
			if _slots[i].get("id") == id:
				var key := Rect2(rect.position + Vector2(4, 4), Vector2(18, 18))
				_box(key, INK, RULE, 5)
				_text(str((i - BAR + 1) % 10), key.position.x, key.end.y - 4, key.size.x, CAPTION, tint, HORIZONTAL_ALIGNMENT_CENTER)
				break
	else:
		var icon := Vector2(34, 34) if row == 1 else Vector2(50, 50)
		_icon(ICONS.find(id), Rect2(rect.get_center() - icon * 0.5, icon))
	for i in BAR:
		if _slots[i].get("id") == id:
			var owned := Vector2(rect.end.x - 9, rect.position.y + 10) if row == 0 else rect.end - Vector2(7, 7)
			_diamond(owned, 4, MINT)
			break


func _details() -> void:
	var id := selected_item()
	var definition: Dictionary = ItemCatalog.ITEMS[id]
	var used := 0
	var count := 0
	var equipped := false
	for i in BAR:
		if i < PACK and not _slots[i].is_empty():
			used += 1
		if _slots[i].get("id") == id:
			count += _slots[i].count
			equipped = i >= PACK
	var center := Vector2(983, 211)
	var tint := _tint(id)
	var category: String = definition.category.to_upper()
	if definition.has("spawn"):
		var faction: StringName = ItemCatalog.SPAWN_FACTIONS[definition.spawn]
		category = "%s FACTION   ·   REUSABLE COMMAND" % ItemCatalog.faction_name(faction).to_upper()
	_text(category, 811, 132, 344, CAPTION, tint, HORIZONTAL_ALIGNMENT_CENTER)
	for radius in [68, 74]:
		draw_arc(center, radius, 0, TAU, 80, Color(tint, 0.4), 1, true)
	for side in [Vector2.LEFT, Vector2.RIGHT]:
		draw_line(center + side * 84, center + side * 137, RULE)
		_crest(center + side * 137, 5, tint)
	_icon(ICONS.find(id), Rect2(center - Vector2(64, 64), Vector2(128, 128)))
	_text(definition.name, 811, 319, 344, 25, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	draw_multiline_string(ThemeDB.fallback_font, Vector2(811, 350), definition.description, HORIZONTAL_ALIGNMENT_CENTER, 344, BODY, 3, SILVER)
	_text("Equipped" if equipped else "Owned   %d" % count, 811, 439, 170, BODY, MINT if count else SILVER)
	_text("Pack   %d / %d" % [used, PACK], 985, 439, 170, BODY, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	var unique_owned := count > 0 and not definition.has("max")
	_button(ADD, "Already owned" if unique_owned else "Enter   Add to pack", SILVER if unique_owned else MINT)
	_button(REMOVE, "Del   Remove", SILVER)
