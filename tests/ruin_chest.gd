extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/ruin_chest.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _press_g() -> void:
	for down in [true, false]:
		var input := InputEventKey.new()
		input.physical_keycode = KEY_G
		input.keycode = KEY_G
		input.pressed = down
		Input.parse_input_event(input)
		Input.flush_buffered_events()


func _spawn(value: int, state: Dictionary) -> RuinChest:
	var chest := RuinChest.new()
	chest.setup(value, state)
	chest.position = Vector3.FORWARD * 1.5
	root.add_child(chest)
	return chest


func _run() -> void:
	var sword := false
	var armor := false
	var seed_value := -1
	for i in 100:
		var items := RuinChest.loot(i)
		_check(items == RuinChest.loot(i) and not items.is_empty(), "Stable seeded contents")
		for id in items:
			var item: Dictionary = ItemCatalog.ITEMS[id]
			_check(item.has("armor_set") or item.category == "Weapon", "Gear only")
			sword = sword or id == "longsword"
			armor = armor or item.has("armor_set")
		if items.size() == 2:
			seed_value = i
	_check(sword and armor and seed_value >= 0, "Variation includes blades, armour and mixed loot")

	var player := preload("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	player.set_physics_process(false)
	await process_frame
	var inventory := player.get_node("Inventory")
	var bag: PlayerInventory = inventory.bag
	var state := {}
	var chest := _spawn(seed_value, state)
	var drops := RuinChest.loot(seed_value)
	var before := bag.quantity(drops[0])
	var old_mesh := (chest.get_node("Lid") as MeshInstance3D).mesh
	chest.position.z = -3.0
	_press_g()
	_check(not state.opened and bag.quantity(drops[0]) == before, "No distant pickup")
	chest.position.z = -1.5
	while bag.add("helm"):
		pass
	_press_g()
	_check(state.opened and state.remaining == drops and inventory._message.contains("Pack full"), "Full bag keeps all items")
	for i in 50:
		await process_frame
	_check(chest.get_node("Lid").rotation.x < -1.5, "Chest opens")
	bag.remove(PlayerInventory.PACK - 1)
	_press_g()
	_check(state.remaining == [drops[1]] and bag.quantity(drops[0]) == before + 1, "Take only what fits")
	chest.free()
	chest = _spawn(seed_value, state)
	_check(chest.get_node("Lid").mesh == old_mesh and chest.get_node("Lid").rotation.x < -1.5, "Open after reload")
	bag.remove(PlayerInventory.PACK - 2)
	_press_g()
	_check(state.remaining.is_empty() and not chest.is_in_group("inventory_pickups"), "Empty chest inactive")
	var slot: int = ItemCatalog.ITEMS[drops[1]].slot
	_check(bag.move(PlayerInventory.PACK - 2, slot) and bag.item(slot) == drops[1], "Equip looted armour")
	chest.free()
	chest = _spawn(seed_value, state)
	_press_g()
	_check(bag.quantity(drops[1]) == 1 and not chest.is_in_group("inventory_pickups"), "No duplicate after reload")
	chest.free()
	var other := {}
	chest = _spawn(seed_value, other)
	bag.remove(PlayerInventory.PACK - 3)
	_press_g()
	_check(other.remaining.is_empty() and bag.quantity(drops[1]) == 2 and bag.quantity(drops[0]) == before + 2,
			"Collect both rewards from a separate chest")
	for id in drops:
		_check(inventory._message.contains(ItemCatalog.ITEMS[id].name), "Display collected equipment")
	if not _failed:
		print("Ruin chest loot, pickup, equipment and reload passed")
	quit(int(_failed))
