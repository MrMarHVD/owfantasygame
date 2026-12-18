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
	var first := _world.get_chunk_root(Vector2i.ZERO) as Node3D
	for i in 3:
		await process_frame
	_check(first == _world.get_chunk_root(Vector2i.ZERO), "Replaced a stationary content root")
	# The camera and player can move independently.
	_camera.position = Vector3(-1, 4, -1)
	await _settle()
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
			and _world._collision_tasks.is_empty() and distant._task == -1
			and distant._tiles.size() == 49 and distant._waiting_for_terrain.is_empty()):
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
		_check(grass._tile_distance(key) <= grass.radius + grass.tile_size, "Stale grass tile %s" % key)


func _check_chunks(loaded: Dictionary, center: Vector2i, radius: int) -> void:
	for coord: Vector2i in loaded:
		var offset := (coord - center).abs()
		_check(maxi(offset.x, offset.y) <= radius + 1, "Stale chunk %s" % coord)
	for z in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var coord := center + Vector2i(x, z)
			_check(is_instance_valid(loaded.get(coord)), "Missing chunk %s" % coord)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)
