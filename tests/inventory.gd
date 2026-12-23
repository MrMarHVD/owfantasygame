extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/inventory.gd

var failed := false


class Pickup extends Node3D:
	func pickup_id() -> String:
		return "wood"

	func pickup_count() -> int:
		return 2

	func collected() -> void:
		queue_free()


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _press(code: Key) -> void:
	for down in [true, false]:
		var input := InputEventKey.new()
		input.physical_keycode = code
		input.keycode = code
		input.pressed = down
		Input.parse_input_event(input)
		Input.flush_buffered_events()


func _button(position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = button
	event.pressed = pressed
	root.push_input(event, true)


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var player := current_scene.get_node("Player")
	var controller := player.get_node("Inventory")
	var bag: PlayerInventory = controller.bag
	var near := Pickup.new()
	var far := Pickup.new()
	for drop in [near, far]:
		current_scene.add_child(drop)
		drop.add_to_group("inventory_pickups")
	near.position = player.position + Vector3.RIGHT
	far.position = player.position + Vector3.RIGHT * 3
	var wood := bag.quantity("wood")
	_press(KEY_G)
	_press(KEY_G)
	_check(near.is_queued_for_deletion() and not far.is_queued_for_deletion(), "Collect in reach only")
	_check(bag.quantity("wood") == wood + 2, "No double collection")
	_press(KEY_1)
	_check(player.sword_drawn and not player.combatant.using_axe, "Sword shortcut")
	_press(KEY_2)
	_check(player.sword_drawn and player.combatant.using_axe, "Axe shortcut")
	_press(KEY_I)
	_check(paused and controller.opened, "Inventory pauses")
	_press(KEY_E)
	_check(player.combatant.using_axe, "No sword input in menu")
	_press(KEY_DOWN)
	_check(controller.selected == 1, "Keyboard navigation")
	_press(KEY_0)
	_check(bag.item(37) == "axe" and bag.item(29) == "", "Bind 0")
	var panel: Control = controller.panel
	var helm := -1
	for i in PlayerInventory.PACK:
		if bag.item(i) == "helm":
			helm = i
	_press(KEY_UP)
	_check(controller.selected < PlayerInventory.PACK, "Up returns from belt to pack")
	_press(KEY_RIGHT)
	_check(panel._tab == 1, "Right opens armour")
	_press(KEY_LEFT)
	_check(panel._tab == 0, "Left opens pack")
	for i in PlayerInventory.PACK:
		if controller.selected == helm:
			break
		_press(KEY_DOWN)
	_check(controller.selected == helm and panel._slot_rect(helm).has_area(), "Reveal helm by scrolling")
	var source: Vector2 = panel._offset() + panel._slot_rect(helm).get_center() * panel._scale_factor()
	var target: Vector2 = panel._offset() + panel._inventory_tab_rect(1).get_center() * panel._scale_factor()
	_button(source, MOUSE_BUTTON_LEFT, true)
	var drag := InputEventMouseMotion.new()
	drag.position = target
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	_button(target, MOUSE_BUTTON_LEFT, false)
	_check(bag.item(24) == "helm", "Equip armour via drag")
	_check(panel._tab == 1, "Dragging to Armour reveals equipment")
	target = panel._offset() + panel._slot_rect(24).get_center() * panel._scale_factor()
	_button(target, MOUSE_BUTTON_RIGHT, true)
	_button(target, MOUSE_BUTTON_RIGHT, false)
	_check(bag.item(24) == "", "Unequip armour")
	_check(not player._attack_pressed, "No attacks while dragging")
	var tonic := bag.quantity("tonic")
	controller.panel.focused.emit(31)
	_press(KEY_BACKSPACE)
	_check(bag.item(31) == "" and bag.quantity("tonic") == tonic, "Unpin without loss")
	_press(KEY_ESCAPE)
	_check(not paused and not controller.opened, "Escape resumes")
	_press(KEY_0)
	_check(not player.sword_drawn, "Sheathe with 0")
	# Pin the new kits to the same shortcut in turn. Swapping the bow back
	# to melee must restore both the visible weapon and the active belt slot.
	for id in ["bow", "battleaxe", "shortsword", "longsword"]:
		var index := bag.snapshot("").find_custom(func(slot: Dictionary) -> bool: return slot.get("id", "") == id)
		_check(index >= 0 and index < PlayerInventory.PACK and bag.move(index, PlayerInventory.BAR + 6),
				"Bind " + id)
		_press(KEY_7)
		_check(controller._weapon_id() == id and player.combatant.weapon_kind == id, "Draw " + id)
	_press(KEY_7)
	_check(not player.sword_drawn, "Sheathe after weapon swaps")
	var apples := bag.quantity("apple")
	_press(KEY_3)
	_check(bag.quantity("apple") == apples, "No waste at full health")
	player.combatant.sheet.stats.add_to_base_value(&"hp", -200)
	_press(KEY_3)
	_check(bag.quantity("apple") == apples - 1 and player.combatant.sheet.get_stat(&"hp") == 900.0, "Eat one apple")
	var pickup := Pickup.new()
	current_scene.add_child(pickup)
	pickup.position = player.position
	pickup.add_to_group("inventory_pickups")
	while bag.add("wood", 1):
		pass
	_press(KEY_G)
	_check(not pickup.is_queued_for_deletion(), "Pack full retains pickup")
	for scene in ["longsword_duel", "wolf_pack"]:
		change_scene_to_file("res://scenes/dev/" + scene + ".tscn")
		await scene_changed
		await process_frame
		player = current_scene.get_node("Player")
		_press(KEY_2)
		_check(player.opponent != null and not player.combatant.using_axe, "No axe in " + scene)
		_press(KEY_I)
		var before: Vector3 = player.opponent.position
		for i in 12:
			await process_frame
		_check(player.opponent.position == before and paused, "Paused " + scene)
		_press(KEY_I)
		_check(not paused, "Resumed " + scene)
	print("Inventory integration ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
