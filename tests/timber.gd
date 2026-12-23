extends "res://tests/axe.gd"
## godot --headless --path . --fixed-fps 60 -s res://tests/timber.gd


func _run() -> void:
	change_scene_to_file("res://scenes/dev/axe_test.tscn")
	await scene_changed
	player = current_scene.get_node("Player")
	player.set_first_person("--first-person" in OS.get_cmdline_user_args())
	world = current_scene.get_node("World")
	forest = current_scene.get_node("Vegetation")
	var chunk := await _grove()
	for i in 4:
		_press(&"attack")
		await _frames(55)
	await _frames(350)
	var tree: FellingTree
	for node in chunk.get_children():
		if node is FellingTree:
			tree = node
	if not tree:
		quit(1)
		return
	player.rotate_camera(PI*.5, -.72 if player.first_person else 0.0)
	player.position = Vector3(-27.05, WorldGen.get_height(-27.05,43.6)+.05,43.6)
	await _frames(35)
	var total := 0
	for i in 3:
		_press(&"attack")
		await _frames(55)
		if not tree.progress.has("timber"):
			push_error("Axe did not contact the fallen log")
			quit(1)
			return
		if i < 2:
			total = tree.progress.timber[0].units
			_check(tree.progress.timber[0].hits == i+1, "Progressive crosscut")
	if tree.progress.timber.size() != 2:
		push_error("Expected two physical sections")
		quit(1)
		return
	await _frames(305)

	var short: Timber
	for node in tree.get_children():
		if node is Timber and node.record.length < 3.2:
			short = node
	if not short:
		quit(1)
		return
	var before := short.global_position
	player.position = before - Vector3.RIGHT * 1.03
	player.position.y = WorldGen.get_height(player.position.x,player.position.z)+.05
	await _frames(18)
	for i in 2:
		_press(&"attack")
		await _frames(56)
	await _frames(180)
	var wood := get_nodes_in_group("inventory_pickups").filter(func(n): return n is Timber)
	if wood.size() != 2:
		push_error("Expected two firewood pickups")
		quit(1)
		return
	var units := 0
	for part in tree.progress.timber:
		units += part.units
	_check(units == total, "Splitting must conserve yield")
	var bag: PlayerInventory = player.get_node("Inventory").bag
	while bag.add("wood", 1):
		pass
	var full := bag.quantity("wood")
	_pickup()
	_check(tree.progress.timber.size() == 3 and bag.quantity("wood") == full, "A full pack must leave both pickups")
	for i in PlayerInventory.PACK:
		if bag.item(i) == "wood":
			bag.remove(i, 2)
			break
	_pickup()
	_pickup()
	_pickup()
	_check(tree.progress.timber.size() == 1 and bag.quantity("wood") == full, "G must collect each piece once")
	var home := player.position
	player.global_position.x += 400
	await _frames(28)
	_check(not is_instance_valid(tree), "Unloaded chunk must release logs")
	player.global_position = home
	chunk = await _grove()
	var sections := get_nodes_in_group("logs").filter(func(n): return n is Timber)
	_check(sections.size() == 1 and sections[0].pickup_count() == total - 2, "Uncollected sections must persist")
	_check(get_nodes_in_group("inventory_pickups").all(func(n): return not n is Timber), "No respawn of picked wood")
	print("Timber ", "FAILED" if failed else "passed", " yield ", total, " collected 2")
	quit(1 if failed else 0)


func _pickup() -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = KEY_G
		event.physical_keycode = KEY_G
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
