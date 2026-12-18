extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://scripts/dev/game_benchmark.gd
## Append -- --forest to sprint from the preview glade into dense woodland.
## Measure completed engine iterations, including physics and player animation.
## Fixed simulation step runs as quickly as the headless backend permits.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var forest := "--forest" in OS.get_cmdline_user_args()
	change_scene_to_file("res://scenes/dev/forest.tscn" if forest else "res://scenes/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player") as CharacterBody3D
	await _settle()
	_report_loaded(player)
	await _measure("idle", player)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _measure("sprint", player)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	if forest:
		# Separate steady cost inside the woods from streaming across the glade.
		await _settle()
		_report_loaded(player)
		await _measure("woodland idle", player)
	quit()


func _settle() -> void:
	var world := current_scene.get_node("World")
	var terrain := world.get_node("Terrain") as TerrainStreamer
	var grass := world.get_node("Grass") as GrassField
	var vegetation := current_scene.get_node("Vegetation")
	var distant: DistantTrees = vegetation._distant
	for i in 120:
		await process_frame
	while terrain._ready_nodes.size() != terrain._desired.size() or not terrain._building.is_empty() \
			or not grass._building.is_empty() or not vegetation._chunks.is_empty() \
			or distant._tiles.size() != 49 or distant._task != -1 or not distant._waiting_for_terrain.is_empty():
		await process_frame
	for i in 10:
		await process_frame


func _report_loaded(player: CharacterBody3D) -> void:
	var world := current_scene.get_node("World")
	var trunks := 0
	var batches := 0
	for chunk: Node3D in world._chunk_roots.values():
		for node in chunk.get_children():
			if node is MultiMeshInstance3D:
				batches += 1
			elif node.name == &"VegetationCollision":
				for shape: CollisionShape3D in node.get_children():
					if shape.has_meta("chop"):
						trunks += 1
	var feet := player.global_position
	print("loaded at ", feet, " canopy=", WorldGen.get_canopy(feet.x, feet.z),
			" trunk_colliders=", trunks, " vegetation_batches=", batches,
			" nodes=", get_node_count(), " memory_MiB=", OS.get_static_memory_usage() / 1048576.0)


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
