extends "res://scripts/ui/components/surface.gd"
## Item art, inspection captions and shortcut belt shared by the menus and HUD.
const PACK := PlayerInventory.PACK
const BAR := PlayerInventory.BAR
const SLOTS := PlayerInventory.SLOTS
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
	"spawn_aptyne", "oreic_keys", "spawn_dragon", "spawn_villager", "villager_tunic", "", "lightning_bolt",
	"spawn_ocopton", "spawn_tiamat", "explosion"]
const ARMOR := ["Head", "Chest", "Legs", "Feet"]
const GLYPH_CELL := 80
const GLYPH_COLUMNS := 7
const GLYPH_ART := preload("res://assets/textures/inventory/glyphs.svg")
const GLYPHS := [
	"longsword", "shortsword", "battleaxe", "bow", "axe", "apple", "tonic",
	"oatcake", "bandage", "hide", "wood", "flower", "fireball", "ice_storm",
	"spawn_knight", "spawn_skeleton", "spawn_mage", "spawn_knight_archer", "spawn_skeleton_archer", "spawn_soldier", "spawn_aptyne",
	"spawn_dragon", "helm", "cuirass", "greaves", "boots", "spark_lance", "brace",
	"mend", "rally", "hush", "second_sight", "oreic_keys", "lock", "glow",
	"spawn_villager", "villager_tunic", "", "lightning_bolt", "spawn_ocopton", "spawn_tiamat", "explosion",
]
const PORTRAIT_CAPACITY := 12
const INVENTORY_CLOSE_RECT := Rect2(1124, 40, 98, 36)
const INVENTORY_TABS := [Rect2(67, 100, 93, 33), Rect2(201, 100, 105, 33), Rect2(346, 100, 107, 33)]
const BELT_PITCH := 86.0 / 1.5
const BELT_SIZE := Vector2(BELT_PITCH - 8, 57)

static var _portraits: Dictionary[String, Texture2D] = {}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _icon(index: int, rect: Rect2, alpha := 1.0) -> void:
	if index < 0:
		_text("?", rect.position.x, rect.get_center().y + 6, rect.size.x, 20, SILVER, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var cell := Rect2(index % ATLAS_COLUMNS * CELL, floori(float(index) / ATLAS_COLUMNS) * CELL, CELL, CELL)
	draw_texture_rect_region(ART, rect, cell, Color(1, 1, 1, alpha))


## Armour sets share a shape per body part. Their portraits show the actual pieces.
func _glyph(id: String, rect: Rect2, color := PAPER) -> void:
	var index := GLYPHS.find(id)
	if index < 0:
		var slot: int = ItemCatalog.ITEMS.get(id, {}).get("slot", -1)
		if slot < PACK:
			_icon(ICONS.find(id), rect, color.a)
			return
		index = GLYPHS.find("helm") + slot - PACK
	var source := Rect2(index % GLYPH_COLUMNS * GLYPH_CELL, floori(float(index) / GLYPH_COLUMNS) * GLYPH_CELL, GLYPH_CELL, GLYPH_CELL)
	draw_texture_rect_region(GLYPH_ART, rect, source, color)


## Keep recently inspected gear and the visible armour pieces in memory.
func _portrait(id: String, rect: Rect2) -> void:
	var portrait: Texture2D
	if _portraits.has(id):
		portrait = _portraits[id]
		_portraits.erase(id)
	else:
		var path := "res://assets/textures/cinematic/%s.png" % id
		portrait = load(path) if ResourceLoader.exists(path) else null
		if _portraits.size() >= PORTRAIT_CAPACITY:
			_portraits.erase(_portraits.keys()[0])
	_portraits[id] = portrait
	var dimensions := portrait.get_size() if portrait else Vector2.ONE * CELL
	var fit := rect.size / dimensions
	var scaled := dimensions * minf(fit.x, fit.y)
	var target := Rect2(rect.get_center() - scaled * 0.5, scaled)
	if rect.size.y > 160:
		_glyph("glow", Rect2(rect.get_center() - Vector2(270, 270), Vector2(540, 540)), Color("77939c38"))
	if portrait:
		draw_texture_rect(portrait, target, false)
	else:
		_icon(ICONS.find(id), target)


## Split at the space that gives the closest line lengths.
func _description_lines(description: String) -> PackedStringArray:
	if description.contains("\n") or _measure(description, 17) <= 380:
		return description.split("\n")
	var split := -1
	var difference := INF
	for i in description.length():
		if description[i] == " ":
			var delta := absf(_measure(description.left(i), 17) - _measure(description.substr(i + 1), 17))
			if delta < difference:
				difference = delta
				split = i
	if split < 0:
		return PackedStringArray([description])
	return PackedStringArray([description.left(split), description.substr(split + 1)])


func _item_caption(category: String, title: String, description: String) -> void:
	const CENTER := 957.0
	var gap := (_measure(category.to_upper(), 13) + category.length() * 2) * 0.5 + 12
	_shade(Rect2(CENTER - gap - 60, 442, 60, 1), Color(GOLD, 0.55), false, true)
	_shade(Rect2(CENTER + gap, 442, 60, 1), Color(GOLD, 0.55))
	_caps(category, CENTER - 244, 446, 488, 13, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	var title_px := 49
	while title_px > 28 and _measure(title, title_px, true) > 488:
		title_px -= 1
	_serif(title, CENTER - 244, 499, 488, title_px, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	var lines := _description_lines(description)
	var body_px := 17
	for line in lines:
		while body_px > 13 and _measure(line, body_px) > 488:
			body_px -= 1
	for i in lines.size():
		_text(lines[i], CENTER - 244, 535 + 23 * i, 488, body_px, SILVER, HORIZONTAL_ALIGNMENT_CENTER)


func _inventory_close(hover := false) -> void:
	_key_hint("Esc", "Close", Vector2(1214, 58), HORIZONTAL_ALIGNMENT_RIGHT, GOLD if hover else PAPER)


func _inventory_tab_rect(tab: int) -> Rect2:
	return INVENTORY_TABS[tab]


func _item_tab(rect: Rect2, label: String, count: String, active: bool, hover: bool, color := SILVER) -> void:
	if active or hover:
		color = GOLD
		_shade(Rect2(rect.position.x, rect.end.y - 12, rect.size.x, 12), Color(GOLD, 0.14), true, true)
		draw_line(Vector2(rect.position.x, rect.end.y), rect.end, Color(GOLD, 1 if active else 0.5), 1.5)
	var gap := _measure(count, 14, true) + 6 if count else 20.0
	_caps(label, rect.position.x, 119, rect.size.x - gap, 13, color)
	if count:
		_serif(count, rect.position.x, 120, rect.size.x, 14, color, HORIZONTAL_ALIGNMENT_RIGHT)


func _inventory_tabs(slots: Array, active_tab: int, hover_tab := -1) -> void:
	var counts := [0, 0]
	for i in mini(BAR, slots.size()):
		if not slots[i].is_empty():
			counts[0 if i < PACK else 1] += 1
	draw_line(Vector2(67, 133), Vector2(453, 133), RULE, 1)
	for tab in INVENTORY_TABS.size():
		var count := ""
		if tab < 2:
			count = "%d / %d" % [counts[tab], PACK if tab == 0 else BAR - PACK]
		var color := VIOLET if tab == 2 else Color("ccc8ba")
		_item_tab(_inventory_tab_rect(tab), ["Pack", "Armour", "Spellbook"][tab], count,
				tab == active_tab, tab == hover_tab, color)
	_box(Rect2(438, 107, 15, 16), Color.TRANSPARENT, Color(VIOLET, 0.6), 2)
	_text("B", 438, 119, 15, 11, VIOLET, HORIZONTAL_ALIGNMENT_CENTER)


## The model and pointer hit tests use absolute indices, starting at BAR.
func _belt_rect(index: int, inset := 0.0) -> Rect2:
	var center := BASE.x / 2.0 + (index - BAR - (SLOTS - BAR - 1) * 0.5) * BELT_PITCH
	return Rect2(Vector2(center - BELT_SIZE.x * 0.5, 627 - inset), BELT_SIZE)


func _belt(slots: Array, selected: int, active: int, inset := 0.0, dragging := -1) -> void:
	for index in range(BAR, mini(slots.size(), SLOTS)):
		_slot(_belt_rect(index, inset), index, slots[index], index == selected, index == active, index == dragging)


func _slot(rect: Rect2, index: int, item: Dictionary, chosen: bool, active: bool, dragging: bool) -> void:
	var spell := item.has("hand")
	var equipped: bool = active or item.get("equipped", false)
	var color := VIOLET if spell else Color("eadab8")
	if item.is_empty():
		color = Color("ccc7b997")
	elif equipped and not spell:
		color = GOLD
	var center := Vector2(rect.get_center().x, rect.position.y + 14)
	if chosen:
		_shade(Rect2(rect.position, Vector2(rect.size.x, 34)), Color(GOLD, 0.26), true, true)
	if spell or equipped:
		var glow := Color(color, 0.32 if equipped else 0.18)
		_glyph("glow", Rect2(center - Vector2(27, 27), Vector2(54, 54)), glow)
	if item.is_empty():
		_diamond(center, 3, GOLD if chosen else color)
	else:
		var count: int = item.count
		var offset := maxf(0, _measure(str(count), 13, true) - 9) if count > 1 else 0.0
		var icon := Rect2(center - Vector2(14 + offset, 14), Vector2(28, 28))
		_glyph(item.id, icon, Color(color, 0.35) if dragging else color)
		if count > 1:
			_serif(str(count), rect.position.x, center.y + 13, rect.size.x, 13, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	var left := rect.position + Vector2(0, 34)
	var right := left + Vector2(rect.size.x, 0)
	draw_line(left, right, GOLD if chosen else Color(color, color.a * 0.7), 2 if chosen else 1)
	var hand: String = item.get("hand", "")
	if hand.contains("L"):
		_diamond(left, 2.5, VIOLET)
	if hand.contains("R"):
		_diamond(right, 2.5, VIOLET)
	var key := str((index - BAR + 1) % 10)
	_serif(key, rect.position.x, rect.end.y - 4, rect.size.x, 14, GOLD if chosen else Color("ded6c2"), HORIZONTAL_ALIGNMENT_CENTER)
