extends SceneTree
## Run against generated shorelines with godot --headless --fixed-fps 60 -s res://tests/wildlife_shore.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _run() -> void:
	var wildlife := preload("res://scripts/world/wildlife.gd").new()
	_check(wildlife._has_pasture(Vector3(-16, 0, 16)), "Starting pasture must remain dry")
	var lake := {}
	for candidate in WorldGen.lakes_in_rect(Rect2(-2048, -2048, 4096, 4096)):
		var point: Vector2 = candidate.center
		if WorldGen.get_forest_weight(point.x, point.y) == 0.0:
			lake = candidate
			break
	var ocean_samples := 0
	for x in range(-4096, 4096, 128):
		for z in range(-4096, 4096, 128):
			if WorldGen.get_water_level(x, z) == WorldGen.SEA_LEVEL and WorldGen.get_forest_weight(x, z) == 0.0:
				ocean_samples += 1
				if wildlife._has_pasture(Vector3(x, 0, z)):
					_check(false, "Ocean floor accepted as pasture")
					break
	_check(ocean_samples > 0, "Expected ocean where the underlying biome is grassland")
	_check(not lake.is_empty(), "Expected a grassland lake")
	if not lake.is_empty():
		var center := Vector3(lake.center.x, lake.level, lake.center.y)
		_check(not wildlife._has_pasture(center), "Lake floor accepted as pasture")
		_check_approach(center, lake.radius)
	wildlife.free()
	print("Shoreline wildlife checks ", "FAILED" if _failed else "passed", ", ocean samples ", ocean_samples)
	quit(1 if _failed else 0)


func _check_approach(center: Vector3, radius: float) -> void:
	var player := preload("res://scenes/player/player.tscn").instantiate()
	var wolf := preload("res://scenes/characters/wild_wolf.tscn").instantiate()
	wolf.set_script(preload("res://scripts/dev/hostile_wolf.gd"))
	root.add_child(player)
	root.add_child(wolf)
	player.global_position = center
	wolf.global_position = center + Vector3.RIGHT * radius
	wolf.start(wolf.global_position, 7, player)
	_check(not wolf._valid_destination(center), "Wandering wolves must avoid a submerged goal")
	# Simulate an animal on a dry bank with a goal across the lake.
	wolf._goal = center - Vector3.RIGHT * radius
	wolf.state = &"walk"
	for i in 300:
		wolf._walk(0.25)
		if wolf.state != &"walk":
			break
	_check(wolf.state != &"walk" and WorldGen.get_water_depth(wolf.position.x, wolf.position.z) == 0.0,
			"Wandering animal walked into the lake")

	# A hostile wolf must stop or follow the bank, then resume the chase
	# after the player returns to dry land.
	wolf.global_position = center + Vector3.RIGHT * radius
	wolf.rotation.y = -PI / 2.0
	wolf._ground()
	for i in int(radius * 60):
		wolf._physics_process(1.0 / 60.0)
		if WorldGen.get_water_depth(wolf.position.x, wolf.position.z) > 0.0:
			_check(false, "Pursuing wolf entered lake at %s" % wolf.position)
			break
	var at_bank: Vector3 = wolf.position
	_check(at_bank.x < center.x + radius - 1.0, "Wolf never approached the player")
	player.global_position = at_bank + Vector3.RIGHT * 12.0
	for i in 150:
		wolf._physics_process(1.0 / 60.0)
	_check(wolf.position.x > at_bank.x + 1.0, "Wolf did not resume pursuit on land")
	wolf.free()
	player.free()
