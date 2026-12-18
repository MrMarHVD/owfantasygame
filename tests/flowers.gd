extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/flowers.gd

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _press_g() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_G
		event.keycode = KEY_G
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player")
	var controller := player.get_node("Inventory")
	var bag: PlayerInventory = controller.bag
	var proxy := get_first_node_in_group("pickup_sources") as FlowerPickup
	for i in 240:
		await process_frame
		proxy.prepare_pickup(player.position)
		if proxy.visible:
			break
	if not proxy.visible:
		push_error("Missing wildflower near spawn")
		quit(1)
		return
	var spot := proxy.position
	print("Found ", proxy._target.name, " at ", spot)
	var batch := proxy._target
	var count := batch.multimesh.visible_instance_count
	var previous := bag.quantity("flower")
	var full := PlayerInventory.new()
	full.add("wood", 20 * PlayerInventory.PACK)
	controller.bag = full
	_press_g()
	_check(batch.multimesh.visible_instance_count == count and full.quantity("flower") == 0, "Full pack retains bloom")
	controller.bag = bag
	_press_g()
	_check(bag.quantity("flower") == previous + 1 and batch.multimesh.visible_instance_count == count - 1, "G collects one clump")
	proxy.prepare_pickup(spot)
	_check(not proxy.visible or proxy.position != spot, "Immediate duplicate")
	var stats: StatsComponent = player.combatant.sheet.stats
	for index in PlayerInventory.PACK:
		var id := bag.item(index)
		if id in ["oatcake", "bandage"]:
			var def: Dictionary = PlayerInventory.ITEMS[id]
			stats.add_to_base_value(def.pool, -def.amount)
			controller.panel.activated.emit(index)
			_check(stats.get_fraction(def.pool) == 1 and bag.quantity(id) == 1, "Use " + id)
	var original: Vector3 = player.position
	var name_before := batch.name
	var chunk_before: Vector3 = batch.get_parent().position
	player.position.x += 512
	for i in 12:
		await process_frame
	_check(not is_instance_valid(batch), "Unloaded chunk")
	player.position = original
	var reloaded := false
	for i in 320:
		await process_frame
		for candidate: MultiMeshInstance3D in get_nodes_in_group("flower_batches"):
			if candidate.name == name_before and candidate.get_parent().position == chunk_before:
				reloaded = true
				_check(candidate.multimesh.visible_instance_count == count - 1, "Harvest retained")
				break
		if reloaded:
			break
	_check(reloaded, "Reloaded batch")
	proxy.prepare_pickup(spot)
	_check(not proxy.visible or proxy.position != spot, "Reload duplicate")
	print("Wildflowers ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
