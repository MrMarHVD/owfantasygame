extends SceneTree
## godot --headless -s res://tests/cave_mouth.gd

var _failed := false


func _initialize() -> void:
	_test.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failed = true
		push_error(reason)


func _test() -> void:
	for sample in [[Vector2(429, -339), 2153270686, true], [Vector2(-98, -667), 288640198, false]]:
		var parent := Node3D.new()
		root.add_child(parent)
		var center: Vector2 = sample[0]
		parent.position = Vector3(center.x, WorldGen.get_height(center.x, center.y), center.y)
		var start := Time.get_ticks_usec()
		CaveMouth.build(parent, sample[1], sample[2])
		print("Built cave opening in ", Time.get_ticks_usec() - start, " us")
		_check(parent.has_node("OreicGlow") == sample[2], "Unexpected glow at cave")
		await physics_frame
		await physics_frame
		_check_route(parent)
		parent.queue_free()
		await physics_frame
	quit(int(_failed))


func _check_route(parent: Node3D) -> void:
	var world := parent.get_world_3d().direct_space_state
	# Every metre of missing terrain must be covered from above.
	for i in 13:
		for j in range(-3, 3):
			var p := parent.position + Vector3(j + 0.5, 0, -i - 0.5)
			var upper := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 12, p + Vector3.DOWN * 3, 2)
			_check(not world.intersect_ray(upper).is_empty(), "Uncovered terrain cut at " + str(p))
	for i in range(-3, 48):
		var z := -i * 0.5
		for x: float in [-1.86, 0.0, 1.86]:
			var p := parent.position + Vector3(x, minf(z, 0.0) * 10.0 / 24.0, z)
			var foot := world.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 0.5, 1))
			_check(not foot.is_empty(), "Missing floor at " + str(p))
			if not foot.is_empty() and z <= 0.0:
				_check(absf(foot.position.y - p.y) < 0.01 and foot.normal.y > 0.91, "Uneven descent at " + str(p))
			if i < 0:
				continue
			var roof := world.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP, p + Vector3.UP * 5.0, 2))
			_check(not roof.is_empty() and roof.position.y - p.y > 3.3, "Missing or low arch at " + str(p))
		if i < 0:
			continue
		for side in [-1, 1]:
			var eye := parent.position + Vector3(0.0, z * 10.0 / 24.0 + 1.7, z)
			var wall := world.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + Vector3.RIGHT * side * 3.0, 2))
			_check(not wall.is_empty() and eye.distance_to(wall.position) > 1.9, "Missing or narrow sides at " + str(eye))
