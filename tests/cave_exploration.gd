extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/cave_exploration.gd
## Walk through the terrain with real player input. Check normal exploration
## independently of the Oreic Den preview's observer and patrol overrides.

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player")
	var stream := current_scene.get_node("World/Caves")
	for coord in [Vector2i(-2, -11), Vector2i(6, -6)]:
		var site := CaveSites.site(coord)
		var start := CavePlan.origin(site)
		player.global_position = start + Vector3.BACK * 6
		player.global_position.y = WorldGen.get_height(start.x, start.z + 6) + 1.5
		player.velocity = Vector3.ZERO
		player._camera_yaw = 0.0
		for i in 80:
			await physics_frame
		var cave := stream.caves[coord] as OreicDen
		_check(stream.caves.size() == 1, "Previous cave did not unload")
		_check(is_instance_valid(cave.routine) == site.den, "Unexpected garrison")
		Input.action_press("move_forward")
		for i in 850:
			await physics_frame
			if (player.global_position - start).z < -29:
				break
		Input.action_release("move_forward")
		var here: Vector3 = player.global_position - start
		print(coord, " inside ", here)
		_check(here.z < -28 and absf(here.y + 10.0) < 0.2, "Blocked cave descent")
		if site.den:
			var spotted := false
			for i in 60:
				await physics_frame
				for resident in cave.routine._residents.values():
					if resident.body.target == player and resident.body.combatant.can_harm(player.combatant):
						spotted = true
			_check(spotted, "The garrison ignored a player in regular exploration")
		else:
			Input.action_press("move_back")
			for i in 850:
				await physics_frame
				if (player.global_position - start).z > 5.0:
					break
			Input.action_release("move_back")
			print(coord, " exited ", player.global_position - start)
			_check((player.global_position - start).z > 5.0, "Blocked cave ascent")
	quit(int(failed))
