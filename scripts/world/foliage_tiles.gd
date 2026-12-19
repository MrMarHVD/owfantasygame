extends RefCounted
## Camera-centred tiles for distant foliage. Each layer has its own worker
## and range, independent of terrain, collisions and interactive chunks.

const TILE_CHUNKS := 4
const TILE_SIZE := TILE_CHUNKS * WorldGen.CHUNK_SIZE

var _tiles := {}
## Hidden tiles can be restored without repeating placement or uploading buffers.
## Keep only the strip reachable by reversing a single boundary crossing.
var _spares: Dictionary[Vector2i, Node3D] = {}
## Newly built and restored batches must wait for terrain before appearing.
var _waiting_for_terrain := {}
var _pending: Array[Vector2i] = []
var _center := Vector2i.MAX
var _task := -1
var _active: Vector2i
var _result := {}


func stop() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func tile_for(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / TILE_SIZE), floori(point.z / TILE_SIZE))


func stream(parent: Node3D, terrain: TerrainStreamer, camera: Vector3,
		end: float, build: Callable, finish: Callable) -> void:
	var center := tile_for(camera)
	if center != _center:
		# Retain only on an adjacent crossing. Teleports should release the
		# old neighbourhood immediately, including any previously parked strip.
		var adjacent := _center != Vector2i.MAX and center.distance_squared_to(_center) <= 2
		_center = center
		var radius := ceili(end / TILE_SIZE)
		for tile: Vector2i in _tiles.keys():
			if not _in_range(tile, end):
				if adjacent:
					_tiles[tile].visible = false
					_spares[tile] = _tiles[tile]
				else:
					_tiles[tile].queue_free()
				_tiles.erase(tile)
				_waiting_for_terrain.erase(tile)
		for tile: Vector2i in _spares.keys():
			if _in_range(tile, end):
				_tiles[tile] = _spares[tile]
				_waiting_for_terrain[tile] = true
				_spares.erase(tile)
			elif not adjacent or not _in_range(tile, end, 1):
				_spares[tile].queue_free()
				_spares.erase(tile)
		_pending.clear()
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var tile := center + Vector2i(x, y)
				if _in_range(tile, end) and not _tiles.has(tile) and (_task < 0 or tile != _active):
					_pending.append(tile)
		_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.distance_squared_to(center) < b.distance_squared_to(center))
	# Terrain tiles can take longer than tree placement at startup. Once shown,
	# the streamer retains their ground until replacement meshes are ready.
	for tile: Vector2i in _waiting_for_terrain.keys():
		var footprint := Rect2(Vector2(tile) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
		if terrain.has_terrain_for(footprint):
			_tiles[tile].visible = true
			_waiting_for_terrain.erase(tile)
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		stop()
		if _in_range(_active, end):
			var instance: Node3D = finish.call(_active, _result)
			instance.position = WorldGen.chunk_origin(_active * TILE_CHUNKS)
			instance.visible = false
			parent.add_child(instance)
			_tiles[_active] = instance
			_waiting_for_terrain[_active] = true
	if not _pending.is_empty():
		_active = _pending.pop_front()
		_result = {}
		_task = WorkerThreadPool.add_task(build.bind(_active, _result), false, "Distant foliage")


func _in_range(tile: Vector2i, end: float, extra_tiles := 0) -> bool:
	var delta := (tile - _center).abs()
	# Minimum separation of the two tiles. Cover the entire fade circle
	# for every camera position in the centre tile, skipping far corners.
	var gap := (delta - Vector2i.ONE * (1 + extra_tiles)).max(Vector2i.ZERO)
	return gap.length_squared() * TILE_SIZE * TILE_SIZE < end * end


func is_settled() -> bool:
	return _center != Vector2i.MAX and _pending.is_empty() and _task == -1 and _waiting_for_terrain.is_empty()
