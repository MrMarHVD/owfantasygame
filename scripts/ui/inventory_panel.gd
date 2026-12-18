extends Control
## One logical coordinate system for the panel, hit testing and gameplay belt.
signal focused(index: int)
signal clicked(index: int)
signal activated(index: int)
signal moved(source: int, dest: int)

const ART := preload("res://assets/textures/inventory/items.svg")
const ICONS := ["longsword", "axe", "apple", "tonic", "hide", "wood", "helm", "cuirass", "greaves", "boots", "flower", "oatcake", "bandage"]
const ARMOR := ["Head", "Chest", "Legs", "Feet"]
const GOLD := Color("f5d399")
const MINT := Color("95ead2")
const PAPER := Color("fff7e7")
const SILVER := Color("c2d2cf")
const RULE := Color("d7dfcd42")
const INK := Color("101e23f5")
const BASE := Vector2(1280, 720)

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
	queue_redraw()


func set_bottom_inset(pixels: float) -> void:
	_inset = pixels
	queue_redraw()


func _scale_factor() -> float:
	return maxf(0.001, minf(size.x / BASE.x, size.y / BASE.y))


func _offset() -> Vector2:
	return (size - BASE * _scale_factor()) * 0.5


func _slot_rect(index: int) -> Rect2:
	if index < 24:
		return Rect2(304 + 83 * (index % 6), 167 + 83 * floori(index / 6.0), 74, 74)
	if index < 28:
		return Rect2(125, 167 + 83 * (index - 24), 74, 74)
	var bottom := BASE.y if _opened else BASE.y + _offset().y / _scale_factor() - _inset
	var pitch := 72 if _opened else 56
	return Rect2(644 + (index - 33) * pitch, bottom - pitch - 16, pitch - 8, pitch - 8)


## Armor occupies the left column. The bottom row leads to nearby belt slots.
func neighbor(index: int, direction: Vector2i) -> int:
	if index >= 28:
		if direction.y < 0:
			return 27 if index == 28 else 18 + clampi(index - 29, 0, 5)
		return clampi(index + direction.x, 28, 37)
	if index >= 24:
		if direction.x > 0:
			return (index - 24) * 6
		return clampi(index + direction.y, 24, 28)
	if direction.x < 0 and index % 6 == 0:
		return 24 + floori(index / 6.0)
	if direction.x > 0 and index % 6 == 5:
		return index
	if direction.y > 0 and index >= 18:
		return 29 + index % 6
	return maxi(index + direction.x + direction.y * 6, 0) if index >= 6 or direction.y >= 0 else index


func _hit(at: Vector2) -> int:
	for i in _slots.size():
		if _slot_rect(i).has_point(at):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if not _opened or not event is InputEventMouse:
		return
	_cursor = (event.position - _offset()) / _scale_factor()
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
			if event.button_index == MOUSE_BUTTON_RIGHT or (event.button_index == MOUSE_BUTTON_LEFT and event.double_click):
				_source = -1
				_dragging = false
				activated.emit(index)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				_source = index
				_origin = _cursor


func _box(rect: Rect2, fill: Color, outline := Color.TRANSPARENT, radius := 7) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.border_color = outline
	style.set_border_width_all(1 if outline.a > 0 else 0)
	draw_style_box(style, rect)


func _text(value: String, x: float, y: float, width: float, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), value, align, width, px, color)


func _diamond(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
		center + Vector2.DOWN * radius, center + Vector2.LEFT * radius]), color)


func _icon(index: int, rect: Rect2, alpha := 1.0) -> void:
	if index < 0:
		_text("?", rect.position.x, rect.get_center().y + 6, rect.size.x, 20, SILVER, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var cell := Rect2(index % 5 * 192, floori(index / 5.0) * 192, 192, 192)
	draw_texture_rect_region(ART, rect, cell, Color(1, 1, 1, alpha))


func _slot(i: int) -> void:
	var rect := _slot_rect(i)
	var item: Dictionary = _slots[i]
	var chosen := _opened and _selected == i
	var active := i == _active
	var fill := Color("0b151ae5") if item.is_empty() else Color("27383ef8")
	if active:
		fill = Color("23564ff5")
	if chosen:
		fill = Color("524937")
		_box(rect.grow(4), Color("e2be6d28"), GOLD, 10)
	_box(rect, fill, GOLD if chosen else (MINT if active else RULE))
	if item.is_empty():
		if i >= 24 and i < 28:
			_icon(i - 18, rect.grow(-12), 0.38)
		else:
			_diamond(rect.get_center(), 2.5, RULE)
	else:
		_icon(ICONS.find(item.id), rect.grow(-rect.size.x * 0.1), 0.35 if _dragging and i == _source else 1.0)
		if item.count > 1:
			_box(Rect2(rect.end - Vector2(29, 19), Vector2(29, 19)), INK)
			_text(str(item.count), rect.end.x - 29, rect.end.y - 5, 25, 14, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
		if item.equipped or active:
			_diamond(Vector2(rect.end.x - 8, rect.position.y + 8), 5, MINT)
	if i >= 28:
		var pos := rect.position - Vector2(3, 5)
		_box(Rect2(pos, Vector2(20, 20)), MINT if active else INK, RULE, 5)
		_text(str((i - 27) % 10), pos.x, pos.y + 15, 20, 14, INK if active else PAPER, HORIZONTAL_ALIGNMENT_CENTER)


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
	elif _selected >= 28:
		title = "Shortcut %d" % ((_selected - 27) % 10)
		description = "Drag an item here or point at one and press its shortcut number."
	elif _selected >= 24:
		title = ARMOR[_selected - 24]
		description = "Equip matching armor here."
		_icon(_selected - 18, Rect2(944, 189, 116, 116), 0.4)
	else:
		_diamond(center, 12, RULE)
	_text(category.to_upper(), 853, 371, 298, 14, MINT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(title, 853, 406, 298, 26, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	draw_multiline_string(ThemeDB.fallback_font, Vector2(850, 436), description, HORIZONTAL_ALIGNMENT_CENTER, 304, 16, 4, SILVER)


func _panel() -> void:
	_box(Rect2(88, 38, 1104, 540), INK, RULE, 18)
	_box(Rect2(830, 115, 344, 397), Color("243e402e"), RULE, 12)
	_diamond(Vector2(137, 82), 15, GOLD)
	_diamond(Vector2(137, 82), 9, INK)
	_diamond(Vector2(137, 82), 4, GOLD)
	_text("Inventory", 168, 94, 400, 34, PAPER)
	_text("I  /  Esc     Close", 930, 89, 222, 16, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(125, 112), Vector2(800, 112), RULE)
	_text("ARMOR", 125, 148, 140, 16, GOLD)
	_text("BACKPACK", 304, 148, 150, 16, GOLD)
	var used := 0
	for i in 24:
		if not _slots[i].is_empty():
			used += 1
	_text("%d / 24" % used, 680, 148, 113, 16, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 4:
		_text(ARMOR[i], 212, 210 + i * 83, 82, 16, SILVER)
	_details()
	draw_line(Vector2(125, 520), Vector2(1155, 520), RULE)
	var hint := "Arrows   Navigate        Enter / Right click   Use or equip        Drag   Move        1–0   Assign        Del   Clear shortcut"
	_text(hint if _message.is_empty() else _message, 116, 556, 1048, 16, SILVER if _message.is_empty() else GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_text("QUICK ACCESS", 485, 611, 310, 15, PAPER, HORIZONTAL_ALIGNMENT_CENTER)


func _draw() -> void:
	if _slots.size() != 38:
		return
	if _opened:
		draw_rect(Rect2(Vector2.ZERO, size), Color("020e16ac"))
	draw_set_transform(_offset(), 0, Vector2.ONE * _scale_factor())
	if _opened:
		_panel()
	for i in range(0 if _opened else 28, 38):
		_slot(i)
	if _dragging:
		_icon(ICONS.find(_slots[_source].id), Rect2(_cursor - Vector2(29, 29), Vector2(58, 58)))
	elif not _opened and not _message.is_empty():
		var top := _slot_rect(28).position.y - 52
		_box(Rect2(430, top, 420, 34), INK, RULE)
		_text(_message, 435, top + 23, 410, 16, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
