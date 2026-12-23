extends "res://scripts/ui/components/item_slots.gd"
## Creative inspector. Each fighter keeps its own equipment and backpack.

signal close_requested

const REACH := 30.0
const PORTRAIT := Rect2(747, 26, 420, 507)
const CLOSE := Rect2(1066, 39, 159, 38)
const ACTION := Rect2(1088, 636, 137, 38)
const WORN := Color("c5d5c7")
const TITLES := {"knight": "Knight", "rust": "Skeleton warrior", "mage": "Skeletal mage", "soldier": "Soldier"}

var _fighter: CharacterBody3D
var _title := ""
var _weapon := ""
var _bag: PlayerInventory
var _pieces: Array[String] = []
var _selected := 0
var _message := ""
var _preview: SubViewport
var _hover := Rect2()


func _ready() -> void:
	visibility_changed.connect(_visibility_changed)


func _visibility_changed() -> void:
	if not is_visible_in_tree():
		_release()
	elif _fighter:
		_show_preview()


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
	if fighter is Villager or not fighter.has_meta("inventory"):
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
	if is_visible_in_tree():
		_show_preview()
	queue_redraw()
	return true


func _release() -> void:
	if _preview:
		_bag.changed.disconnect(_refresh_preview)
		_preview.queue_free()
		_preview = null
	if is_instance_valid(_fighter):
		_fighter.tree_exiting.disconnect(_fighter_left)
	_hover = Rect2()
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


func _row(index: int) -> Rect2:
	return Rect2(25, 171 + 99 * index, 439, 82)


func _gui_input(event: InputEvent) -> void:
	if not _bag or not event is InputEventMouse:
		return
	var point: Vector2 = (event.position - _offset()) / _scale_factor()
	var click := false
	if event is InputEventMouseButton:
		click = event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	var hover := CLOSE if CLOSE.has_point(point) else (ACTION if ACTION.has_point(point) else Rect2())
	if hover != _hover:
		_hover = hover
		queue_redraw()
	if _hover != Rect2():
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		if click:
			if _hover == CLOSE:
				close_requested.emit()
			else:
				activate()
		return
	for i in _pieces.size():
		if _row(i).has_point(point):
			mouse_default_cursor_shape = CURSOR_POINTING_HAND
			_select(i)
			if click:
				activate()
			return
	mouse_default_cursor_shape = CURSOR_ARROW


func _equipped(index: int) -> bool:
	return _bag.item(PACK + index) == _pieces[index]


func _draw() -> void:
	if not _bag:
		return
	_begin_layout(true)
	_menu_background()
	_heading("Fighter inspection")
	var tint := GOLD if _hover == CLOSE else PAPER
	var width := _key_hint("Esc", "Close", Vector2(1214, 58), HORIZONTAL_ALIGNMENT_RIGHT, tint)
	_key_hint("T", "or", Vector2(1204 - width, 58), HORIZONTAL_ALIGNMENT_RIGHT, tint)

	var worn := 0
	for i in _pieces.size():
		if _equipped(i):
			worn += 1
		_draw_piece(i)
	_caps("Armour", 67, 119, 72, 13, GOLD)
	_serif("%d / %d" % [worn, _pieces.size()], 138, 120, 55, 15, GOLD)
	draw_line(Vector2(67, 133), Vector2(444, 133), RULE)
	draw_line(Vector2(67, 133), Vector2(170, 133), GOLD, 1.5)
	_draw_fighter()

	var next := _key_hint("↑", "", Vector2(67, 655))
	_key_hint("↓", "Select piece", Vector2(76 + next, 655))
	var action := "Unequip" if _equipped(_selected) else "Equip"
	_key_hint("Enter", action, Vector2(1214, 655), HORIZONTAL_ALIGNMENT_RIGHT,
			GOLD if _hover == ACTION else PAPER)
	if not _message.is_empty():
		_text(_message, 340, 660, 600, BODY, HEALTH, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_piece(index: int) -> void:
	var row := _row(index)
	var y := row.get_center().y
	var id := _pieces[index]
	var worn := _equipped(index)
	var focused := index == _selected
	if focused:
		_highlight(row)
	_portrait(id, Rect2(67, y - 40, 80, 80))
	_caps(ARMOR[index], 164, y - 10, 180, 12, GOLD if focused else SILVER)
	_serif(ItemCatalog.ITEMS[id].name, 164, y + 16, 206, 21, GOLD if focused else PAPER)
	var status := "Equipped" if worn else "In pack"
	var color := WORN if worn else SILVER
	var marker := Vector2(432 - _measure(status, 13), y)
	if worn:
		_diamond(marker, 4, color)
	else:
		draw_rect(Rect2(marker - Vector2(3, 0.5), Vector2(6, 1)), color)
	_text(status, 380, y + 5, 64, 13, color, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_fighter() -> void:
	var x := PORTRAIT.get_center().x
	if _preview:
		_glyph("glow", Rect2(x - 270, 9, 540, 540), Color("77939c38"))
		_glyph("glow", Rect2(x - 150, 477, 300, 49), Color("020305dd"))
		draw_texture_rect(_preview.get_texture(), PORTRAIT, false)
	var faction := "Knights" if _fighter.faction == &"knight" else ItemCatalog.faction_name(_fighter.faction)
	_shade(Rect2(x - 109, 534, 62, 1), Color(GOLD, 0.56), false, true)
	_shade(Rect2(x + 47, 534, 62, 1), Color(GOLD, 0.56))
	_caps(faction, x - 48, 539, 96, 13, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_serif(_title, x - 260, 591, 520, 49, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	var weapon: String = ItemCatalog.ITEMS[_weapon].name
	var left := x - (_measure(weapon, 17) + 31) * 0.5
	_glyph(_weapon, Rect2(left, 612, 21, 21), SILVER)
	_text(weapon, left + 31, 628, 230, 17, PAPER)


## A visual rig in its own world can hold a ready pose without moving the
## fighter or running another combat controller while the menu is open.
func _show_preview() -> void:
	if _preview or not _fighter is FactionFighter:
		return
	_preview = SubViewport.new()
	_preview.size = Vector2i(PORTRAIT.size * 2)
	_preview.transparent_bg = true
	_preview.world_3d = World3D.new()
	_preview.msaa_3d = Viewport.MSAA_4X
	_preview.gui_disable_input = true
	_preview.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_preview)
	_setup_studio()
	var model: PlayerAppearance = load("res://scenes/player/player_model.tscn").instantiate()
	_preview.add_child(model)
	model.rotation.y = deg_to_rad(-28)
	# Solve weapon grips from the fitted shoulder sockets.
	if _fighter.faction != &"skeleton":
		_copy_features(_fighter.get_node("Model"), model)
	match _weapon:
		"bow":
			BowPose.new(model.skeleton).update(0.4, Vector3.ZERO, true, &"ready", 0.0, Vector3.BACK)
		"fireball":
			SpellPose.new(model.skeleton).update(0.4, Vector3.ZERO, true, &"fireball", &"", true,
					-1.0, &"ready", 0.0, false)
		_:
			LongswordPose.new(model.skeleton, _weapon).update(&"ready", 0.4, Vector3.ZERO, true, 0.4)
	if _fighter.faction == &"skeleton":
		load("res://scripts/characters/skeleton_body.gd").apply(model, _fighter.is_mage)
	ArmorLoadout.watch(model, _bag)
	_bag.changed.connect(_refresh_preview)
	_refresh_preview()


## Reuse the sculpted head, dyed materials and body proportions. The two
## models have independent bone transforms and equipment visibility.
func _copy_features(actor: PlayerAppearance, preview: PlayerAppearance) -> void:
	var source := actor.skeleton
	var rig := preview.skeleton
	if actor.features:
		preview.features = actor.features.duplicate()
		preview.features.fit_rig(rig)
	for bone in PlayerRig.BONE_ORDER:
		rig.set_bone_skin_scale(rig.find_bone(bone), source.get_bone_skin_scale(source.find_bone(bone)))
	for region in ["Head", "Hands", "Torso", "Legs", "Feet", "Hair"]:
		var original: MeshInstance3D = source.get_node(region)
		var part: MeshInstance3D = rig.get_node(region)
		part.mesh = original.mesh
		for surface in part.mesh.get_surface_count():
			part.set_surface_override_material(surface, original.get_surface_override_material(surface))


func _refresh_preview() -> void:
	_preview.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _setup_studio() -> void:
	var camera := Camera3D.new()
	# Include the raised blade and shaft, keeping the boots on the same baseline.
	var height := 2.0
	var center := -0.08
	match _weapon:
		"battleaxe":
			height = 2.34
			center = -0.15
		"longsword":
			height = 2.24
		"bow":
			center = 0.09
		"fireball":
			center = -0.04
	camera.set_orthogonal(height, 0.1, 10)
	camera.rotation.x = -0.045
	camera.position = camera.basis * Vector3(center, height * 0.44 - 0.015, 5)
	# Give polished armour a bright horizon to reflect without replacing the alpha background.
	var backdrop := ProceduralSkyMaterial.new()
	backdrop.sky_top_color = Color("8297b0")
	backdrop.sky_horizon_color = Color("fff5df")
	backdrop.ground_horizon_color = backdrop.sky_horizon_color
	backdrop.ground_bottom_color = Color("423635")
	camera.environment = Environment.new()
	camera.environment.sky = Sky.new()
	camera.environment.sky.sky_material = backdrop
	camera.environment.sky.radiance_size = Sky.RADIANCE_SIZE_64
	camera.environment.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("bccce4")
	camera.environment.ambient_light_energy = 0.6
	camera.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	_preview.add_child(camera)
	_light(Vector3(-1.5, 1.9, 2.4), Color("ffe7cc"), 2.1)
	_light(Vector3(1.7, 0.4, 1.5), Color("c6ddff"), 0.9)
	_light(Vector3(0.8, 1.1, -1.8), Color("ffebc6"), 2.8)


func _light(from: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.basis = Basis.looking_at(-from)
	light.light_color = color
	light.light_energy = energy
	_preview.add_child(light)
