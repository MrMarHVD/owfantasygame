extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/forest_preview.gd

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _run() -> void:
	change_scene_to_file("res://scenes/dev/forest.tscn")
	await scene_changed
	var player: CharacterBody3D = current_scene.get_node("Player")
	var world := current_scene.get_node("World")
	var spawn := player.global_position
	var coord := WorldGen.chunk_coord_for(spawn)
	_check(WorldGen.get_biome(spawn.x, spawn.z) == WorldGen.Biome.FOREST, "Expected forest")
	_check(WorldGen.get_clearing_weight(spawn.x, spawn.z) > 0.9, "Expected a clearing")
	await physics_frame
	var space := player.get_world_3d().direct_space_state
	var floor_ray := PhysicsRayQueryParameters3D.create(spawn + Vector3.UP, spawn + Vector3.DOWN, 1)
	_check(not space.intersect_ray(floor_ray).is_empty(), "Missing spawn terrain on first tick")

	var props: StaticBody3D
	for i in 1200:
		await physics_frame
		var chunk: Node3D = world.get_chunk_root(coord)
		if chunk:
			props = chunk.get_node_or_null("VegetationCollision")
			if props:
				break
	if not props:
		push_error("No vegetation collision in spawn chunk")
		quit(1)
		return

	for i in 30:
		await physics_frame
	_check(player.is_on_floor() and player.global_position.distance_to(spawn) < 0.2, "Unstable spawn")
	var arm: SpringArm3D = player.spring_arm
	_check(arm.get_hit_length() > arm.spring_length - 0.1, "Obstructed camera")
	var camera := root.get_camera_3d()
	var trees := 0
	var rocks := 0
	for shape: CollisionShape3D in props.get_children():
		var target := shape.global_position
		if shape.shape is CylinderShape3D:
			# Check the lower trunk even if the crown extends above the screen.
			target.y += 1.5 - shape.shape.height * 0.5
			if camera.is_position_in_frustum(target):
				trees += 1
		elif target.distance_to(spawn) < 15.0:
			target = shape.to_global(shape.shape.get_debug_mesh().get_aabb().get_center())
			var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target, 3)
			var hit := space.intersect_ray(ray)
			if not camera.is_position_in_frustum(target) or hit.get("collider") != props:
				continue
			if props.shape_owner_get_owner(props.shape_find_owner(hit["shape"])) == shape:
				rocks += 1
	print("Forest spawn ", spawn, " in-frustum trunks ", trees, " nearby rocks ", rocks, " arm ", arm.get_hit_length())
	_check(trees >= 5 and rocks > 0, "Opening view should frame a rocky clearing and trees")

	Input.action_press("move_forward")
	for i in 48:
		await physics_frame
	Input.action_release("move_forward")
	_check(player.global_position.z > spawn.z + 2.0 and player.is_on_floor(), "Blocked path into clearing")
	print("Forest preview ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
