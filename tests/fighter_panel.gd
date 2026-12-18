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
			_check(panel._panel_rect().position.x * panel._scale_factor() > size.x * 0.5, "Keep centre clear")
			for i in 4:
				var click := InputEventMouseButton.new()
				click.pressed = true
				click.button_index = MOUSE_BUTTON_LEFT
				click.position = panel._row(i).get_center() * panel._scale_factor()
				panel._gui_input(click)
				_check((bag.item(PlayerInventory.PACK + i) != "") == (size.x == 1024), "Click toggles armour")
		_check(bag.item(0) == outfit[1], "Armour changes preserve weapons")
		_closed = false
		fighter.free()
		_check(_closed, "Close when fighter is removed")
		panel.activate()
		panel.visible = false
	_check(not panel.inspect(viewer), "Cannot inspect empty space")
	print("Fighter panel ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
