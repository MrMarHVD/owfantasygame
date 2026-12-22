extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/crown_isle.gd
## Probe the assembled scene to catch overlaps between independent builders.

const Plan := preload("res://scripts/world/crown_plan.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	change_scene_to_file("res://scenes/dev/crown_isle.tscn")
	await scene_changed
	var scene := current_scene
	var player: CharacterBody3D = scene.player
	var space := player.get_world_3d().direct_space_state
	for i in scene.STATIONS.size():
		scene._visit(i)
		var at := player.position
		for frame in 28:
			await physics_frame
		_check(player.is_on_floor() and at.distance_to(player.position) < .4,
				"Unstable arrival at %s %s" % [scene.STATIONS[i], player.position])
		if scene.STATIONS[i] == "sand":
			# Use the default F3 crosshair before moving or adjusting the camera.
			var result := FighterSpawner.spawn(player, &"knight")
			var knight := get_first_node_in_group(&"faction_fighters") as FactionFighter
			_check(knight and knight.faction == &"knight" and absf(knight.global_position.y - 20) < .1,
					"Could not summon a knight on arena sand: " + result)
			FighterSpawner.clear(player)
	_check(absf(Plan.get_height(-415,-491) - 197.47) < .1, "Lost bluff overlook")
	for i in 8:
		var a := TAU * i / 8
		var outward := Vector3(cos(a),0,sin(a))
		var start := outward * Vector3(256,0,192) + Vector3.UP * 21
		for side: int in [-3,0,3]:
			var lane := start + outward.cross(Vector3.UP) * side
			var ray := PhysicsRayQueryParameters3D.create(lane - outward*4, lane + outward*135, 3)
			_check(space.intersect_ray(ray).is_empty(), "Gate %d blocked at %d" % [i,side])
		for r in range(0,177,4):
			var ground := start + outward*r
			_check(Plan.get_height(ground.x,ground.z) == 20, "Unlevel arena apron")
	for i in 48:
		var a := TAU * i / 48
		for r in [7, 39, 76, 110]:
			var p := Vector3((256+r)*cos(a), 26+15*floorf((r-3)/35.), (192+r)*sin(a))
			var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP, p-Vector3.UP, 2)
			_check(not space.intersect_ray(query).is_empty(), "Aisle %d landing %d missing" % [i,r])
	# Walk from outside the gate to test foot contact across both thresholds.
	scene._visit(1)
	player.position.z = 324
	player.rotate_camera(-player._camera_yaw,-player._camera_pitch)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for frame in 1620:
		await physics_frame
		if player.position.z < 188:
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_check(player.position.z < 188 and absf(player.position.y-20) < .1,
			"Could not walk through the south tunnel at %s" % player.position)
	player.position = Vector3(25,-1.4,736)
	player.velocity = Vector3.ZERO
	player.rotate_camera(0, deg_to_rad(-60) - player._camera_pitch)
	for frame in 24:
		await physics_frame
	_check(player.is_swimming and player.water_level == 0, "Sea level disagrees with swimming")
	var result := FighterSpawner.spawn(player, &"knight")
	_check(result == "Aim at dry ground" and not get_first_node_in_group(&"faction_fighters"),
			"Expected a submerged seabed to reject the summon: " + result)
	print("Crown Isle ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
