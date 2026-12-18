extends "res://scripts/ui/components/item_slots.gd"
## Creative inspector. Each fighter keeps its own equipment and backpack.

signal close_requested

const REACH := 30.0
const WIDTH := 330
const HEIGHT := 484
const TITLES := {"knight": "Knight", "rust": "Skeleton warrior", "mage": "Skeletal mage", "soldier": "Soldier"}

var _fighter: CharacterBody3D
var _title := ""
var _weapon := ""
var _bag: PlayerInventory
var _pieces: Array[String] = []
var _selected := 0
var _message := ""


func _ready() -> void:
	hidden.connect(_release)


## Stop at the first body, including intervening trees, terrain and wildlife.
func inspect(player: CharacterBody3D) -> bool:
	_release()
	if not player.creative_mode:
		return false
	var camera := player.get_viewport().get_camera_3d()
	if not camera:
		return false
	var center := camera.get_viewport().get_visible_rect().get_center()
	var origin := camera.project_ray_origin(center)
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(center) * REACH,
			1 | 2 | 8 | 16)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	var fighter := hit.get("collider") as CharacterBody3D
	if not fighter or fighter.is_queued_for_deletion() or not fighter.is_in_group(&"faction_fighters"):
		return false
	if not fighter.has_meta("inventory"):
		return false
	var bag := fighter.get_meta("inventory") as PlayerInventory
	if not bag:
		return false

	# Include pieces already taken off on a previous visit, in their original slots.
	var armor_set := "knight" if fighter.faction == &"knight" else "rust"
	if fighter.get("is_mage"):
		armor_set = "mage"
	elif fighter.get("is_soldier"):
		armor_set = "soldier"
	_pieces.resize(BAR - PACK)
	for id: String in ItemCatalog.ITEMS:
		var item: Dictionary = ItemCatalog.ITEMS[id]
		if item.get("armor_set") == armor_set and bag.quantity(id):
			_pieces[item.slot - PACK] = id
	if "" in _pieces:
		_pieces.clear()
		return false

	_title = TITLES[armor_set]
	_weapon = "fireball" if armor_set == "mage" else fighter.weapon_kind
	if _weapon == "bow":
		_title = "Knight archer" if armor_set == "knight" else "Skeleton archer"
	_fighter = fighter
	_bag = bag
	_fighter.tree_exiting.connect(_fighter_left)
	_selected = 0
	_message = ""
	queue_redraw()
	return true


func _release() -> void:
	if is_instance_valid(_fighter):
		_fighter.tree_exiting.disconnect(_fighter_left)
	_fighter = null
	_bag = null
	_pieces.clear()


func _fighter_left() -> void:
	_release()
	if visible and is_inside_tree():
		close_requested.emit()


func navigate(direction: Vector2i) -> void:
	_select(clampi(_selected + direction.y, 0, ARMOR.size() - 1))


func _select(index: int) -> void:
	if _selected != index:
		_selected = index
		_message = ""
		queue_redraw()


func activate() -> void:
	if not is_instance_valid(_fighter) or _fighter.is_queued_for_deletion():
		return
	var slot := PACK + _selected
	if _bag.item(slot) != _pieces[_selected]:
		slot = -1
		for i in PACK:
			if _bag.item(i) == _pieces[_selected]:
				slot = i
				break
	_message = "" if _bag.toggle_armour(slot) else "Cannot change this piece"
	queue_redraw()


func _panel_rect() -> Rect2:
	var view := size / _scale_factor()
	return Rect2(view.x - MARGIN - WIDTH, (view.y - HEIGHT) * 0.5, WIDTH, HEIGHT)


func _row(index: int) -> Rect2:
	return Rect2(_panel_rect().position + Vector2(16, 128 + 78 * index), Vector2(WIDTH - 32, 70))


func _close_button() -> Rect2:
	return Rect2(_panel_rect().position + Vector2(WIDTH - 58, 21), Vector2(40, 40))


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var point: Vector2 = event.position / _scale_factor()
	var click := false
	if event is InputEventMouseButton:
		click = event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if _close_button().has_point(point):
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		if click:
			close_requested.emit()
		return
	for i in _pieces.size():
		if _row(i).has_point(point):
			mouse_default_cursor_shape = CURSOR_POINTING_HAND
			_select(i)
			if click:
				activate()
			return
	mouse_default_cursor_shape = CURSOR_ARROW


func _draw() -> void:
	if not _bag:
		return
	_begin_layout()
	var card := _panel_rect()
	var x := card.position.x + 20
	var y := card.position.y
	_box(card, INK, RULE, 16)
	_crest(Vector2(x + 7, y + 23), 7)
	var caption := "OREUM  ·  EQUIPMENT" if _fighter.faction == &"skeleton" else "EQUIPMENT"
	_text(caption, x + 23, y + 28, 195, CAPTION, GOLD)
	_text(_title, x, y + 63, 250, 25, PAPER)
	_icon(ICONS.find(_weapon), Rect2(x, y + 75, 36, 36))
	_text(ItemCatalog.ITEMS[_weapon].name, x + 44, y + 99, WIDTH - 84, BODY, MINT)
	_banner(_close_button(), "×", PAPER, 24)
	for i in _pieces.size():
		_draw_piece(i)
	var hint := "↑ ↓   Select      Enter   Toggle      T   Close"
	_text(hint if _message.is_empty() else _message, card.position.x, card.end.y - 21, WIDTH,
			CAPTION, SILVER if _message.is_empty() else HEALTH, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_piece(index: int) -> void:
	var row := _row(index)
	var center := row.get_center()
	var id := _pieces[index]
	var worn := _bag.item(PACK + index) == id
	var focused := _selected == index
	_box(row, FOCUS if focused else TILE, GOLD if focused else RULE)
	_icon(ICONS.find(id), Rect2(row.position + Vector2(8, 7), Vector2(56, 56)), 1.0 if worn else 0.55)
	var x := row.position.x + 73
	_text(ItemCatalog.ITEMS[id].name, x, center.y - 3, 165, BODY, PAPER)
	_text("Equipped" if worn else "In pack", x, center.y + 18, 165, CAPTION, MINT if worn else SILVER)
	var switch := Vector2(row.end.x - 32, center.y)
	_box(Rect2(switch - Vector2(19, 11), Vector2(38, 22)), ACTIVE if worn else EMPTY, MINT if worn else RULE, 11)
	draw_circle(switch + Vector2(8 if worn else -8, 0), 7, MINT if worn else SILVER, true, -1, true)
