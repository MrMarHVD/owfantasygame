extends SceneTree
## Walk the pass with normal player input, including the terrain/cobbles seam.
## godot --headless --fixed-fps 60 -s res://tests/highroad.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := preload("res://scenes/dev/highroad.tscn").instantiate()
	root.add_child(scene)
	var player: CharacterBody3D = scene.player
	if scene.town.city.plan.houses.size() < 30 or scene.get_node("Forest").tree_count < 400:
		push_error("Incomplete town or forest")
		quit(1)
		return
	# A misplaced cap can stretch hundreds of metres without changing collision.
	for mesh: MeshInstance3D in scene.get_node("Walls").find_children("*", "MeshInstance3D", true, false):
		if mesh.get_aabb().get_longest_axis_size() > 20.0:
			push_error("Roadside mesh extends outside its wall section " + mesh.name)
			quit(1)
			return
	for index in range(scene.VIEWS.size() - 1, -1, -1):
		var key := InputEventKey.new()
		key.keycode = KEY_F1 + index
		key.pressed = true
		scene._unhandled_key_input(key)
		for i in 24:
			await physics_frame
		var view: Vector4 = scene.VIEWS[index]
		var facing: Vector3 = -player.camera.global_basis.z
		var direction := Vector2(view.y - player.position.x, view.z - player.position.z).normalized()
		if not player.is_on_floor() or absf(player.position.z - view.x) > 0.1 \
				or Vector2(facing.x, facing.z).normalized().dot(direction) < 0.99:
			push_error("View %d failed at %s" % [index + 1, player.position])
			quit(1)
			return
	var worst_step := 0.0
	var last_y := player.position.y
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 5400:
		var p := player.position
		if p.z <= 10.0:
			break
		var yaw := atan2(p.x - HighroadPlan.road_x(p.z - 2.0), 2.0)
		player.rotate_camera(angle_difference(player._camera_yaw, yaw), 0.0)
		await physics_frame
		worst_step = maxf(worst_step, absf(player.position.y - last_y))
		last_y = player.position.y
	Input.action_release("sprint")
	Input.action_release("move_forward")
	if player.position.z > 10.0 or worst_step > 0.14:
		push_error("Pass traversal failed at %s, largest height change %.3f" % [player.position, worst_step])
		quit(1)
		return
	print("All six views grounded. Reached the square at %s, largest height change %.3f m." % [player.position, worst_step])
	quit(0)
