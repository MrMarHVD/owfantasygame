extends "res://scripts/ui/components/item_slots.gd"
## One page per chakra. The controller provides tier access and owns all
## mutations. The pack, armour and book share navigation and the shortcut belt.
signal bind_requested(id: String, index: int)
signal clear_requested(index: int)
signal close_requested()
signal inventory_requested(tab: int)

const ACCENTS := [
	Color("ff9386"), Color("ffb179"), Color("f8da86"), Color("8ddbb2"),
	Color("81d8ea"), Color("a6b5ff"),
]
const ROW_HEIGHT := 43
const DETAIL_X := 957.0

var _pages: Array = []
var _slots: Array = []
var _message := ""
var _page := 0
var _selected := ""
var _hover := Rect2()
var _first := [0, 0, 0]
var _rows_per_tier := 4
var _status_font: SystemFont


func _ready() -> void:
	_status_font = _font(true).duplicate()
	_status_font.font_italic = true


func render(pages: Array, slots: Array, message: String) -> void:
	_pages = pages
	_slots = slots
	_message = message
	if not pages.is_empty() and _selection().is_empty():
		open_page(_page)
	queue_redraw()


func open_page(index: int) -> void:
	_page = index
	_selected = ""
	_first.fill(0)
	_hover = Rect2()
	if not _pages.is_empty():
		_page = posmod(index, _pages.size())
		# Share four rows between populated tiers. Page longer lists on navigation.
		var populated := 0
		for tier in _pages[_page].tiers:
			if not tier.spells.is_empty():
				populated += 1
				if _selected.is_empty():
					_selected = tier.spells[0].id
		_rows_per_tier = floori(4.0 / maxi(populated, 1))
	queue_redraw()


func selected_spell() -> String:
	return _selected


func _selection() -> Dictionary:
	for tier in _pages[_page].tiers:
		for spell in tier.spells:
			if spell.id == _selected:
				return spell
	return {}


func _select(tier: int, entry: int) -> void:
	_selected = _pages[_page].tiers[tier].spells[entry].id
	_first[tier] = entry - entry % _rows_per_tier
	queue_redraw()


func navigate(direction: Vector2i) -> void:
	if _pages.is_empty():
		return
	if direction.x:
		open_page(_page + direction.x)
		return
	var entries: Array[Vector2i] = []
	var current := 0
	var tiers: Array = _pages[_page].tiers
	for i in tiers.size():
		for j in tiers[i].spells.size():
			if tiers[i].spells[j].id == _selected:
				current = entries.size()
			entries.append(Vector2i(i, j))
	if not entries.is_empty():
		var next := entries[posmod(current + direction.y, entries.size())]
		_select(next.x, next.y)


func assign(index: int) -> void:
	if index >= BAR and index < SLOTS and _selected != "" and _selection().get("available", false):
		bind_requested.emit(_selected, index)


func _tab_rect(index: int) -> Rect2:
	return Rect2(52 + index * 70, 157, 66, 77)


func _rows(tier: int) -> int:
	return mini(_rows_per_tier, _pages[_page].tiers[tier].spells.size() - _first[tier])


func _tier_y(index: int) -> float:
	var y := 264.0
	for i in index:
		var rows := _rows(i)
		y += 52 if rows == 0 else 59 + rows * ROW_HEIGHT
	return y


func _spell_rect(tier: int, entry: int) -> Rect2:
	var row: int = entry - _first[tier]
	if row < 0 or row >= _rows(tier):
		return Rect2()
	return Rect2(20, _tier_y(tier) + 18 + row * ROW_HEIGHT, 432, ROW_HEIGHT)


func _slot_rect(index: int) -> Rect2:
	return _belt_rect(index)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse or _pages.is_empty():
		return
	var point: Vector2 = (event.position - _offset()) / _scale_factor()
	var button := MOUSE_BUTTON_NONE
	if event is InputEventMouseButton and event.pressed:
		button = event.button_index
		if button == MOUSE_BUTTON_WHEEL_UP or button == MOUSE_BUTTON_WHEEL_DOWN:
			navigate(Vector2i.UP if button == MOUSE_BUTTON_WHEEL_UP else Vector2i.DOWN)
			return
	var hovered := _hit(point, button)
	if _hover != hovered:
		_hover = hovered
		queue_redraw()


func _hit(point: Vector2, button: MouseButton) -> Rect2:
	var choose := button == MOUSE_BUTTON_LEFT
	if INVENTORY_CLOSE_RECT.has_point(point):
		if choose:
			close_requested.emit()
		return INVENTORY_CLOSE_RECT
	for tab in 2:
		var rect := _inventory_tab_rect(tab)
		if rect.has_point(point):
			if choose:
				inventory_requested.emit(tab)
			return rect
	for i in _pages.size():
		var rect := _tab_rect(i)
		if rect.has_point(point):
			if choose:
				open_page(i)
			return rect
	var tiers: Array = _pages[_page].tiers
	for i in tiers.size():
		for j in range(_first[i], _first[i] + _rows(i)):
			var rect := _spell_rect(i, j)
			if rect.has_point(point):
				if choose:
					_select(i, j)
				return rect
	for i in range(BAR, _slots.size()):
		var rect := _slot_rect(i)
		if rect.has_point(point):
			if choose:
				assign(i)
			elif button == MOUSE_BUTTON_RIGHT and _slots[i].has("hand"):
				clear_requested.emit(i)
			return rect
	return Rect2()


func _draw() -> void:
	if _pages.is_empty() or _slots.size() != SLOTS:
		return
	_begin_layout(true)
	_menu_background()
	_heading("Inventory")
	_inventory_close(_hover == INVENTORY_CLOSE_RECT)
	var hover_tab := -1
	for i in 2:
		if _inventory_tab_rect(i) == _hover:
			hover_tab = i
	_inventory_tabs(_slots, 2, hover_tab)
	for i in _pages.size():
		_tab(i)
	var page: Dictionary = _pages[_page]
	for i in page.tiers.size():
		_tier(i, page.tiers[i])
	_details(page)
	var hover_slot := -1
	for i in range(BAR, SLOTS):
		if _slot_rect(i) == _hover:
			hover_slot = i
	_belt(_slots, hover_slot, -1)
	_key_hint("1 – 9, 0", "Assign shortcut", Vector2(67, 655))
	_key_hint("Del", "Clear shortcut", Vector2(1214, 655), HORIZONTAL_ALIGNMENT_RIGHT)
	if not _message.is_empty():
		_text(_message, 400, 602, 480, BODY, GOLD, HORIZONTAL_ALIGNMENT_CENTER)


## Each chakra gains a petal. Trace the two quadratic arcs of each petal
## from its root to the rim so the narrow brow petals stay distinct.
func _seal(center: Vector2, radius: float, index: int) -> void:
	var tint: Color = ACCENTS[index]
	var petals := index + 4
	var unit := radius / 23.0
	draw_arc(center, radius, 0, TAU, 64, Color(tint, 0.6), maxf(unit, 0.8), true)
	draw_circle(center, 3 * unit, tint, true, -1.0, true)
	for i in petals:
		var ray := Vector2.UP.rotated(i * TAU / petals) * unit
		var side := ray.orthogonal() * (32.0 / petals)
		var points := PackedVector2Array()
		for j in 17:
			var t := 1.0 - absf(j - 8) / 8.0
			var mid := ray * 10 + (side if j < 8 else -side)
			points.append(center + (ray * 4).lerp(mid, t).lerp(mid.lerp(ray * 23, t), t))
		draw_polyline(points, tint, 1.55 * unit, true)


func _tab(index: int) -> void:
	var rect := _tab_rect(index)
	var center := Vector2(rect.get_center().x, 181)
	var selected := _page == index
	var tint: Color = ACCENTS[index]
	if selected or rect == _hover:
		_glyph("glow", Rect2(center - Vector2(30, 30), Vector2(60, 60)), Color(tint, 0.48 if selected else 0.26))
	_seal(center, 14.8 if selected else 13.1, index)
	var color := GOLD if selected else (tint if rect == _hover else SILVER)
	_text(_pages[index].name, rect.position.x, 216, rect.size.x, 14, color, HORIZONTAL_ALIGNMENT_CENTER)
	if selected:
		_diamond(Vector2(center.x, 226), 3.2, GOLD)


func _tier(index: int, tier: Dictionary) -> void:
	var y := _tier_y(index)
	var empty: bool = tier.spells.is_empty()
	_caps(tier.label, 67, y + 5, 64, 13, SILVER if empty else GOLD)
	var start := 124.0 + index * 5
	var end := 438.0
	if empty:
		var status: String = tier.status
		end -= _status_font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 26
		if status != "Unlocked":
			_glyph("lock", Rect2(end, y - 7, 14, 14), SILVER)
		_line_text(_status_font, status, end + 24, y + 6, 416 - end, 17, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	elif tier.spells.size() > _rows_per_tier:
		var range_text := "%d–%d / %d" % [_first[index] + 1, _first[index] + _rows(index), tier.spells.size()]
		end -= 80
		_text(range_text, end, y + 5, 80, CAPTION, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	_shade(Rect2(start, y, end - start, 1), Color(GOLD, 0.33))
	for j in range(_first[index], _first[index] + _rows(index)):
		_spell_row(_spell_rect(index, j), tier.spells[j])


func _spell_row(rect: Rect2, spell: Dictionary) -> void:
	var y := rect.get_center().y
	var chosen: bool = _selected == spell.id
	var color := VIOLET if spell.available else SILVER
	if chosen:
		_highlight(Rect2(rect.position, Vector2(478, ROW_HEIGHT)))
		color = GOLD
	elif rect == _hover:
		_shade(rect, Color(VIOLET, 0.16))
		color = PAPER
	_glyph(spell.id if spell.available else "lock", Rect2(67, y - 12, 24, 24), color)
	_serif(spell.name, 105, y + 6, 178, 19, color, HORIZONTAL_ALIGNMENT_LEFT, chosen)
	for slot in range(BAR, SLOTS):
		var item: Dictionary = _slots[slot]
		if item.get("id") != spell.id:
			continue
		# A number key uses the default hand until the spell is equipped.
		var hand := "Left hand" if item.default_left else "Right hand"
		match item.hand:
			"L": hand = "Left hand"
			"R": hand = "Right hand"
			"LR": hand = "Both hands"
		_caps(hand, 288, y + 4, 113, 11, color, HORIZONTAL_ALIGNMENT_RIGHT)
		_box(Rect2(416, y - 10.5, 22, 21), Color("071019b8"), Color(color, 0.7), 2)
		_text(str((slot - BAR + 1) % 10), 416, y + 4, 22, 12, color, HORIZONTAL_ALIGNMENT_CENTER)
		break


func _details(page: Dictionary) -> void:
	var spell := _selection()
	if spell.is_empty():
		_seal(Vector2(DETAIL_X, 235), 95, _page)
		_item_caption(page.category, page.name, "No spells in this chakra yet.")
		return
	_portrait(spell.id, Rect2(DETAIL_X - 230, 25, 460, 460))
	var description: String = spell.description if spell.available else spell.reason
	_item_caption("%s  ·  %s" % [page.name, spell.tier], spell.name, description)
	var stats := [
		"%d mana per pulse" % spell.mana if spell.id == "lightning_bolt" else "%d mana" % spell.mana,
		"%s s cast" % String.num(spell.cast_time, 2),
		"%s s cooldown" % String.num(spell.cooldown, 2),
	]
	var width := 52.0
	for stat in stats:
		width += _measure(stat, BODY)
	var x := DETAIL_X - width / 2
	for i in stats.size():
		if i:
			_diamond(Vector2(x + 13, 591), 2.5, GOLD)
			x += 26
		var span := _measure(stats[i], BODY)
		_text(stats[i], x, 596, span + 2, BODY, Color("efdebe"))
		x += span
