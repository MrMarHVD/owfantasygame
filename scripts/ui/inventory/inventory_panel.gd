extends "res://scripts/ui/components/item_slots.gd"
## One logical coordinate system for the panel, hit testing and gameplay belt.
signal spellbook_requested()
signal focused(index: int)
signal clicked(index: int)
signal activated(index: int)
signal moved(source: int, dest: int)

const GRID_TOP := 167
const GRID_STEP := 83
const TILE_SIZE := 74
const BELT_GAP := 8

var _slots: Array = []
var _selected := 0
var _active := -1
var _opened := false
var _message := ""
var _inset := 0.0
var _source := -1
var _origin: Vector2
var _cursor: Vector2
var _dragging := false
var _book_down := false


func render(slots: Array, selected: int, opened: bool, active: int, message: String) -> void:
	_slots = slots
	_selected = selected
	_active = active
	_opened = opened
	_message = message
	mouse_filter = MOUSE_FILTER_STOP if opened else MOUSE_FILTER_IGNORE
	if not opened:
		_source = -1
		_dragging = false
		_book_down = false
		_cursor = Vector2.ZERO
		mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()


func set_bottom_inset(pixels: float) -> void:
	_inset = pixels
	queue_redraw()


func _spellbook_rect() -> Rect2:
	return Rect2(630, 61, 170, 40)


func _slot_rect(index: int) -> Rect2:
	if index < PACK:
		return Rect2(304 + GRID_STEP * (index % COLUMNS), GRID_TOP + GRID_STEP * floori(float(index) / COLUMNS), TILE_SIZE, TILE_SIZE)
	if index < BAR:
		return Rect2(125, GRID_TOP + GRID_STEP * (index - PACK), TILE_SIZE, TILE_SIZE)
	var bottom := BASE.y if _opened else BASE.y + _offset().y / _scale_factor() - _inset
	var pitch := 72 if _opened else 56
	var left := (BASE.x - (SLOTS - BAR) * pitch + BELT_GAP) * 0.5
	var side := pitch - BELT_GAP
	return Rect2(left + (index - BAR) * pitch, bottom - side - MARGIN, side, side)


## Armor occupies the left column. The bottom row leads to nearby belt slots.
func neighbor(index: int, direction: Vector2i) -> int:
	if index >= BAR:
		if direction.y < 0:
			return BAR - 1 if index == BAR else PACK - COLUMNS + mini(index - BAR - 1, COLUMNS - 1)
		return clampi(index + direction.x, BAR, SLOTS - 1)
	if index >= PACK:
		if direction.x > 0:
			return (index - PACK) * COLUMNS
		return clampi(index + direction.y, PACK, BAR)
	if direction.x < 0 and index % COLUMNS == 0:
		return PACK + floori(float(index) / COLUMNS)
	if direction.x > 0 and index % COLUMNS == COLUMNS - 1:
		return index
	if direction.y > 0 and index >= PACK - COLUMNS:
		return BAR + 1 + index % COLUMNS
	return index + direction.x + direction.y * COLUMNS if index >= COLUMNS or direction.y >= 0 else index


func _hit(at: Vector2) -> int:
	for i in _slots.size():
		if _slot_rect(i).has_point(at):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if not _opened or not event is InputEventMouse:
		return
	var book := _spellbook_rect()
	var was_over_book := book.has_point(_cursor)
	_cursor = (event.position - _offset()) / _scale_factor()
	var over_book := book.has_point(_cursor)
	if was_over_book != over_book:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if over_book else CURSOR_ARROW
		queue_redraw()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and over_book and _source < 0:
			_book_down = true
			queue_redraw()
			return
		if not event.pressed and _book_down:
			_book_down = false
			queue_redraw()
			if over_book:
				spellbook_requested.emit()
			return
	var index := _hit(_cursor)
	if event is InputEventMouseMotion:
		if _source >= 0 and not _slots[_source].is_empty() and _cursor.distance_to(_origin) > 5:
			_dragging = true
		if index >= 0 and index != _selected:
			focused.emit(index)
		if _dragging:
			queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			if _dragging and index >= 0 and index != _source:
				moved.emit(_source, index)
			elif not _dragging and index >= 0 and index == _source:
				clicked.emit(index)
			_source = -1
			_dragging = false
			queue_redraw()
		elif index >= 0 and event.pressed:
			# One click already toggles a spell. Ignore the second press of a double-click.
			if _dragging or (event.double_click and _slots[index].has("hand")):
				return
			if event.button_index == MOUSE_BUTTON_RIGHT or (event.button_index == MOUSE_BUTTON_LEFT and event.double_click):
				_source = -1
				_dragging = false
				activated.emit(index)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				_source = index
				_origin = _cursor


func _details() -> void:
	var item: Dictionary = _slots[_selected]
	var empty := item.is_empty()
	var center := Vector2(1002, 247)
	for r in [82, 91]:
		draw_arc(center, r, 0, TAU, 96, RULE, 1, true)
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_diamond(center + direction * 91, 4, GOLD)
	var category := "Empty slot"
	var title := "Backpack"
	var description := "Drag an item here to move it."
	if not empty:
		category = str(item.category).capitalize()
		title = item.name
		description = item.description
		_icon(ICONS.find(item.id), Rect2(938, 183, 128, 128))
	elif _selected >= BAR:
		title = "Shortcut %d" % ((_selected - BAR + 1) % 10)
		description = "Drag an item here or point at one and press its shortcut number."
	elif _selected >= PACK:
		title = ARMOR[_selected - PACK]
		description = "Equip matching armor here."
		_icon(ICONS.find("helm") + _selected - PACK, Rect2(944, 189, 116, 116), 0.4)
	else:
		_diamond(center, 12, RULE)
	_text(category.to_upper(), 853, 371, 298, CAPTION, MINT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(title, 853, 406, 298, 26, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	draw_multiline_string(ThemeDB.fallback_font, Vector2(850, 436), description, HORIZONTAL_ALIGNMENT_CENTER, 304, BODY, 4, SILVER)


func _spellbook_button() -> void:
	var rect := _spellbook_rect()
	var hover := rect.has_point(_cursor) and _source < 0
	var fill := SPELL_INK
	if hover:
		fill = Color("39205e") if _book_down else Color("533082")
	_box(rect, fill, GOLD if hover else SPELL_RIM)
	var pos := rect.position + Vector2(10, 8)
	_box(Rect2(pos, Vector2(24, 24)), SPELL_LIGHT, Color.TRANSPARENT, 5)
	_text("B", pos.x, pos.y + 18, 24, BODY, SPELL_INK, HORIZONTAL_ALIGNMENT_CENTER)
	_text("Spellbook", pos.x + 35, pos.y + 18, 95, BODY, PAPER)
	_crest(rect.end - Vector2(20, 20), 8, GOLD)


func _panel() -> void:
	_box(Rect2(88, 38, 1104, 540), INK, RULE, 18)
	_box(Rect2(830, 115, 344, 397), Color("243e402e"), RULE, 12)
	_crest(Vector2(137, 82), 15)
	_text("Inventory", 168, 94, 400, 34, PAPER)
	_spellbook_button()
	_text("I  /  Esc     Close", 930, 89, 222, BODY, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(125, 112), Vector2(800, 112), RULE)
	_text("ARMOR", 125, 148, 140, BODY, GOLD)
	_text("BACKPACK", 304, 148, 150, BODY, GOLD)
	var used := 0
	for i in PACK:
		if not _slots[i].is_empty():
			used += 1
	_text("%d / %d" % [used, PACK], 680, 148, 113, BODY, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 4:
		_text(ARMOR[i], 212, 210 + i * GRID_STEP, 82, BODY, SILVER)
	_details()
	draw_line(Vector2(125, 520), Vector2(1155, 520), RULE)
	var hint := "Arrows   Navigate        Enter / Right click   Use or equip        Drag   Move        1–0   Assign        Del   Clear shortcut"
	if _slots[_selected].has("hand"):
		hint = "Left click / J   Toggle left hand        Right click / K   Toggle right hand        Drag   Move        1–0   Assign"
		if _selected >= BAR:
			hint += "        Del   Unequip spell"
	_text(hint if _message.is_empty() else _message, 116, 556, 1048, BODY, SILVER if _message.is_empty() else GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_text("QUICK ACCESS", 485, 611, 310, 15, PAPER, HORIZONTAL_ALIGNMENT_CENTER)


func _draw() -> void:
	if _slots.size() != SLOTS:
		return
	if _opened:
		draw_rect(Rect2(Vector2.ZERO, size), Color("020e16ac"))
	_begin_layout(true)
	if _opened:
		_panel()
	for i in range(0 if _opened else BAR, SLOTS):
		_slot(_slot_rect(i), i, _slots[i], _opened and _selected == i, i == _active, _dragging and i == _source)
	if _dragging:
		_icon(ICONS.find(_slots[_source].id), Rect2(_cursor - Vector2(29, 29), Vector2(58, 58)))
	elif not _opened and not _message.is_empty():
		var top := _slot_rect(BAR).position.y - 52
		_banner(Rect2(430, top, 420, 34), _message)
