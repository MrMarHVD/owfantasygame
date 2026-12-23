class_name TerrainStreamer
extends Node3D
## Quadtree LOD terrain around a focus point (normally the camera).
##
## The world is tiled by root nodes of size leaf_size * 2^max_level. Each node
## is split into four children while the focus is closer than
## node_size * lod_distance_factor, down to leaf_size. Every node mesh has the
## same vertex count, so coarse nodes cover more ground with bigger cells.
## Mesh data is generated on WorkerThreadPool; meshes are created on the main
## thread. A node that is no longer wanted stays visible until the nodes
## replacing it are ready, so streaming never opens holes.

@export var material: Material
## Smallest node size in metres. Matches WorldGen.CHUNK_SIZE by default.
@export var leaf_size := 64.0
## Quads per node side; leaf_size / cells_per_node is the finest grid spacing.
@export var cells_per_node := 64
## Number of coarser levels above the leaves (root size = leaf_size * 2^max_level).
@export var max_level := 4
## Terrain is generated out to this distance from the focus point.
@export var view_distance := 1400.0
## A node splits while the focus is closer than its size times this factor.
@export var lod_distance_factor := 1.6
@export var max_concurrent_builds := 4
@export var max_meshes_applied_per_frame := 3
## The desired node set is recomputed once the focus moves this far.
@export var update_threshold := 4.0

var _shared_indices: PackedInt32Array
## Ready nodes: key -> MeshInstance3D.
var _ready_nodes := {}
## Retain only the finest resident grids for edits without GPU readback.
var _leaf_sources: Dictionary[Vector2i, Array] = {}
var excavations: Dictionary[Vector2i, TerrainMesher.Excavation] = {}
## In-flight builds: key -> WorkerThreadPool task id.
var _building := {}
## Finished worker output waiting to be applied: key -> Array (mesh arrays).
var _finished := {}
var _finished_mutex := Mutex.new()
## Desired node set: key -> true. Keys are Vector3i(index_x, index_z, level).
var _desired := {}
var _desired_queue: Array[Vector3i] = []
## Bounds shared by replacement and billboard coverage queries.
var _missing_bounds: Array[Rect2] = []
var _indexed_ready_count := -1
var _focus := Vector3.ZERO
var _focus_height_above_ground := 0.0
var _last_update_focus := Vector3(INF, 0.0, INF)


## The camera can request a detailed leaf beyond the content radius. Keep
## that ground closed until its cave mound streams in. Switching the mesh
## keeps the original draw count and requires no worker job on unload.
class CaveLeaf extends MeshInstance3D:
	var _coord: Vector2i
	var _open: ArrayMesh
	var _closed: ArrayMesh

	func _init(world: Node, coord: Vector2i, cut: ArrayMesh, arrays: Array, indices: PackedInt32Array) -> void:
		_coord = coord
		update_surfaces(cut, arrays, indices)
		if world.has_method("get_chunk_root"):
			world.chunk_loaded.connect(_loaded)
			world.chunk_unloaded.connect(_unloaded)
			if world.get_chunk_root(coord):
				mesh = _open

	func update_surfaces(cut: ArrayMesh, arrays: Array, indices: PackedInt32Array) -> void:
		var opened := _open != null and mesh == _open
		_open = cut
		var full := arrays.duplicate()
		full[Mesh.ARRAY_INDEX] = indices
		_closed = ArrayMesh.new()
		_closed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, full)
		mesh = _open if opened else _closed

	func _loaded(coord: Vector2i, _chunk: Node3D) -> void:
		if coord == _coord:
			mesh = _open

	func _unloaded(coord: Vector2i) -> void:
		if coord == _coord:
			mesh = _closed


func _ready() -> void:
	TerrainSurface.warm_up()
	if material is ShaderMaterial:
		material.set_shader_parameter("sea_level", WorldGen.SEA_LEVEL)
		material.set_shader_parameter("ocean_sand", TerrainSurface.OCEAN_SAND)
		material.set_shader_parameter("lake_sand", TerrainSurface.LAKE_SAND)
		material.set_shader_parameter("lane_width", WorldGen.atlas.roads.HALF_WIDTH * 2.0 if WorldGen.atlas else 0.0)
		if WorldGen.atlas:
			material.set_shader_parameter("ground_profiles", TerrainSurface.AtlasSurface.mask(WorldGen.atlas.regions))
			material.set_shader_parameter("trail", load("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
			material.set_shader_parameter("trail_normal", load("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg"))
			material.set_shader_parameter("trail_arm", load("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg"))
	_shared_indices = TerrainMesher.build_indices(cells_per_node)


func _exit_tree() -> void:
	for task_id: int in _building.values():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_building.clear()


## Called every frame by World with the point LOD is centred on.
func update_focus(focus: Vector3) -> void:
	_focus = focus
	var moved := Vector2(focus.x - _last_update_focus.x, focus.z - _last_update_focus.z).length()
	if moved > update_threshold:
		_last_update_focus = focus
		_focus_height_above_ground = maxf(focus.y - WorldGen.get_height(focus.x, focus.z), 0.0)
		_recompute_desired()
	elif _building.is_empty() and _desired_queue.is_empty() and _finished.is_empty():
		return

	_collect_finished_tasks()
	_start_builds()
	# Coverage changes only when the desired set or ready meshes change.
	if _apply_finished_meshes() or moved > update_threshold:
		_remove_replaced_nodes()


func node_size(level: int) -> float:
	return leaf_size * pow(2.0, level)


func _recompute_desired() -> void:
	_desired.clear()
	_indexed_ready_count = -1
	var root_size := node_size(max_level)
	var min_x := floori((_focus.x - view_distance) / root_size)
	var max_x := floori((_focus.x + view_distance) / root_size)
	var min_z := floori((_focus.z - view_distance) / root_size)
	var max_z := floori((_focus.z + view_distance) / root_size)
	for index_z in range(min_z, max_z + 1):
		for index_x in range(min_x, max_x + 1):
			var key := Vector3i(index_x, index_z, max_level)
			if _distance_to_node(key) <= view_distance:
				_select_nodes(key)

	_desired_queue.clear()
	var distances := {}
	for key: Vector3i in _desired:
		if not _ready_nodes.has(key) and not _building.has(key):
			distances[key] = _distance_to_node(key)
			_desired_queue.append(key)
	# Fine, close nodes first; they matter most visually.
	_desired_queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return distances[a] > distances[b])


func _select_nodes(key: Vector3i) -> void:
	var level := key.z
	if level > 0 and _distance_to_node(key) < node_size(level) * lod_distance_factor:
		for child in _children_of(key):
			_select_nodes(child)
	else:
		_desired[key] = true


func _children_of(key: Vector3i) -> Array[Vector3i]:
	var level := key.z - 1
	var base_x := key.x * 2
	var base_z := key.y * 2
	return [
		Vector3i(base_x, base_z, level), Vector3i(base_x + 1, base_z, level),
		Vector3i(base_x, base_z + 1, level), Vector3i(base_x + 1, base_z + 1, level),
	]


## Horizontal distance from the focus to the node's square, plus the focus
## height above the terrain so a high camera coarsens the LOD naturally.
func _distance_to_node(key: Vector3i) -> float:
	var rect := _node_rect(key)
	var dx := maxf(maxf(rect.position.x - _focus.x, 0.0), _focus.x - rect.end.x)
	var dz := maxf(maxf(rect.position.y - _focus.z, 0.0), _focus.z - rect.end.y)
	return Vector3(dx, _focus_height_above_ground, dz).length()


func _node_rect(key: Vector3i) -> Rect2:
	var size := node_size(key.z)
	return Rect2(key.x * size, key.y * size, size, size)


func _start_builds() -> void:
	while _building.size() < max_concurrent_builds and not _desired_queue.is_empty():
		var key: Vector3i = _desired_queue.pop_back()
		if not _desired.has(key) or _ready_nodes.has(key) or _building.has(key):
			continue
		var task_id := WorkerThreadPool.add_task(_build_node_task.bind(key), false, "terrain node")
		_building[key] = task_id


## Runs on a worker thread. Touches only WorldGen and its own data.
func _build_node_task(key: Vector3i) -> void:
	var rect := _node_rect(key)
	var arrays := TerrainMesher.build_node_arrays(rect.position.x, rect.position.y, rect.size.x, cells_per_node, _shared_indices)
	_finished_mutex.lock()
	_finished[key] = arrays
	_finished_mutex.unlock()


func _collect_finished_tasks() -> void:
	for key: Vector3i in _building.keys():
		var task_id: int = _building[key]
		if WorkerThreadPool.is_task_completed(task_id):
			WorkerThreadPool.wait_for_task_completion(task_id)
			_building.erase(key)


## Returns true if any mesh was added.
func _apply_finished_meshes() -> bool:
	var applied := 0
	_finished_mutex.lock()
	var keys := _finished.keys()
	_finished_mutex.unlock()
	for key: Vector3i in keys:
		if applied >= max_meshes_applied_per_frame:
			break
		if _building.has(key):
			continue  # Task data written but task not yet joined.
		_finished_mutex.lock()
		var arrays: Array = _finished[key]
		_finished.erase(key)
		_finished_mutex.unlock()
		if not _desired.has(key) or _ready_nodes.has(key):
			continue
		if key.z == 0 and leaf_size == WorldGen.CHUNK_SIZE and cells_per_node == leaf_size:
			var coord := Vector2i(key.x, key.y)
			_leaf_sources[coord] = arrays
			if excavations.has(coord):
				arrays = excavations[coord].surface(arrays)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var instance: MeshInstance3D
		if arrays[Mesh.ARRAY_INDEX].size() < _shared_indices.size():
			instance = CaveLeaf.new(get_parent(), Vector2i(key.x, key.y), mesh, arrays, _shared_indices)
		else:
			instance = MeshInstance3D.new()
			instance.mesh = mesh
		instance.material_override = material
		instance.position = Vector3(_node_rect(key).position.x, 0.0, _node_rect(key).position.y)
		instance.name = "Node_%d_%d_L%d" % [key.x, key.y, key.z]
		add_child(instance)
		_ready_nodes[key] = instance
		_indexed_ready_count = -1
		applied += 1
	return applied > 0


## Store the edit even for neighbours that are still loading or out of range.
func excavate_leaf(coord: Vector2i, center: Vector2, radius: float) -> bool:
	var cut := excavations.get(coord) as TerrainMesher.Excavation
	if not cut:
		cut = TerrainMesher.Excavation.new()
	if not cut.stamp(center - Vector2(coord) * WorldGen.CHUNK_SIZE, radius):
		return false
	excavations[coord] = cut
	if _leaf_sources.has(coord):
		var arrays := cut.surface(_leaf_sources[coord])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var leaf: MeshInstance3D = _ready_nodes[Vector3i(coord.x, coord.y, 0)]
		if leaf is CaveLeaf:
			leaf.update_surfaces(mesh, arrays, _shared_indices)
		else:
			leaf.mesh = mesh
	return true


## Frees ready nodes that are no longer desired once their area is fully
## covered by ready replacements.
func _remove_replaced_nodes() -> void:
	for key: Vector3i in _ready_nodes.keys():
		if _desired.has(key):
			continue
		if _is_area_covered(key):
			_ready_nodes[key].queue_free()
			_ready_nodes.erase(key)
			if key.z == 0:
				_leaf_sources.erase(Vector2i(key.x, key.y))


func _is_area_covered(old_key: Vector3i) -> bool:
	return has_terrain_for(_node_rect(old_key))


## True once all requested meshes intersecting this footprint have loaded.
func has_terrain_for(footprint: Rect2) -> bool:
	if _indexed_ready_count != _ready_nodes.size():
		_missing_bounds.clear()
		for key: Vector3i in _desired:
			if not _ready_nodes.has(key):
				_missing_bounds.append(_node_rect(key))
		_indexed_ready_count = _ready_nodes.size()
	for rect in _missing_bounds:
		if rect.intersects(footprint, false):
			return false
	return true
