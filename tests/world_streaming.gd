extends SceneTree
## Exercise real worker queues at rest, across chunk edges and during
## teleports. Run with godot --headless --path . -s res://tests/world_streaming.gd

var _world := preload("res://scenes/world/world.tscn").instantiate()
var _vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
var _camera := Camera3D.new()
var _player := Node3D.new()
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_camera)
	_camera.make_current()
	root.add_child(_player)
	_player.add_to_group("player")
	root.add_child(_world)
	_vegetation.world_path = NodePath("../World")
	root.add_child(_vegetation)
	await _settle()
	_check_lod_ranges()
	_check_foliage_distance()
	var first := _world.get_chunk_root(Vector2i.ZERO) as Node3D
	for i in 3:
		await process_frame
	_check(first == _world.get_chunk_root(Vector2i.ZERO), "Replaced a stationary content root")
	# The camera and player can move independently.
	var grass: GrassField = _world.get_node("Grass")
	var tile: GrassField.Tile = grass._tiles[Vector2i.ZERO]
	var clumps := tile.clumps
	_check_cells(grass, tile)
	_camera.position.x = -16.0
	await _settle()
	_check(tile.multimesh.mesh == grass._low_mesh and tile.multimesh.buffer == clumps, "Low LOD changed grass placement")
	_check_grass_transitions(grass, tile)
	_camera.position = Vector3(-1, 4, -1)
	await _settle()
	_check_cells(grass, tile)
	for i in 40:
		_camera.position.x += 0.4 if i < 20 else -0.4
		await _settle()
	_player.position = Vector3(-65, 0, 65)
	await _settle()
	# Leave with jobs in flight, then return to the original location.
	for point in [Vector3(575, 8, 320), Vector3(-513, 15, 127), Vector3.ZERO]:
		_camera.position = point
		_player.position = point
		await process_frame
	await _settle()
	_world.content_radius = 1
	_world.collision_radius = 0
	_world.get_node("Grass").radius = 39.0
	await _settle()
	print("World streaming failures: ", _failures)
	quit(1 if _failures else 0)


func _check_foliage_distance() -> void:
	var grass: GrassField = _world.get_node("Grass")
	var material := grass.material as ShaderMaterial
	_check(grass.radius >= 144.0 and material.get_shader_parameter("fade_end") >= 142.0
			and material.get_shader_parameter("fade_start") >= 106.0,
			"Grass stream or shader ends too early")
	_check(grass.density_at(24.0) == 1.0 and grass.density_at(32.0) > 0.85
			and material.get_shader_parameter("density_falloff_start") >= 24.0, "Nearby grass thins too soon")
	_check(is_equal_approx(grass.density_at(100.0), grass.far_density_fraction), "Grass missing in outer ring")
	_check(_world.content_radius == 3 and _world.collision_radius == 1, "Unexpected extra content or collision")
	var trees: DistantTrees = _vegetation._distant
	for axis in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var key: Vector2i = trees._center + axis * ceili(1400.0 / DistantTrees.TILE_SIZE)
		var tile := trees._tiles.get(key) as MultiMeshInstance3D
		_check(tile and tile.get_instance_shader_parameter("lod_fade_range").w >= 1400.0, "Missing distant tree ring")
	var beyond_content := false
	for tile: Node3D in _vegetation._shrubs._tiles.values():
		for batch: ForestBatch in tile.get_children():
			for index in batch._selected:
				var point := batch.global_position + batch._roots[index]
				var d := _camera.position.distance_to(point)
				if d > 480.0 and d < 520.0 and not _world.get_chunk_root(WorldGen.chunk_coord_for(point)):
					beyond_content = true
	_check(beyond_content, "No distant shrubs outside interactive chunks")


func _check_cells(grass: GrassField, tile: GrassField.Tile) -> void:
	var rows := {}
	var layer := tile
	while layer:
		for i in range(0, layer.clumps.size(), GrassField.FLOATS_PER_INSTANCE):
			rows[layer.clumps[i + 14]] = layer.clumps.slice(i, i + GrassField.FLOATS_PER_INSTANCE)
		layer = layer.understory
	var levels := {}
	for cell in tile.cells:
		levels[cell.lod_level] = true
		var buffer := cell.multimesh.buffer
		for i in range(0, buffer.size(), GrassField.FLOATS_PER_INSTANCE):
			var rank := buffer[i + 14]
			_check(rows.get(rank) == buffer.slice(i, i + GrassField.FLOATS_PER_INSTANCE), "Grass transform changed")
			rows.erase(rank)
	_check(rows.is_empty() and levels.has(0) and levels.has(2), "Expected all grass and multiple detail levels")


## All layers share a mesh level and density, but not the same rank distribution.
func _check_grass_transitions(grass: GrassField, tile: GrassField.Tile) -> void:
	_check(tile.understory != null, "Expected mixed grass at the origin")
	var original := grass.far_density_fraction
	# Near mesh changes at full density, then density changes on the far mesh.
	_check_grass_layer_counts(grass, tile, 8.0, 1)
	_check_grass_layer_counts(grass, tile, 16.0, 2)
	_check_grass_layer_counts(grass, tile, 40.0, 2)
	_check_grass_layer_counts(grass, tile, 80.0, 2)
	grass.far_density_fraction = 0.5
	_check_grass_layer_counts(grass, tile, 80.0, 2)
	_check_grass_layer_counts(grass, tile, grass.radius, 2)
	_check_grass_layer_counts(grass, tile, 80.0, 2)
	grass.far_density_fraction = original
	_check_grass_layer_counts(grass, tile, 0.0, 0)


func _check_grass_layer_counts(grass: GrassField, tile: GrassField.Tile, distance: float, level: int) -> void:
	grass._set_lod(tile, distance)
	var density := grass.density_at(maxf(0.0, distance - GrassField.LOD_STEP))
	while tile:
		var count := 0
		for i in range(14, tile.clumps.size(), GrassField.FLOATS_PER_INSTANCE):
			if density > 0.0 and tile.clumps[i] <= density:
				count += 1
		_check(tile.multimesh.mesh == tile.meshes[level], "Wrong grass mesh at %s m" % distance)
		_check(tile.multimesh.visible_instance_count == count, "Wrong grass density at %s m" % distance)
		tile = tile.understory


func _settle() -> void:
	var terrain: TerrainStreamer = _world.get_node("Terrain")
	var grass: GrassField = _world.get_node("Grass")
	var distant: DistantTrees = _vegetation._distant
	var deadline := Time.get_ticks_msec() + 20000
	# Allow the scene nodes to process the new positions before polling.
	await process_frame
	await process_frame
	while not (terrain._building.is_empty() and terrain._desired_queue.is_empty() and terrain._finished.is_empty()
			and grass._building.is_empty() and grass._tiles_current and _vegetation._chunks.is_empty()
			and _world._collision_tasks.is_empty() and distant.is_settled() and _vegetation._shrubs.is_settled()):
		if Time.get_ticks_msec() > deadline:
			_check(false, "Streaming did not settle at %s" % _camera.position)
			return
		await process_frame
	await process_frame
	_check(terrain._desired.size() == terrain._ready_nodes.size(), "Unexpected terrain coverage")
	for key in terrain._desired:
		_check(terrain._ready_nodes.has(key), "Missing terrain %s" % key)
	var center := WorldGen.chunk_coord_for(_player.position)
	_check_chunks(_world._chunk_roots, center, _world.content_radius)
	_check_chunks(_world._collision_bodies, center, _world.collision_radius)
	for tile: MultiMeshInstance3D in distant._tiles.values():
		_check(tile.visible, "Distant trees still hidden")
	var coord := Vector2i(floori(_camera.position.x / grass.tile_size), floori(_camera.position.z / grass.tile_size))
	var reach := ceili(grass.radius / grass.tile_size) + 1
	for z in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var key := coord + Vector2i(x, z)
			if grass._tile_distance(key) <= grass.radius:
				_check(grass._tiles.has(key), "Missing grass tile %s" % key)
	for key: Vector2i in grass._tiles:
		var distance := grass._tile_distance(key)
		_check(distance <= grass.radius + grass.tile_size, "Stale grass tile %s" % key)
		var layer: GrassField.Tile = grass._tiles[key]
		if not layer.cells.is_empty():
			for cell in layer.cells:
				_check_density(grass, cell, grass._cell_distance(cell))
			continue
		while layer:
			_check_density(grass, layer, distance)
			layer = layer.understory


## The submitted prefix must include every rank the shader can display.
## Allow the half-metre refresh margin plus motion since the last update.
func _check_density(grass: GrassField, layer: GrassField.Tile, distance: float) -> void:
	var batch := layer.multimesh
	var count := batch.visible_instance_count
	var limit := grass.density_at(maxf(0.0, distance - 2.0 * GrassField.LOD_STEP - 0.001))
	if count > 0:
		var last := layer.clumps[(count - 1) * GrassField.FLOATS_PER_INSTANCE + 14]
		_check(limit > 0.0 and last <= limit, "Unnecessary grass beyond shader range")
	if count < batch.instance_count:
		var next := layer.clumps[count * GrassField.FLOATS_PER_INSTANCE + 14]
		_check(next >= grass.density_at(distance), "Grass culled before shader fade")



func _check_chunks(loaded: Dictionary, center: Vector2i, radius: int) -> void:
	for coord: Vector2i in loaded:
		var offset := (coord - center).abs()
		_check(maxi(offset.x, offset.y) <= radius + 1, "Stale chunk %s" % coord)
	for z in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var coord := center + Vector2i(x, z)
			_check(is_instance_valid(loaded.get(coord)), "Missing chunk %s" % coord)


## A batch can be culled only if every root is outside the shader fade
## interval. Check both endpoints for every approach direction by bounding
## the difference between camera-to-centre and camera-to-root distances.
func _check_lod_ranges() -> void:
	var batches := 0
	for chunk: Node3D in _world._chunk_roots.values():
		for node in chunk.get_children():
			if not node is MultiMeshInstance3D:
				continue
			var fade: Variant = node.get_instance_shader_parameter("lod_fade_range")
			if fade == null:
				continue
			batches += 1
			var mm: MultiMesh = node.multimesh
			var data := mm.buffer
			var bounds := AABB()
			var roots := PackedVector3Array()
			for i in range(0, data.size(), 12):
				var t := Transform3D(Vector3(data[i], data[i + 4], data[i + 8]),
					Vector3(data[i + 1], data[i + 5], data[i + 9]),
					Vector3(data[i + 2], data[i + 6], data[i + 10]),
					Vector3(data[i + 3], data[i + 7], data[i + 11]))
				var box := t * mm.mesh.get_aabb()
				bounds = box if i == 0 else bounds.merge(box)
				roots.append(t.origin)
			for point in roots:
				var reach := point.distance_to(bounds.get_center())
				_check(node.visibility_range_begin <= maxf(0.0, fade.x - reach), "Early fade-in cull")
				_check(node.visibility_range_end >= fade.w + reach, "Early fade-out cull")
	_check(batches > 0, "No plant ranges checked")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
