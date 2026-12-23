extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/cave_sites.gd
## Exercise the same one-metre arrays and Jolt body used by streamed caves.

const Vegetation := preload("res://scripts/world/vegetation.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed:
		_failed = true
		push_error(message)


func _run() -> void:
	var original := WorldGen.world_seed
	for seed_value in [42, 918273, 1337]:
		WorldGen.world_seed = seed_value
		_survey()
	var world := preload("res://scenes/world/world.tscn").instantiate()
	world.set_process(false)
	world.set_physics_process(false)
	root.add_child(world)
	var plants := Vegetation.new()
	plants.world_path = world.get_path()
	root.add_child(plants)
	plants.set_process(false)
	while not plants._library.is_ready():
		await process_frame
	plants._snapshot_plant_info()
	for coord in [Vector2i(6, -6), Vector2i(-2, -11)]:
		var cave := CaveSites.site(coord)
		if cave.is_empty():
			_check(false, "Missing test site")
			break
		var center: Vector2 = cave.center
		_scatter(plants, coord, center)
		var origin := WorldGen.chunk_origin(coord)
		var heights := TerrainMesher.build_collision_heights(coord, 65)
		var shared := TerrainMesher.build_indices(64)
		var arrays := TerrainMesher.build_node_arrays(origin.x, origin.z, 64, 64, shared)
		_check(arrays[Mesh.ARRAY_INDEX].size() == shared.size() - 13 * 6 * 6, "Incorrect terrain opening")
		_streaming(coord, arrays)
		for i in heights.size():
			var vertex: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
			_check(vertex.is_finite(), "Invalid render vertex")
			if not is_nan(heights[i]):
				_check(is_equal_approx(heights[i], vertex.y), "Jolt and render grids diverged")
		world._add_collision_body(coord, heights)
		await physics_frame
		await physics_frame
		for z in range(-14, 2):
			for x in [-2.1, 0.0, 2.1]:
				var p := Vector3(center.x + x, 0, center.y + z + 0.5)
				var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60, p + Vector3.DOWN * 60, 1)
				var hit := root.world_3d.direct_space_state.intersect_ray(ray)
				_check(hit.is_empty() == (z >= -13 and z < 0), "Heightfield blocks tunnel or misses rim at %s" % p)
	plants.free()
	world.free()
	WorldGen.world_seed = original
	quit(int(_failed))


func _streaming(coord: Vector2i, arrays: Array) -> void:
	var world := preload("res://scripts/world/world.gd").new()
	world.content_radius = 0
	world._chunk_container = Node3D.new()
	world.add_child(world._chunk_container)
	var terrain := TerrainStreamer.new()
	world.add_child(terrain)
	terrain._ready()
	var key := Vector3i(coord.x, coord.y, 0)
	terrain._desired[key] = true
	terrain._finished[key] = arrays
	terrain._apply_finished_meshes()
	var leaf: MeshInstance3D = terrain._ready_nodes[key]
	var covered := leaf.mesh
	world._update_chunk_roots(coord)
	_check(leaf.mesh != covered, "Terrain blocks a loaded cave")
	world._update_chunk_roots(coord + Vector2i(3, 0))
	_check(leaf.mesh == covered, "Visible hole after cave unloaded")
	world.free()


func _survey() -> void:
	var counts := [0, 0]
	for x in range(-50, 50):
		for z in range(-50, 50):
			var coord := Vector2i(x, z)
			var cave := CaveSites.site(coord)
			if cave.is_empty():
				continue
			counts[int(cave.den)] += 1
			_check(CaveSites.site(coord) == cave, "Unstable cave selection")
			_check(RuinSites.site(coord).is_empty(), "Cave collides with ruin")
			var p: Vector2 = cave.center
			var h := WorldGen.get_height(p.x, p.y)
			_check(p == p.round(), "Threshold not on grid")
			_check(WorldGen.get_biome(p.x, p.y) == WorldGen.Biome.FOREST, "Non-forest entrance")
			for dx in range(-23, 24):
				for dz in range(23, 62):
					var ground := WorldGen.get_height(p.x + dx, p.y - dz)
					_check(ground > h - 4.8, "Exposed vault")
					_check(WorldGen.get_water_level_at_height(p.x + dx, p.y - dz, ground) == -INF, "Wet vault")
	print("Seed %d, %d ordinary caves and %d Oreic Dens" % [WorldGen.world_seed, counts[0], counts[1]])
	_check(counts[0] > 0 and counts[1] > 0, "Expected occupied and ordinary caves")


func _scatter(plants: Vegetation, coord: Vector2i, center: Vector2) -> void:
	var holder := {}
	plants._compute_chunk(coord, holder)
	var offset := Vector2(coord) * WorldGen.CHUNK_SIZE + Vector2.ONE * 32.0 - center
	for item in holder.items:
		if item.kind != "collision":
			_check_buffer(item.buffer, 12, offset)
	for x in 4:
		for z in 4:
			var tile := coord * 4 + Vector2i(x, z)
			var sedges := PackedFloat32Array()
			var grass := GrassField.build_tile_buffer(tile, 16.0, 8.0, sedges)
			for buffer in [grass, sedges]:
				_check_buffer(buffer, 16, Vector2(tile) * 16.0 - center)


func _check_buffer(buffer: PackedFloat32Array, stride: int, offset: Vector2) -> void:
	for i in range(0, buffer.size(), stride):
		var p := offset + Vector2(buffer[i + 3], buffer[i + 11])
		_check(absf(p.x) > 5 or p.y < -15 or p.y > 10, "Plant or rock across entrance at %s" % p)
