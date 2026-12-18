extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://scripts/dev/game_benchmark.gd
## Measure completed engine iterations, including physics and player animation.
## Fixed simulation step runs as quickly as the headless backend permits.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var world := current_scene.get_node("World")
	var terrain := world.get_node("Terrain") as TerrainStreamer
	var grass := world.get_node("Grass") as GrassField
	var vegetation := current_scene.get_node("Vegetation")
	var distant: DistantTrees = vegetation._distant
	var player := current_scene.get_node("Player") as CharacterBody3D
	for i in 120:
		await process_frame
	while terrain._ready_nodes.size() != terrain._desired.size() or not terrain._building.is_empty() \
			or not grass._building.is_empty() or not vegetation._chunks.is_empty() \
			or distant._tiles.size() != 49 or distant._task != -1:
		await process_frame
	for i in 10:
		await process_frame
	print("start ", player.global_position)
	await _measure("idle", player)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _measure("sprint", player)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	quit()


func _measure(mode: String, player: CharacterBody3D) -> void:
	var samples: Array[int] = []
	var last := Time.get_ticks_usec()
	for i in 600:
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append(now - last)
		last = now
	samples.sort()
	print(mode, " loop_us n=600 p50=", samples[299], " p95=", samples[569], " p99=", samples[593],
		" max=", samples.back(), " feet=", player.global_position)
