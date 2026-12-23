extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/ruins.gd
## Also try -- --ruin 2 or 3. Walk through real streamed masonry, take the
## treasure, then unload the entire chunk and return.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true


func _chest(world: Node3D, coord: Vector2i) -> RuinChest:
	for i in 1500:
		await physics_frame
		var chunk: Node3D = world.get_chunk_root(coord)
		if chunk:
			var ruin := chunk.get_node_or_null("ForestRuin")
			if ruin:
				for child in ruin.get_children():
					if child is RuinChest:
						return child
	return null


func _run() -> void:
	change_scene_to_file("res://scenes/dev/ruins.tscn")
	await scene_changed
	var world := current_scene.get_node("World")
	var player := current_scene.get_node("Player") as CharacterBody3D
	var spawn := player.position
	var coord := WorldGen.chunk_coord_for(spawn)
	var chest := await _chest(world, coord)
	if not chest:
		push_error("No streamed ruin")
		quit(1)
		return
	var site := RuinSites.site(coord)
	var ruin := chest.get_parent() as ForestRuin
	var location := chest.global_position
	var loot := RuinChest.loot(site.seed)
	print("Ruin ", coord, " chest ", chest.position, " loot ", loot)
	_check(ruin.has_node("Garden_flags"), "Missing path")
	var origin := WorldGen.chunk_origin(coord)
	var scatter: Dictionary = current_scene.get_node("Vegetation")._place_trees(coord, origin)
	for trees in scatter.values():
		for tree: Transform3D in trees:
			var offset: Vector3 = tree.origin + origin - ruin.global_position
			_check(offset.slide(Vector3.UP).length() >= 11.99, "Tree in courtyard")
	Input.action_press("move_forward")
	for i in 250:
		await physics_frame
		if ruin.to_local(player.position).z < 4.45:
			break
	var heading := location - player.position
	player.rotate_camera(angle_difference(ruin.rotation.y, atan2(-heading.x, -heading.z)), 0.0)
	for i in 250:
		await physics_frame
		if player.position.distance_to(location) < 1.9:
			break
	Input.action_release("move_forward")
	_check(player.position.distance_to(location) < 2.0 and player.is_on_floor(), "Blocked walking to treasure")
	for i in 10:
		await physics_frame
	var inventory := player.get_node("Inventory")
	var before: int = inventory.bag.quantity(loot[0])
	inventory._pick_up()
	_check(inventory.bag.quantity(loot[0]) == before + 1, "Treasure never entered pack")
	player.set_physics_process(false)
	player.position.x += WorldGen.CHUNK_SIZE * 7.0
	for i in 4:
		await process_frame
	_check(not is_instance_valid(chest), "Ruin remained after unloading")
	player.position = spawn
	var returned := await _chest(world, coord)
	_check(returned and returned.global_position.is_equal_approx(location)
			and not returned.is_in_group("inventory_pickups"), "Chest moved or refilled")
	quit(int(_failed))
