extends "res://scripts/ui/components/surface.gd"
## Shared sprite registry and slot renderer for the pack, armor and belt.
const PACK := PlayerInventory.PACK
const BAR := PlayerInventory.BAR
const SLOTS := PlayerInventory.SLOTS
const COLUMNS := 6
const CELL := 192
const ATLAS_COLUMNS := 5
const ART := preload("res://assets/textures/inventory/items.svg")
const ICONS := ["longsword", "axe", "apple", "tonic", "hide", "wood", "helm", "cuirass", "greaves", "boots", "flower", "oatcake", "bandage",
	"fireball", "ice_storm", "brace", "mend", "spark_lance", "rally", "hush", "second_sight",
	"spawn_knight", "spawn_skeleton", "knight_helm", "knight_cuirass", "knight_greaves", "knight_boots",
	"rust_helm", "rust_cuirass", "rust_greaves", "rust_boots",
	"spawn_mage", "mage_hood", "mage_robes", "mage_skirt", "mage_boots",
	"shortsword", "battleaxe", "bow", "spawn_knight_archer", "spawn_skeleton_archer",
	"spawn_soldier", "soldier_helm", "soldier_cuirass", "soldier_greaves", "soldier_boots",
	"spawn_aptyne", "oreic_keys", "spawn_dragon"]
const ARMOR := ["Head", "Chest", "Legs", "Feet"]
const SPELL_INK := Color("261540")
const SPELL_RIM := Color("ae82ef")
const SPELL_LIGHT := Color("eedcff")


func _icon(index: int, rect: Rect2, alpha := 1.0) -> void:
	if index < 0:
		_text("?", rect.position.x, rect.get_center().y + 6, rect.size.x, 20, SILVER, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var cell := Rect2(index % ATLAS_COLUMNS * CELL, floori(float(index) / ATLAS_COLUMNS) * CELL, CELL, CELL)
	draw_texture_rect_region(ART, rect, cell, Color(1, 1, 1, alpha))


## Bevelled corners and an inscribed ring distinguish spells even without colour.
func _spell_frame(rect: Rect2, chosen: bool, active: bool) -> void:
	var centre := rect.get_center()
	var radius := rect.size.x * 0.5
	var cut := radius * 0.43
	var left := rect.position
	var right := rect.end
	var frame := PackedVector2Array([
		left + Vector2(cut, 0), Vector2(right.x - cut, left.y),
		Vector2(right.x, left.y + cut), right - Vector2(0, cut),
		right - Vector2(cut, 0), Vector2(left.x + cut, right.y),
		Vector2(left.x, right.y - cut), left + Vector2(0, cut)])
	var rim := GOLD if chosen else (SPELL_LIGHT if active else SPELL_RIM)
	draw_colored_polygon(frame, Color("542785") if active else SPELL_INK)
	frame.append(frame[0])
	draw_polyline(frame, Color("a354ea45"), 5, true)
	draw_polyline(frame, rim, 1.5, true)
	draw_circle(centre, radius * 0.85, Color("9449ef42"))
	draw_arc(centre, radius * 0.85, 0, TAU, 48, Color("d9aeff8c"), 1, true)
	for side in [Vector2.LEFT, Vector2.RIGHT]:
		var gem: Vector2 = centre + side * (radius - 2)
		_diamond(gem, 5, SPELL_INK)
		_diamond(gem, 3.5, GOLD)
		_diamond(gem, 1.6, SPELL_LIGHT if active else SPELL_RIM)


func _slot(rect: Rect2, i: int, item: Dictionary, chosen: bool, active: bool, dragging: bool) -> void:
	var hand: String = item.get("hand", "")
	var spell := i >= BAR and item.has("hand")
	active = active or (i >= BAR and hand != "")
	if chosen:
		_box(rect.grow(4), Color("e2be6d28"), GOLD, 10)
	if spell:
		_spell_frame(rect, chosen, active)
	else:
		var fill := EMPTY if item.is_empty() else TILE
		if active:
			fill = ACTIVE
		_box(rect, FOCUS if chosen else fill, GOLD if chosen else (MINT if active else RULE))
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
		var key_fill := SPELL_INK if spell else INK
		_box(Rect2(pos, Vector2(20, 20)), MINT if active else key_fill, SPELL_RIM if spell else RULE, 5)
		_text(str((i - BAR + 1) % 10), pos.x, pos.y + 15, 20, CAPTION, INK if active else PAPER, HORIZONTAL_ALIGNMENT_CENTER)
