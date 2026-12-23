extends Node3D
## Streams the world around the player: LOD terrain (TerrainStreamer), grass
## (GrassField), terrain collision and per-chunk content roots.
##
## Contract (see CLAUDE.md): emits chunk_loaded once for every 64 m chunk within
## content_radius of the player, with a Node3D positioned at
## WorldGen.chunk_origin(coord) that other systems parent content to, and
## chunk_unloaded just before that root is freed. Terrain LOD and grass follow
## the active camera; content and collision follow the player.

signal chunk_loaded(coord: Vector2i, chunk_root: Node3D)
signal chunk_unloaded(coord: Vector2i)
signal ground_cleared(point: Vector3, radius: float)

## Chunks within this Chebyshev distance (in chunks) of the player get a content root.
@export var content_radius := 3
## Chunks within this Chebyshev distance of the player get terrain collision.
@export var collision_radius := 1
## At most this many chunk roots are created per frame (nearest first).
@export var max_chunk_loads_per_frame := 4

## HeightMapShape3D resolution: one sample per metre over a 64 m chunk.
const COLLISION_SAMPLES := 65

@onready var _terrain: TerrainStreamer = $Terrain
@onready var _grass: GrassField = get_node_or_null("Grass")

var _habitats: RefCounted
var _chunk_container: Node3D
var _collision_container: Node3D
## coord -> Node3D content root.
var _chunk_roots := {}
## Completed neighbourhoods. In-flight loads must keep ticking even at rest.
var _content_center: Vector2i
var _content_radius_loaded := -1
var _collision_center: Vector2i
var _collision_radius_loaded := -1
## coord -> StaticBody3D, or null while its heights are being built.
var _collision_bodies := {}
var _base_heights: Dictionary[Vector2i, PackedFloat32Array] = {}
## coord -> WorkerThreadPool task id.
var _collision_tasks := {}
## coord -> PackedFloat32Array, written by workers.
var _collision_results := {}
var _collision_mutex := Mutex.new()


func _ready() -> void:
	add_to_group(&"blast_terrain")
	add_to_group(&"blast_water")
	if _grass:
		ground_cleared.connect(_grass.clear_clumps)
	if get_viewport() == get_tree().root:
		var scale := preload("res://scripts/world/biome_render_scale.gd").new()
		# The day/night cycle lights both outdoor terrain and cave interiors.
		# Retain reflected light throughout the transition.
		scale.keep_reflections = true
		add_child(scale)
		scale.configure_sun($Sun)
	if WorldGen.atlas:
		_habitats = load("res://scripts/world/atlas/habitats.gd").new()
	TerrainSurface.warm_up()
	_chunk_container = Node3D.new()
	_chunk_container.name = "Chunks"
	add_child(_chunk_container)
	_collision_container = Node3D.new()
	_collision_container.name = "Collision"
	add_child(_collision_container)

	# Build collision under the spawn synchronously so the player can never
	# fall through before the first worker results arrive. Spawn is at the
	# origin, a corner shared by four chunks, so cover a 3x3 block around it.
	var spawn_coord := WorldGen.chunk_coord_for(_player_position())
	for offset_z in range(-1, 2):
		for offset_x in range(-1, 2):
			var coord := spawn_coord + Vector2i(offset_x, offset_z)
			_add_collision_body(coord, TerrainMesher.build_collision_heights(coord, COLLISION_SAMPLES))


func _exit_tree() -> void:
	for task_id: int in _collision_tasks.values():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_collision_tasks.clear()


func _process(_delta: float) -> void:
	var player_position := _player_position()
	var camera := get_viewport().get_camera_3d()
	var view_position := camera.global_position if camera else player_position
	_terrain.update_focus(view_position)
	if _grass:
		_grass.update_focus(view_position, player_position)

	var player_coord := WorldGen.chunk_coord_for(player_position)
	_update_chunk_roots(player_coord)
	_update_collision(player_coord)
	if _habitats:
		_habitats.update(self, player_coord)


func blast_water_level(point: Vector3) -> float:
	# Check the new shoreline where a cut has exposed lake bed or sea.
	var level := WorldGen.get_water_level_at_height(point.x, point.z, point.y)
	if not is_finite(level):
		return -INF
	if _terrain.excavations.has(WorldGen.chunk_coord_for(point)) and _on_surface(point):
		return level
	return WorldGen.get_water_level(point.x, point.z)


## A layer-1 hit may instead be a cave floor or a bridge. Only disturb
## the heightfield at its current surface, including previous excavations.
func excavate(point: Vector3, radius: float) -> bool:
	if radius <= 0.0 or not _on_surface(point):
		return false
	var margin := Vector3(radius + 1.0, 0.0, radius + 1.0)
	var first := WorldGen.chunk_coord_for(point - margin)
	var last := WorldGen.chunk_coord_for(point + margin)
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coord := Vector2i(x, z)
			if not _terrain.excavate_leaf(coord, Vector2(point.x, point.z), radius):
				continue
			var body: StaticBody3D = _collision_bodies.get(coord)
			if body:
				var collider := body.get_child(0) as CollisionShape3D
				var shape := collider.shape as HeightMapShape3D
				shape.map_data = _terrain.excavations[coord].heights(_base_heights[coord])
	ground_cleared.emit(point, radius + 0.2)
	return true


func _on_surface(point: Vector3) -> bool:
	var coord := WorldGen.chunk_coord_for(point)
	var body: StaticBody3D = _collision_bodies.get(coord)
	if not body:
		return false
	var local := point - WorldGen.chunk_origin(coord)
	var collider := body.get_child(0) as CollisionShape3D
	var shape := collider.shape as HeightMapShape3D
	var data := shape.map_data
	var index := floori(local.x) + floori(local.z) * COLLISION_SAMPLES
	var bottom := index + COLLISION_SAMPLES
	var fx := local.x - floorf(local.x)
	var fz := local.z - floorf(local.z)
	# Match Jolt's top-right to bottom-left diagonal.
	var height := data[index] * (1.0 - fx - fz) + data[index + 1] * fx + data[bottom] * fz
	if fx + fz > 1.0:
		height = data[bottom + 1] * (fx + fz - 1.0) + data[index + 1] * (1.0 - fz) + data[bottom] * (1.0 - fx)
	return absf(point.y - height) < 0.4


## A foot traveller cannot wait for the next terrain job after a long
## crossing. Include the adjoining grid at seams, and reuse pending work.
func prepare_landing(point: Vector3) -> void:
	var margin := Vector3(2.0, 0, 2.0)
	var start := WorldGen.chunk_coord_for(point - margin)
	var end := WorldGen.chunk_coord_for(point + margin)
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var coord := Vector2i(x, z)
			if _collision_bodies.get(coord):
				continue
			if _collision_tasks.has(coord):
				WorkerThreadPool.wait_for_task_completion(_collision_tasks[coord])
				_collision_tasks.erase(coord)
				_collision_mutex.lock()
				var samples: PackedFloat32Array = _collision_results[coord]
				_collision_results.erase(coord)
				_collision_mutex.unlock()
				_add_collision_body(coord, samples)
			else:
				_add_collision_body(coord, TerrainMesher.build_collision_heights(coord, COLLISION_SAMPLES))
	_collision_radius_loaded = -1


## Content root for a loaded chunk, or null.
func get_chunk_root(coord: Vector2i) -> Node3D:
	return _chunk_roots.get(coord)


## Player feet position; falls back to the active camera, then the origin.
func _player_position() -> Vector3:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		return player.global_position
	var camera := get_viewport().get_camera_3d()
	if camera:
		return camera.global_position
	return Vector3.ZERO


static func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _update_chunk_roots(center: Vector2i) -> void:
	if center == _content_center and _content_radius_loaded == content_radius:
		return
	_content_radius_loaded = -1
	# Unload with one chunk of hysteresis so walking along a border doesn't thrash.
	for coord: Vector2i in _chunk_roots.keys():
		if _chebyshev(coord, center) > content_radius + 1:
			var root: Node3D = _chunk_roots[coord]
			_chunk_roots.erase(coord)
			chunk_unloaded.emit(coord)
			root.queue_free()

	var missing: Array[Vector2i] = []
	for offset_z in range(-content_radius, content_radius + 1):
		for offset_x in range(-content_radius, content_radius + 1):
			var coord := center + Vector2i(offset_x, offset_z)
			if not _chunk_roots.has(coord):
				missing.append(coord)
	if missing.is_empty():
		_content_center = center
		_content_radius_loaded = content_radius
		return
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())
	for i in mini(missing.size(), max_chunk_loads_per_frame):
		var coord := missing[i]
		var root := Node3D.new()
		root.name = "Chunk_%d_%d" % [coord.x, coord.y]
		root.position = WorldGen.chunk_origin(coord)
		_chunk_container.add_child(root)
		_chunk_roots[coord] = root
		chunk_loaded.emit(coord, root)


func _update_collision(center: Vector2i) -> void:
	if center == _collision_center and _collision_radius_loaded == collision_radius:
		return
	# After a teleport, an obsolete job can finish outside the unload radius.
	# Keep scanning through the tick after its body is attached.
	_collision_center = center
	_collision_radius_loaded = collision_radius if _collision_tasks.is_empty() else -1
	for coord: Vector2i in _collision_bodies.keys():
		if _chebyshev(coord, center) > collision_radius + 1 and not _collision_tasks.has(coord):
			var body: Node3D = _collision_bodies[coord]
			if body:
				body.queue_free()
			_collision_bodies.erase(coord)
			_base_heights.erase(coord)

	for offset_z in range(-collision_radius, collision_radius + 1):
		for offset_x in range(-collision_radius, collision_radius + 1):
			var coord := center + Vector2i(offset_x, offset_z)
			if not _collision_bodies.has(coord):
				_collision_radius_loaded = -1
				_collision_bodies[coord] = null
				_collision_tasks[coord] = WorkerThreadPool.add_task(
					_build_collision_task.bind(coord), false, "terrain collision")

	for coord: Vector2i in _collision_tasks.keys():
		var task_id: int = _collision_tasks[coord]
		if not WorkerThreadPool.is_task_completed(task_id):
			continue
		WorkerThreadPool.wait_for_task_completion(task_id)
		_collision_tasks.erase(coord)
		_collision_mutex.lock()
		var heights: PackedFloat32Array = _collision_results[coord]
		_collision_results.erase(coord)
		_collision_mutex.unlock()
		if _collision_bodies.has(coord) and _collision_bodies[coord] == null:
			_add_collision_body(coord, heights)


## Runs on a worker thread.
func _build_collision_task(coord: Vector2i) -> void:
	var heights := TerrainMesher.build_collision_heights(coord, COLLISION_SAMPLES)
	_collision_mutex.lock()
	_collision_results[coord] = heights
	_collision_mutex.unlock()


func _add_collision_body(coord: Vector2i, heights: PackedFloat32Array) -> void:
	var shape := HeightMapShape3D.new()
	shape.map_width = COLLISION_SAMPLES
	shape.map_depth = COLLISION_SAMPLES
	_base_heights[coord] = heights
	if _terrain.excavations.has(coord):
		heights = _terrain.excavations[coord].heights(heights)
	shape.map_data = heights
	var collision_shape := CollisionShape3D.new()
	collision_shape.shape = shape
	var body := StaticBody3D.new()
	body.name = "TerrainCollision_%d_%d" % [coord.x, coord.y]
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(collision_shape)
	# HeightMapShape3D is centred on its origin; samples are 1 m apart.
	var half_extent := (COLLISION_SAMPLES - 1) * 0.5
	body.position = WorldGen.chunk_origin(coord) + Vector3(half_extent, 0.0, half_extent)
	_collision_container.add_child(body)
	_collision_bodies[coord] = body
