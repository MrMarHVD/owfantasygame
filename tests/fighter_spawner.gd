extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/fighter_spawner.gd

class Observer extends CharacterBody3D:
	var creative_mode := false

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _box(parent: Node3D, at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var player := Observer.new()
	stage.add_child(player)
	var camera := Camera3D.new()
	player.add_child(camera)
	camera.position = Vector3(0, 1.6, 0)
	var ground := _box(stage, Vector3.DOWN, Vector3(130, 2, 130), 1)
	await physics_frame
	await physics_frame
	FighterSpawner.spawn(player, &"knight")
	player.creative_mode = true
	FighterSpawner.spawn(player, &"wolf")
	_check(not stage.has_node("CreativeFighters"), "Only creative mode and known factions can spawn")

	paused = true
	var result := FighterSpawner.spawn(player, &"knight")
	var host: Node = stage.get_node("CreativeFighters")
	_check(host.get_child_count() == 1, "Level aim in paused inventory should still spawn: " + result)
	if not host.get_child_count():
		quit(1)
		return
	var knight: CharacterBody3D = host.get_child(0)
	_check(knight.position.distance_to(Vector3(0, 0, -7)) < 0.15, "Level aim projects ahead")
	_check(knight.faction == &"knight" and knight.get_meta("inventory").quantity("longsword") == 1,
			"Knight was created with equipment")
	FighterSpawner.spawn(player, &"skeleton")
	_check(host.get_child_count() == 2, "Consecutive commands on one spot should form a group")
	if host.get_child_count() == 2:
		var other: CharacterBody3D = host.get_child(1)
		_check(other.position.distance_to(knight.position) > 1.5, "Commands cannot overlap")
		_check(other.faction == &"skeleton" and knight.fighter_seed != other.fighter_seed,
				"Consecutive summons use distinct seeds")
	FighterSpawner.clear(player)
	await process_frame
	_check(host.get_child_count() == 0, "Clear removes both factions while paused")
	# Keep the group paused and aim at distinct points on a 7 m ring.
	const GROUP_SIZE := 32
	for i in GROUP_SIZE:
		camera.rotation.y = TAU * i / (GROUP_SIZE + 1)
		FighterSpawner.spawn(player, &"skeleton")
	await process_frame
	_check(host.get_child_count() == GROUP_SIZE, "All 32 living fighters should coexist")
	var fallen: CharacterBody3D = host.get_child(0)
	fallen.combatant.action = &"death"
	camera.rotation.y = -TAU / (GROUP_SIZE + 1)
	FighterSpawner.spawn(player, &"knight")
	await process_frame
	_check(is_instance_valid(fallen) and host.get_child_count() == GROUP_SIZE + 1,
			"Spawning another fighter should preserve fallen warriors")
	FighterSpawner.clear(player)
	camera.rotation.y = 0.0
	await process_frame
	_check(host.get_child_count() == 0, "Clear removes the entire group including fallen warriors")
	paused = false

	var wall := _box(stage, Vector3(0, 1.5, -3), Vector3(8, 3, 1), 2)
	await physics_frame
	await physics_frame
	FighterSpawner.spawn(player, &"knight")
	_check(host.get_child_count() == 0, "Aiming into a wall cannot spawn behind it")
	wall.queue_free()
	camera.rotation.x = deg_to_rad(40)
	await physics_frame
	FighterSpawner.spawn(player, &"knight")
	_check(host.get_child_count() == 0, "Aiming at sky should give feedback only")

	player.position.y = 75.0
	camera.position = Vector3(0.45, 2.4, 3.4)
	var target := Vector3(-5.0, 0, -15.0)
	camera.look_at(target)
	result = FighterSpawner.spawn(player, &"knight")
	_check(host.get_child_count() == 1, "Can place from above: " + result)
	if host.get_child_count():
		_check(host.get_child(0).position.distance_to(target) < 0.15, "Uses actual shoulder crosshair")
	for i in 22:
		await physics_frame
	_check(host.get_child_count() == 1, "Flying vertically should preserve combat")
	player.position.x += 80.0
	for i in 22:
		await physics_frame
	_check(host.get_child_count() == 0, "Distant actors should leave with terrain collision")

	var lake: Vector2 = WorldGen.lakes_in_rect(Rect2(-1000, -1000, 2000, 2000))[0].center
	ground.position = Vector3(lake.x, -1, lake.y)
	player.position = Vector3(lake.x, 0, lake.y)
	camera.position = Vector3(0, 1.6, 0)
	camera.rotation = Vector3(-0.8, 0, 0)
	await physics_frame
	await physics_frame
	result = FighterSpawner.spawn(player, &"knight")
	_check(host.get_child_count() == 0 and result.contains("dry"), "Lake bed should reject placement")
	print("Creative fighter placement ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
