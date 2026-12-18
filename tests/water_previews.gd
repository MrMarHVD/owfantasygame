extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/water_previews.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	await _visit("lake")
	await _visit("sea")
	print("Water previews ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)


func _visit(kind: String) -> void:
	change_scene_to_file("res://scenes/dev/%s.tscn" % kind)
	await scene_changed
	var player: CharacterBody3D = current_scene.get_node("Player")
	var spawn := player.global_position
	_check(WorldGen.get_water_depth(spawn.x, spawn.z) == 0.0, kind + " starts in water")
	await physics_frame
	var ground := PhysicsRayQueryParameters3D.create(spawn + Vector3.UP, spawn + Vector3.DOWN, 1)
	_check(not player.get_world_3d().direct_space_state.intersect_ray(ground).is_empty(),
			kind + " is missing terrain collision at spawn")

	# Let nearby trees and rock collision finish before walking to the water.
	var vegetation := current_scene.get_node("Vegetation")
	var world := current_scene.get_node("World")
	var deadline := Time.get_ticks_msec() + 20000
	while world._chunk_roots.size() < (2 * world.content_radius + 1) ** 2 or not vegetation._chunks.is_empty():
		if Time.get_ticks_msec() > deadline:
			_check(false, kind + " failed to settle vegetation")
			return
		await physics_frame
	for i in 30:
		await physics_frame
	_check(player.is_on_floor() and player.global_position.distance_to(spawn) < 0.2, kind + " spawn unstable")
	var arm: SpringArm3D = player.spring_arm
	_check(arm.get_hit_length() >= arm.spring_length - 0.1, kind + " camera obstructed")
	var camera := root.get_camera_3d()
	var forward := -camera.global_basis.z
	forward.y = 0
	forward = forward.normalized()
	for degrees in [-25, 0, 25]:
		var view := spawn + forward.rotated(Vector3.UP, deg_to_rad(degrees)) * 24.0
		_check(WorldGen.get_water_depth(view.x, view.z) > 2.0, kind + " camera faces away from open water")
		view.y = WorldGen.get_water_level(view.x, view.z)
		if not view.is_finite():
			continue
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, view, 1 | 2)
		_check(camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),
				kind + " view obstructed at %d degrees" % degrees)

	Input.action_press("move_forward")
	var depth := 0.0
	for i in 720:
		await physics_frame
		var point := player.global_position
		depth = WorldGen.get_water_depth(point.x, point.z)
		if depth >= 2.0:
			break
	Input.action_release("move_forward")
	_check(depth >= 2.0, kind + " route blocked before deep water")
	var position := player.global_position
	var water := WorldGen.get_water_level(position.x, position.z)
	_check(water == WorldGen.SEA_LEVEL if kind == "sea" else water > WorldGen.SEA_LEVEL,
			kind + " leads into the wrong body of water")
	print(kind, " spawn ", spawn, " deep water at ", position, " depth ", depth)

	Input.action_press("rematch")
	for i in 4:
		await physics_frame
	Input.action_release("rematch")
	_check(current_scene != null and not is_instance_valid(player), kind + " rematch failed")
	if current_scene:
		var reset: Node3D = current_scene.get_node("Player")
		_check(reset.global_position.distance_to(spawn) < 0.2, kind + " rematch missed spawn")
