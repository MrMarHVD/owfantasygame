extends "res://scripts/ui/components/item_slots.gd"
## One page per chakra. The controller provides tier access and owns all
## mutations. Keep both sides of the book and its belt on the inventory grid.
signal bind_requested(id: String, index: int)
signal clear_requested(index: int)
signal close_requested()
signal inventory_requested()

const INVENTORY_RECT := Rect2(840, 58, 150, 38)
const CLOSE_RECT := Rect2(1002, 58, 154, 38)
const ACCENTS := [
	Color("ff9386"), Color("ffb179"), Color("f8da86"), Color("8ddbb2"),
	Color("81d8ea"), Color("a6b5ff"),
]
const PER_ROW := 3

var _pages: Array = []
var _slots: Array = []
var _message := ""
var _page := 0
var _selected := ""
var _hover := Rect2()
var _first := [0, 0, 0]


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
		for tier in _pages[_page].tiers:
			if not tier.spells.is_empty():
				_selected = tier.spells[0].id
				break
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
	_first[tier] = entry - entry % PER_ROW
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
	return Rect2(125 + index * 173, 112, 165, 46)


func _spell_rect(tier: int, entry: int) -> Rect2:
	var column: int = entry - _first[tier]
	var columns := clampi(_pages[_page].tiers[tier].spells.size() - _first[tier], 1, PER_ROW)
	if column < 0 or column >= columns:
		return Rect2()
	var pitch := 630.0 / columns
	return Rect2(125 + column * pitch, 208 + tier * 108, pitch - 10.0, 64)


func _slot_rect(index: int) -> Rect2:
	return Rect2(284 + (index - BAR) * 72, 632, 64, 64)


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
	for rect in [INVENTORY_RECT, CLOSE_RECT]:
		if rect.has_point(point):
			if choose:
				if rect == INVENTORY_RECT:
					inventory_requested.emit()
				else:
					close_requested.emit()
			return rect
	for i in _pages.size():
		var rect := _tab_rect(i)
		if rect.has_point(point):
			if choose:
				open_page(i)
			return rect
	var tiers: Array = _pages[_page].tiers
	for i in tiers.size():
		for j in range(_first[i], mini(_first[i] + PER_ROW, tiers[i].spells.size())):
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
	draw_rect(Rect2(Vector2.ZERO, size), Color("020e16ac"))
	_begin_layout(true)
	_box(Rect2(88, 38, 1104, 540), INK, RULE, 18)
	_crest(Vector2(137, 79), 15, SPELL_RIM)
	_text("Spellbook", 168, 91, 400, 34, PAPER)
	_button(INVENTORY_RECT, "I    Inventory")
	_button(CLOSE_RECT, "B / Esc    Close")
	for i in _pages.size():
		_tab(i)
	var page: Dictionary = _pages[_page]
	for i in page.tiers.size():
		_tier(i, page.tiers[i])
	draw_line(Vector2(765, 194), Vector2(765, 486), RULE)
	for y in [182, 498]:
		_crest(Vector2(765, y), 5)
	_details(page)
	draw_line(Vector2(125, 520), Vector2(1155, 520), RULE)
	var hint := "← →   Chakra       ↑ ↓   Spell       Click slot or 1–0   Assign       Right click slot or Del   Unequip spell"
	_text(hint if _message.is_empty() else _message, 115, 556, 1050, BODY, SILVER if _message.is_empty() else GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_text("QUICK ACCESS", 485, 611, 310, 15, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(BAR, SLOTS):
		var rect := _slot_rect(i)
		_slot(rect, i, _slots[i], rect == _hover, false, false)


func _button(rect: Rect2, label: String) -> void:
	_box(rect, TILE, GOLD if rect == _hover else RULE)
	_text(label, rect.position.x, rect.position.y + 25, rect.size.x, BODY, PAPER, HORIZONTAL_ALIGNMENT_CENTER)


## Use the page's colour and a distinct number of petals at both scales.
func _seal(center: Vector2, radius: float, index: int) -> void:
	var tint: Color = ACCENTS[index]
	var petals := index + 4
	draw_arc(center, radius, 0, TAU, 64, Color(tint, 0.45), 1, true)
	for i in petals:
		var spoke := Vector2.UP.rotated(i * TAU / petals) * radius
		var base := center + spoke * 0.42
		var side := spoke.orthogonal() * (1.3 / petals)
		draw_polyline(PackedVector2Array([
			center + spoke * 0.16, base - side, center + spoke, base + side, center + spoke * 0.16,
		]), tint, 1.3, true)
	_diamond(center, radius * 0.14, PAPER)


func _tab(index: int) -> void:
	var rect := _tab_rect(index)
	var tint: Color = ACCENTS[index]
	var selected := _page == index
	var outline := tint if selected or rect == _hover else RULE
	_box(rect, Color(tint, 0.14) if selected else TILE, outline)
	_seal(rect.position + Vector2(34, 23), 15, index)
	_text(_pages[index].name, rect.position.x + 61, 141, 96, 18, PAPER if selected else SILVER)
	if selected:
		_diamond(Vector2(rect.get_center().x, rect.end.y), 5, tint)


func _tier(index: int, tier: Dictionary) -> void:
	var row := _spell_rect(index, _first[index])
	var y := row.position.y - 10
	_text(tier.label.to_upper(), 125, y, 128, CAPTION, GOLD)
	var status: String = tier.status
	if tier.spells.size() > PER_ROW:
		status += "   ·   %d / %d" % [1 + int(_first[index] / PER_ROW), ceili(float(tier.spells.size()) / PER_ROW)]
	_text(status, 253, y, 492, CAPTION, SILVER, HORIZONTAL_ALIGNMENT_RIGHT)
	if tier.spells.is_empty():
		_box(row, EMPTY, RULE)
		_crest(row.position + Vector2(32, 32), 8, RULE)
		_text("No spells", 185, y + 48, 200, BODY, SILVER)
		return
	for j in range(_first[index], mini(_first[index] + PER_ROW, tier.spells.size())):
		_card(_spell_rect(index, j), tier.spells[j])


func _card(rect: Rect2, spell: Dictionary) -> void:
	var chosen: bool = _selected == spell.id
	_box(rect, Color("382855") if chosen else TILE, SPELL_RIM if chosen else (GOLD if rect == _hover else RULE))
	_icon(ICONS.find(spell.id), Rect2(rect.position + Vector2(6, 6), Vector2(52, 52)))
	var detail := "%d mana" % spell.mana if spell.available else "Locked"
	var binding := ""
	for slot in range(BAR, SLOTS):
		if _slots[slot].get("id") == spell.id:
			binding = "Slot %d" % ((slot - BAR + 1) % 10)
			break
	var width := rect.size.x - 68
	if rect.size.x >= 300:
		width -= 112
		var marker := rect.end - Vector2(102, 32)
		_crest(marker, 6, SPELL_RIM if binding.is_empty() else GOLD)
		_text("Unbound" if binding.is_empty() else binding, marker.x + 14, marker.y + 5, 82, CAPTION, SILVER)
	elif not binding.is_empty():
		detail += "  ·  " + binding
	_text(spell.name, rect.position.x + 62, rect.position.y + 28, width, 17, PAPER)
	_text(detail, rect.position.x + 62, rect.position.y + 49, width, CAPTION, SPELL_LIGHT if chosen else SILVER)


func _details(page: Dictionary) -> void:
	var spell := _selection()
	var tint: Color = ACCENTS[_page]
	var center := Vector2(970, 287)
	_text(page.category.to_upper(), 785, 188, 370, CAPTION, tint, HORIZONTAL_ALIGNMENT_CENTER)
	for radius in [79, 86]:
		draw_arc(center, radius, 0, TAU, 96, Color(tint, 0.38), 1, true)
	for side: int in [-1, 1]:
		var ray := Vector2.RIGHT * side
		draw_line(center + ray * 93, center + ray * 151, RULE)
		_crest(center + ray * 151, 4, tint)
	for i in 12:
		var ray := Vector2.UP.rotated(i * TAU / 12)
		_diamond(center + ray * 86, 5 if i % 3 == 0 else 2, GOLD)
	if spell.is_empty():
		_seal(center, 56, _page)
	else:
		_icon(ICONS.find(spell.id), Rect2(center - Vector2(68, 68), Vector2(136, 136)))
	var title: String = page.name if spell.is_empty() else spell.name
	_text(title, 785, 404, 370, 26, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	var body := "No spells in this chakra yet."
	if not spell.is_empty():
		body = spell.description
		if not spell.available:
			body = spell.reason
	draw_multiline_string(ThemeDB.fallback_font, Vector2(785, 434), body, HORIZONTAL_ALIGNMENT_CENTER, 370, BODY, 4, SILVER)
