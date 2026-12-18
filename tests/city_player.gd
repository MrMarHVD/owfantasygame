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
	for index in city.plan.houses.size():
		var lot: Dictionary = city.plan.houses[index]
		var rooms := city.get_node("Rooms%02d" % index) as MeshInstance3D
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
		if inside.z > -0.95 or not rooms.visible:
			push_error("Could not enter style %d at %s" % [lot.style, inside])
			quit(1)
			return
		# Step away from the motion sensor so the leaf closes behind us.
		player.position = frame * Vector3(0, 0.06, -1.0)
		player.velocity = Vector3.ZERO
		for i in 78:
			await physics_frame
		if not rooms.visible:
			push_error("A closed door hid a room while the camera was inside")
			quit(1)
			return
		player.position = frame * Vector3(x, 0.06, -1.0)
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
		if outside.z < 2.5 or rooms.visible or player.get_world_3d().direct_space_state.intersect_ray(check).is_empty():
			push_error("Could not exit or close style %d at %s" % [lot.style, outside])
			quit(1)
			return
	print("Player entered and exited %d house styles" % tested.size())
	quit(0 if tested.size() == 4 else 1)
