extends SceneTree
## Serial worker microbenchmark and deterministic world fingerprints.
## Run this same script on both revisions using the same Godot build.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := preload("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	var vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
	vegetation.world_path = NodePath("../World")
	root.add_child(vegetation)
	vegetation.set_process(false)
	world.set_process(false)
	while not vegetation._library.is_ready():
		await process_frame
	vegetation._snapshot_plant_info()
	var indices := TerrainMesher.build_indices(64)
	for workload in ["terrain", "collision", "grass", "vegetation"]:
		var checksum := HashingContext.new()
		checksum.start(HashingContext.HASH_SHA256)
		var total := 0
		for z in range(-2, 3):
			for x in range(-2, 3):
				var coord := Vector2i(x, z)
				var result: Variant
				var start := Time.get_ticks_usec()
				match workload:
					"terrain":
						var size := float(64 << (x + 2))
						result = TerrainMesher.build_node_arrays(x * size, z * size, size, 64, indices)
					"collision":
						result = TerrainMesher.build_collision_heights(coord, 65)
					"grass":
						result = GrassField.build_tile_buffer(coord, 16.0, 8.0)
					"vegetation":
						result = {}
						vegetation._compute_chunk(coord, result)
				total += Time.get_ticks_usec() - start
				if workload == "vegetation":
					# Compare placement, mesh buffers and collision, excluding cull metadata.
					for item: Dictionary in result.items:
						item.erase("reach")
				checksum.update(var_to_bytes(result))
		print(workload, " n=25 total_ms=", total / 1000.0, " sha256=", checksum.finish().hex_encode())
	quit()
