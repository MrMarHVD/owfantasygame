extends SceneTree
## Cross an automatic threshold in both directions under normal player input.
## godot --headless --fixed-fps 60 -s res://tests/city_player.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := preload("res://scenes/dev/city.tscn").instantiate()
	root.add_child(scene)
	var player := scene.get_node("Player") as CharacterBody3D
	var city := scene.get_node("City") as City
	var tested := {}
	for lot: Dictionary in city.plan.houses:
		if tested.has(lot.style):
			continue
		tested[lot.style] = true
		var frame: Transform3D = lot.frame
		var x: float = lot.width * (-0.31 if lot.style % 2 == 0 else 0.31)
		player.position = frame * Vector3(x, 0.1, 2.85)
		player.velocity = Vector3.ZERO
		player.rotate_camera(frame.basis.get_euler().y - player._camera_yaw, 0.0)
		for i in 12:
			await physics_frame
		Input.action_press("move_forward")
		for i in 110:
			await physics_frame
			if (frame.affine_inverse() * player.position).z < -1.0:
				break
		Input.action_release("move_forward")
		var inside := frame.affine_inverse() * player.position
		if inside.z > -0.95:
			push_error("Could not enter style %d at %s" % [lot.style, inside])
			quit(1)
			return
		Input.action_press("move_back")
		for i in 120:
			await physics_frame
			if (frame.affine_inverse() * player.position).z > 2.85:
				break
		Input.action_release("move_back")
		for i in 75:
			await physics_frame
		var outside := frame.affine_inverse() * player.position
		var check := PhysicsRayQueryParameters3D.create(frame * Vector3(x, 1, 0.5), frame * Vector3(x, 1, -0.6), 2)
		if outside.z < 2.5 or player.get_world_3d().direct_space_state.intersect_ray(check).is_empty():
			push_error("Could not exit or close style %d at %s" % [lot.style, outside])
			quit(1)
			return
	print("Player entered and exited %d house styles" % tested.size())
	quit(0 if tested.size() == 4 else 1)
