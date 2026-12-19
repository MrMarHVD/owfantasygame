extends SceneTree
## godot --headless --path . -s res://tests/alpine.gd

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
	var previous := Vector3.INF
	for i in scene.VIEWS.size():
		var key := InputEventKey.new()
		key.keycode = KEY_F1 + i
		key.pressed = true
		scene._unhandled_input(key)
		await process_frame
		await process_frame
		var p: Vector3 = scene.camera.global_position
		if previous == p or p.y <= maxf(land.water(p.z), land.height(p.x, p.z)):
			_fail("Invalid viewpoint " + scene.VIEWS[i])
			return
		previous = p
	Input.action_press("move_forward")
	scene._process(.1)
	Input.action_release("move_forward")
	if scene.camera.global_position.distance_to(previous) < .4:
		_fail("Free camera did not move")
		return
	print("Alpine survey passed with %d trees, %d rock contacts and %d viewpoints." % [
			land.tree_feet.size(), land.rock_feet.size(), scene.VIEWS.size()])
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
