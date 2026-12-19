extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://scripts/dev/game_benchmark.gd
## Append -- --forest to sprint from the preview glade into dense woodland.
## Append -- --den to fly over an occupied cave in the main scene.
## Measure completed engine iterations, including physics and player animation.
## Fixed simulation step runs as quickly as the headless backend permits.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var forest := "--forest" in args
	var den := "--den" in args
	if forest and den:
		push_error("Choose one benchmark route, --forest or --den")
		quit(1)
		return
	print("Game loop elapsed time, display=", DisplayServer.get_name(), " seed=", WorldGen.world_seed)
	change_scene_to_file("res://scenes/dev/forest.tscn" if forest else "res://scenes/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player") as CharacterBody3D
	var mouth := Vector3.ZERO
	if den:
		var site := preload("res://scripts/dev/oreic_den.gd").select_site(true, 1)
		if site.is_empty():
			push_error("No occupied cave for the den benchmark")
			quit(1)
			return
		# Use ordinary creative flight. Cross the streaming boundary and
		# the patrol activation radius without the preview's overrides.
		mouth = CavePlan.origin(site)
		player.global_position = mouth + Vector3(0, 48, 225)
		player.creative_mode = true
		player._camera_yaw = 0.0
		player.start_flight()
		print("Den mouth=", mouth)
	await _settle()
	_report_loaded(player)
	await _measure("idle", player)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _measure("den flight" if den else "sprint", player)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	if den:
		var caves := current_scene.get_node("World/Caves")
		var cave := caves.caves.get(WorldGen.chunk_coord_for(mouth)) as OreicDen
		if not cave or not cave.routine or not cave.routine.can_process():
			push_error("Flight missed the active den. Run with --fixed-fps 60.")
			quit(1)
			return
		print("Den active, residents=", cave.residents.get_child_count())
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
	var map := current_scene.get_node("Player/Inventory/Map")
	for i in 120:
		await process_frame
	while terrain._ready_nodes.size() != terrain._desired.size() or not terrain._building.is_empty() \
			or not grass._tiles_current or not world._collision_tasks.is_empty() \
			or map._atlas.has_pending() or not vegetation._chunks.is_empty() \
			or not distant.is_settled() or not vegetation._shrubs.is_settled():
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
	var first_tick := Engine.get_physics_frames()
	var last := Time.get_ticks_usec()
	var start := last
	for i in 600:
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append(now - last)
		last = now
	var physics_steps := Engine.get_physics_frames() - first_tick
	var worst_step := samples.find(samples.max()) + 1
	samples.sort()
	print(mode, " loop_us n=600 p50=", samples[299], " p95=", samples[569], " p99=", samples[593],
		" max=", samples.back(), " feet=", player.global_position,
		" mean=", (last - start) / float(samples.size()), " worst_step=", worst_step, " physics_steps=", physics_steps)
