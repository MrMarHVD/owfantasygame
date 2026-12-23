extends SceneTree
## godot --headless --path . -s res://tests/fighter_panel.gd

class Viewer extends CharacterBody3D:
	var creative_mode := false

class Fighter extends CharacterBody3D:
	var faction := &"knight"
	var weapon_kind := &"longsword"
	var is_soldier := false

class Mage extends Fighter:
	var is_mage := true

var _failed := false
var _closed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _place(body: PhysicsBody3D, layer: int, distance: float) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	body.add_child(shape)
	body.collision_layer = layer
	body.position.z = -distance
	root.add_child(body)


func _run() -> void:
	var viewer := Viewer.new()
	root.add_child(viewer)
	var camera := Camera3D.new()
	viewer.add_child(camera)
	camera.make_current()
	var panel := preload("res://scripts/ui/creative/fighter_panel.gd").new()
	panel.visible = false
	root.add_child(panel)
	panel.close_requested.connect(func(): _closed = true)
	for outfit in [
		["knight", "longsword", "Knight"], ["rust", "battleaxe", "Skeleton warrior"],
		["knight", "shortsword", "Knight"], ["mage", "fireball", "Skeletal mage"],
		["knight", "bow", "Knight archer"], ["rust", "bow", "Skeleton archer"],
		["soldier", "shortsword", "Soldier"],
	]:
		var armor_set: String = outfit[0]
		var fighter := Mage.new() if armor_set == "mage" else Fighter.new()
		fighter.is_soldier = armor_set == "soldier"
		fighter.faction = &"knight" if armor_set in ["knight", "soldier"] else &"skeleton"
		_place(fighter, 8, 6.0)
		fighter.add_to_group(&"faction_fighters")
		var bag := PlayerInventory.new()
		if armor_set != "mage":
			fighter.weapon_kind = outfit[1]
		bag.add(outfit[1])
		for id: String in ItemCatalog.ITEMS:
			if ItemCatalog.ITEMS[id].get("armor_set") == armor_set:
				bag.add(id)
				bag.toggle_armour(1)
		await physics_frame
		viewer.creative_mode = true
		_check(not panel.inspect(viewer), "Cannot inspect a fighter without a loadout")
		fighter.set_meta("inventory", bag)
		viewer.creative_mode = false
		_check(not panel.inspect(viewer), "Normal exploration must not inspect NPCs")
		viewer.creative_mode = true
		var tree := StaticBody3D.new()
		_place(tree, 2, 3.0)
		await physics_frame
		_check(not panel.inspect(viewer), "Cover blocks inspection")
		tree.free()
		await physics_frame
		_check(panel.inspect(viewer), "Unobstructed fighter")
		_check(panel._title == outfit[2] and panel._weapon == outfit[1], "Display role and weapon")
		panel.visible = true
		for i in 4:
			panel.activate()
			_check(bag.item(PlayerInventory.PACK + i) == "", "Enter removes armour")
			panel.navigate(Vector2i.DOWN)
		panel.visible = false
		_check(panel.inspect(viewer), "Reopen with all four pieces put away")
		panel.visible = true
		for size in [Vector2(1024, 768), Vector2(2560, 1080)]:
			panel.size = size
			await process_frame
			_check(panel._row(0).end.x < panel.BASE.x * 0.5 and panel.PORTRAIT.position.x > panel.BASE.x * 0.5,
					"Keep the centre clear between the equipment list and the fighter")
			for i in 4:
				_click(panel, panel._row(i))
				_check((bag.item(PlayerInventory.PACK + i) != "") == (size.x == 1024), "Click toggles armour")
			_click(panel, panel.ACTION)
			_check(panel._equipped(3) == (size.x != 1024), "Click the contextual armour action")
			_click(panel, panel.ACTION)
			_closed = false
			_click(panel, panel.CLOSE)
			_check(_closed, "Click Close at either aspect ratio")
		_check(bag.item(0) == outfit[1], "Armour changes preserve weapons")
		_closed = false
		fighter.free()
		_check(_closed, "Close when fighter is removed")
		panel.activate()
		panel.visible = false
	_check(not panel.inspect(viewer), "Cannot inspect empty space")
	await _check_preview(viewer, panel)
	print("Fighter panel ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)


func _click(panel: Control, rect: Rect2) -> void:
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = panel._offset() + rect.get_center() * panel._scale_factor()
	panel._gui_input(click)


func _check_preview(viewer: Viewer, panel: Control) -> void:
	for kind in [&"soldier", &"knight", &"skeleton", &"skeleton_archer", &"mage"]:
		var fighter := FighterSpawner.make_fighter(kind, 0 if kind == &"soldier" else 477, 0) as FactionFighter
		fighter.faction = ItemCatalog.SPAWN_FACTIONS[kind]
		if kind == &"knight":
			fighter.weapon_kind = &"longsword"
		elif kind == &"skeleton":
			fighter.weapon_kind = &"battleaxe"
		fighter.position = Vector3(0, -1, -6)
		root.add_child(fighter)
		fighter.set_physics_process(false)
		var bag := ArmorLoadout.outfit(fighter)
		await physics_frame
		var observers := bag.changed.get_connections().size()
		var facing := fighter.model.transform
		_check(panel.inspect(viewer) and not panel._preview, "Hidden inspector defers preview creation")
		panel.show()
		paused = true
		await process_frame
		var preview: SubViewport = panel._preview
		_check(preview != null, "Show a preview for %s" % kind)
		if not preview:
			paused = false
			fighter.free()
			return
		_check(preview.world_3d != root.world_3d and preview.transparent_bg and preview.get_camera_3d() != null,
				"Transparent studio uses its own world and camera")
		_check(get_nodes_in_group(&"faction_fighters").size() == 1 and fighter.model.transform == facing,
				"Preview adds no combatants and leaves the actor in place")
		var model: PlayerAppearance = preview.get_node("PlayerModel")
		var head := "Head" if fighter.faction == &"knight" else "Bones"
		_check(model.skeleton.get_node(head).mesh == fighter.model.skeleton.get_node(head).mesh,
				"Preview uses the inspected fighter’s body")
		if fighter.faction == &"knight":
			_check(model.features != null and model.features != fighter.model.features, "Local face profile")
			for joint in ["LeftEye", "RightEye", "LeftUpperArm", "RightUpperArm"]:
				var index := model.skeleton.find_bone(joint)
				_check(model.skeleton.get_bone_rest(index) == fighter.model.skeleton.get_bone_rest(index),
						"Inspected joint " + joint)
		if kind == &"soldier":
			var socket: BoneAttachment3D = model.skeleton.get_node("ShieldHand")
			var hand := model.skeleton.find_bone("LeftHand")
			_check(socket.position.is_equal_approx(model.skeleton.get_bone_global_pose(hand).origin),
					"Shield follows the posed hand while the scene is paused")
		var slot := PlayerAppearance.Slot.HELMET
		var helm := model.get_equipped(slot)
		_check(helm and helm.mesh == fighter.model.get_equipped(slot).mesh, "Preview matches the live helmet")
		preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
		panel.navigate(Vector2i.DOWN)
		_check(preview.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Navigation reuses the image")
		panel.navigate(Vector2i.UP)
		panel.activate()
		_check(not helm.visible and preview.render_target_update_mode == SubViewport.UPDATE_ONCE,
				"Removing the helmet requests a single new image")
		panel.activate()
		_check(helm.visible, "Re-equipping updates the same preview")
		panel.hide()
		paused = false
		await process_frame
		_check(not is_instance_valid(preview) and bag.changed.get_connections().size() == observers,
				"Close releases the studio and all inventory listeners")
		fighter.free()
