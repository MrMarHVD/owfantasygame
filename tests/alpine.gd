extends SceneTree
## godot --headless --fixed-fps 60 --path . -s res://tests/alpine.gd

func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var scene := preload("res://scenes/dev/alpine.tscn").instantiate()
	root.add_child(scene)
	var land: RefCounted = scene.land
	for path in ["River/GlacialCurrent", "Stone/StoneWindow", "Peaks/SnowRange", "Pine/LookoutPine"]:
		var feature := scene.get_node_or_null(path) as MeshInstance3D
		if not feature or not feature.mesh or feature.mesh.get_surface_count() == 0:
			_fail("Missing alpine feature " + path)
			return
	if land.tree_feet.size() < 1000 or land.rock_feet.is_empty() or land.wood_feet.is_empty():
		_fail("Incomplete alpine placement index")
		return
	for tree: Vector4 in land.tree_feet:
		if absf(tree.x - land.river_x(tree.z)) <= land.width(tree.z):
			_fail("Trunk in stream at %s" % tree)
			return
		if not land.blocked(tree.x, tree.z):
			_fail("Unreserved trunk at %s" % tree)
			return
	for z in range(-500, 240):
		var level: float = land.water(z)
		var x: float = land.river_x(z)
		var radius: float = land.width(z)
		if level <= land.water(z + 1) or land.height(x, z) >= level:
			_fail("River profile broken at z=%d" % z)
			return
		for side in [-1, 1]:
			if absf(land.height(x + side * radius, z) - level) > .001:
				_fail("Shore misses water at z=%d" % z)
				return
	var player: CharacterBody3D = scene.player
	var territories := scene.get_node("Bears")
	var grove := territories.get_node("Range0")
	if get_nodes_in_group("bears").is_empty() or get_nodes_in_group("bears").size() >= territories.get_child_count():
		_fail("Expected both occupied and unoccupied bear territories")
		return
	for territory in territories.get_children():
		var center: Vector3 = territory.global_position
		if land.tree_cover(center.x, center.z) < .48 or land.water_level(center.x, center.z) != -INF:
			_fail("Territory outside dry forest")
			return
	var ui := player.get_node("Inventory")
	for frame in 24:
		await physics_frame
	if not player.is_on_floor() or not player.first_person or not ui.panel.visible or not ui.get_node("Display").visible:
		_fail("No grounded player with HUD and hotbar on arrival")
		return
	for key in [KEY_I, KEY_B, KEY_P, KEY_M]:
		_key(key)
		var opened := {KEY_I: ui.panel.visible, KEY_B: ui.book.visible, KEY_P: ui.creative.visible,
				KEY_M: ui.get_node("Map").expanded}
		if not paused or not opened[key]:
			_fail("Could not open " + OS.get_keycode_string(key))
			return
		_key(KEY_ESCAPE)
		if paused or not ui.panel.visible:
			_fail("Closing menu did not resume exploration")
			return
	player.rotate_camera(0.0, deg_to_rad(-21))
	await physics_frame
	await physics_frame
	var result := FighterSpawner.spawn(player, &"knight")
	if not result.begins_with("Knight spawned"):
		_fail("Creative placement failed on the overlook. " + result)
		return
	FighterSpawner.clear(player)
	_key(KEY_SPACE)
	_key(KEY_SPACE)
	await physics_frame
	await physics_frame
	if not player.flying:
		_fail("Double jump did not activate creative flight")
		return
	_key(KEY_V)
	if player.first_person or root.get_camera_3d() != player.camera:
		_fail("Third person camera not active")
		return
	_key(KEY_V)
	var previous := Vector3.INF
	for i in scene.VIEWS.size():
		_key(KEY_F1 + i)
		for frame in 24:
			await physics_frame
		var p := player.global_position
		if previous == p or p.y < land.height(p.x, p.z) - 0.2 \
				or player.flying != (i in [3, 4, 5]) or player.is_on_floor() == player.flying:
			_fail("Invalid viewpoint %s at %s, floor %s, flying %s" % [scene.VIEWS[i], p, player.is_on_floor(), player.flying])
			return
		if i == 2:
			var before: int = ui.bag.quantity("flower")
			_key(KEY_G)
			if ui.bag.quantity("flower") != before + 1:
				_fail("Unable to collect a wildflower into the pack")
				return
		previous = p
	# Test actual travel among the trunks, including the F7 observation line.
	var forager: HerdAnimal = grove.resident
	for frame in 480:
		if forager.state == &"eat":
			break
		await physics_frame
	var target := forager.global_position + Vector3.UP * .85
	var sight := PhysicsRayQueryParameters3D.create(player.camera.global_position, target, 3)
	if forager.state != &"eat" or not player.camera.is_position_in_frustum(target) \
			or not player.get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
		_fail("Grove view lost the foraging bear")
		return
	_key(KEY_R)
	for frame in 15:
		await physics_frame
	previous = player.global_position
	Input.action_press("move_forward")
	for frame in 30:
		await physics_frame
	Input.action_release("move_forward")
	if player.global_position.distance_to(previous) < .4:
		_fail("Player did not walk")
		return
	player.velocity = Vector3.ZERO
	player.position = Vector3(land.river_x(10), land.water(10) - 1.3, 10)
	for frame in 8:
		await physics_frame
	if not player.is_swimming:
		_fail("Player did not enter the river")
		return
	_key(KEY_R)
	await physics_frame
	await physics_frame
	if player.is_swimming:
		_fail("Water outside the river")
		return
	print("Alpine survey passed with %d trees, %d rock contacts and %d viewpoints." % [
			land.tree_feet.size(), land.rock_feet.size(), scene.VIEWS.size()])
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
