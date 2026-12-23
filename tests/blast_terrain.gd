extends SceneTree
## Real heightfield, grass and worker round trip at a four-way chunk seam.

const Profile := preload("res://scripts/world/blast_crater.gd")
var _world := preload("res://scenes/world/world.tscn").instantiate()
var _terrain: TerrainStreamer = _world.get_node("Terrain")
var _grass: GrassField = _world.get_node("Grass")
var _player := Node3D.new()
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_player)
	_player.add_to_group("player")
	_terrain.max_level = 0
	_terrain.view_distance = 48.0
	_grass.radius = 20.0
	_world.content_radius = 0
	root.add_child(_world)
	await _settle()
	var point := Vector3(0, WorldGen.get_height(0, 0), 0)
	_check(_world.is_in_group(&"blast_terrain"), "World not registered")
	_check(not _world.excavate(point + Vector3.UP * 4.0, 4.0), "Air hit modified terrain")
	_check(_world.excavate(point, 4.0), "Ground hit rejected")
	await physics_frame
	await physics_frame
	_check_seam()
	var floor_point := point - Vector3.UP * Profile.depth(Vector2.ZERO, 4.0)
	_check(_world.excavate(floor_point, 4.0), "Repeat on the crater floor rejected")
	_check_seam()
	_player.position.x = 384.0
	await _settle()
	_check(not _terrain._ready_nodes.has(Vector3i.ZERO), "Original mesh did not unload")
	_check(not _world._collision_bodies.has(Vector2i.ZERO), "Original collider did not unload")
	_player.position = Vector3.ZERO
	await _settle()
	_check_seam()
	print("Streamed crater failures: ", _errors)
	quit(1 if _errors else 0)


func _settle() -> void:
	await process_frame
	await process_frame
	var until := Time.get_ticks_msec() + 10000
	while not (_terrain._building.is_empty() and _terrain._desired_queue.is_empty()
			and _terrain._finished.is_empty() and _grass._tiles_current and _world._collision_tasks.is_empty()):
		if Time.get_ticks_msec() > until:
			_check(false, "Streaming timeout")
			return
		await process_frame
	await physics_frame
	await physics_frame


func _check_seam() -> void:
	var seam := {}
	for x in [-1, 0]:
		for z in [-1, 0]:
			var coord := Vector2i(x, z)
			var mesh: Mesh = _terrain._ready_nodes[Vector3i(x, z, 0)].mesh
			var arrays := mesh.surface_get_arrays(0)
			var body: StaticBody3D = _world._collision_bodies[coord]
			var data: PackedFloat32Array = body.get_child(0).shape.map_data
			for i in 7:
				for j in 7:
					var p := Vector2i(i if x == 0 else -i, j if z == 0 else -j)
					var local := p - coord * 64
					var index := local.y * 65 + local.x
					var expected := WorldGen.get_height(p.x, p.y) - Profile.depth(Vector2(p), 4.0)
					var vertex: Vector3 = arrays[Mesh.ARRAY_VERTEX][index]
					var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][index]
					_check(absf(vertex.y - expected) < 0.001 and absf(data[index] - expected) < 0.001, "Height mismatch at %s" % p)
					if p == Vector2i.ZERO:
						_check(arrays[Mesh.ARRAY_COLOR][index].g > 0.95, "Missing bare soil")
					if seam.has(p):
						_check(normal.is_equal_approx(seam[p]), "Normal mismatch at %s" % p)
					seam[p] = normal
					var ray := Vector3(p.x + (0.002 if x == 0 else -0.002), expected, p.y + (0.002 if z == 0 else -0.002))
					var query := PhysicsRayQueryParameters3D.create(ray + Vector3.UP * 3.0, ray - Vector3.UP * 3.0, 1)
					var hit: Dictionary = _world.get_world_3d().direct_space_state.intersect_ray(query)
					_check(not hit.is_empty() and absf(hit.position.y - expected) < 0.01, "Physics mismatch at %s" % p)
					if i <= 2 and j <= 2:
						_check_diagonal(arrays, local + coord, coord)
			var tile: GrassField.Tile = _grass._tiles[coord]
			for cell in tile.cells:
				_check_roots(cell, coord)
			while tile:
				_check_roots(tile, coord)
				tile = tile.understory


## Sample the diagonal between grid points. Equal corner heights alone
## don't guarantee that the visible floor agrees with physics.
func _check_diagonal(arrays: Array, local: Vector2i, coord: Vector2i) -> void:
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var slot := (local.y * 64 + local.x) * 6
	var diagonal := (vertices[indices[slot + 1]] + vertices[indices[slot + 2]]) * 0.5
	var ray := diagonal + WorldGen.chunk_origin(coord)
	_check(absf(diagonal.x - local.x - 0.5) < 0.001 and absf(diagonal.z - local.y - 0.5) < 0.001, "Wrong diagonal")
	var query := PhysicsRayQueryParameters3D.create(ray + Vector3.UP, ray - Vector3.UP, 1)
	var hit: Dictionary = _world.get_world_3d().direct_space_state.intersect_ray(query)
	_check(not hit.is_empty() and absf(hit.position.y - ray.y) < 0.001, "Physics misses the crater face")


func _check_roots(tile: GrassField.Tile, coord: Vector2i) -> void:
	for i in range(0, tile.clumps.size(), GrassField.FLOATS_PER_INSTANCE):
		var root_xz := Vector2(coord) * _grass.tile_size + Vector2(tile.clumps[i + 3], tile.clumps[i + 11])
		_check(root_xz.length() >= 4.2, "Floating grass")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_errors += 1
		if _errors <= 10:
			push_error(message)
