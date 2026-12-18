extends "res://scripts/ui/components/surface.gd"
## Shared sprite registry and slot renderer for the pack, armor and belt.
const PACK := PlayerInventory.PACK
const BAR := PlayerInventory.BAR
const SLOTS := PlayerInventory.SLOTS
const COLUMNS := 6
const CELL := 192
const ATLAS_COLUMNS := 5
const ART := preload("res://assets/textures/inventory/items.svg")
const ICONS := ["longsword", "axe", "apple", "tonic", "hide", "wood", "helm", "cuirass", "greaves", "boots", "flower", "oatcake", "bandage", "fireball", "ice_storm"]
const ARMOR := ["Head", "Chest", "Legs", "Feet"]


func _icon(index: int, rect: Rect2, alpha := 1.0) -> void:
	if index < 0:
		_text("?", rect.position.x, rect.get_center().y + 6, rect.size.x, 20, SILVER, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var cell := Rect2(index % ATLAS_COLUMNS * CELL, floori(float(index) / ATLAS_COLUMNS) * CELL, CELL, CELL)
	draw_texture_rect_region(ART, rect, cell, Color(1, 1, 1, alpha))


func _slot(rect: Rect2, i: int, item: Dictionary, chosen: bool, active: bool, dragging: bool) -> void:
	var hand: String = item.get("hand", "")
	active = active or (i >= BAR and hand != "")
	var fill := EMPTY if item.is_empty() else TILE
	if active:
		fill = ACTIVE
	if chosen:
		fill = FOCUS
		_box(rect.grow(4), Color("e2be6d28"), GOLD, 10)
	_box(rect, fill, GOLD if chosen else (MINT if active else RULE))
	if item.is_empty():
		if i >= PACK and i < BAR:
			_icon(ICONS.find("helm") + i - PACK, rect.grow(-12), 0.38)
		else:
			_diamond(rect.get_center(), 2.5, RULE)
	else:
		_icon(ICONS.find(item.id), rect.grow(-rect.size.x * 0.1), 0.35 if dragging else 1.0)
		if hand != "":
			var width := 28 if hand == "LR" else 19
			_box(Rect2(rect.end - Vector2(width, 19), Vector2(width, 19)), MINT, INK, 5)
			_text(hand, rect.end.x - width, rect.end.y - 5, width, CAPTION, INK, HORIZONTAL_ALIGNMENT_CENTER)
		elif item.count > 1:
			_box(Rect2(rect.end - Vector2(29, 19), Vector2(29, 19)), INK)
			_text(str(item.count), rect.end.x - 29, rect.end.y - 5, 25, CAPTION, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
		if hand == "" and (item.equipped or active):
			_diamond(Vector2(rect.end.x - 8, rect.position.y + 8), 5, MINT)
	if i >= BAR:
		var pos := rect.position - Vector2(3, 5)
		_box(Rect2(pos, Vector2(20, 20)), MINT if active else INK, RULE, 5)
		_text(str((i - BAR + 1) % 10), pos.x, pos.y + 15, 20, CAPTION, INK if active else PAPER, HORIZONTAL_ALIGNMENT_CENTER)
