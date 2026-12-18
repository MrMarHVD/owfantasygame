class_name DistantTrees
extends RefCounted
## Tree-only tiles beyond the detailed content radius. Each tile draws all
## species together and reuses the same placement function as the near mesh.

const TILE_CHUNKS := 4
const TILE_SIZE := TILE_CHUNKS * WorldGen.CHUNK_SIZE
const END := 700.0
const RADIUS := 3
const FOREST_FADE := Vector2(82.0, 94.0)

## Normalized bounds within each atlas cell, including a 16 texel mip guard.
## tools/bake_tree_atlas.gd prints these in TreeSpecies.TREE_VARIANTS order.
const ATLAS_BOUNDS := [
	Vector4(112, 221, 375, 499) / 512.0,  # oak_a
	Vector4(106, 187, 435, 499) / 512.0,  # oak_b
	Vector4(157, 133, 360, 499) / 512.0,  # ash_a
	Vector4(111, 69, 367, 499) / 512.0,  # ash_b
	Vector4(131, 114, 367, 499) / 512.0,  # birch_a
	Vector4(142, 134, 375, 499) / 512.0,  # birch_b
	Vector4(145, 103, 368, 512) / 512.0,  # spruce_a
	Vector4(109, 46, 388, 512) / 512.0,  # spruce_b
]

var _mesh := QuadMesh.new()
var _material := ShaderMaterial.new()
var _tiles := {}
var _removed := {}
## Only newly built batches need to poll terrain readiness.
var _waiting_for_terrain := {}
var _pending: Array[Vector2i] = []
var _center := Vector2i.MAX
var _task := -1
var _active: Vector2i
var _result := {}


func _init() -> void:
	_material.shader = preload("res://assets/shaders/distant_tree.gdshader")
	_material.set_shader_parameter("atlas", preload("res://assets/textures/vegetation/tree_atlas.png"))
	_material.set_shader_parameter("cell_bounds", PackedVector4Array(ATLAS_BOUNDS))
	_mesh.size = Vector2(24, 24)
	_mesh.center_offset = Vector3(0, 10, 0)
	_mesh.material = _material


func stop() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func update(parent: Node3D, terrain: TerrainStreamer, camera: Vector3,
		place: Callable, fade_start: float, fade_end: float) -> void:
	var center := Vector2i(floori(camera.x / TILE_SIZE), floori(camera.z / TILE_SIZE))
	if center != _center:
		_center = center
		for tile: Vector2i in _tiles.keys():
			if not _in_range(tile):
				_tiles[tile].queue_free()
				_tiles.erase(tile)
				_waiting_for_terrain.erase(tile)
		_pending.clear()
		for y in range(-RADIUS, RADIUS + 1):
			for x in range(-RADIUS, RADIUS + 1):
				var tile := center + Vector2i(x, y)
				if not _tiles.has(tile) and (_task < 0 or tile != _active):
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
		if _in_range(_active):
			var instance := MultiMeshInstance3D.new()
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_custom_data = true
			batch.mesh = _mesh
			var buffer: PackedFloat32Array = _result.buffer
			batch.instance_count = floori(buffer.size() / 16.0)
			if batch.instance_count > 0:
				batch.buffer = buffer
			instance.multimesh = batch
			# Preserve the position index. Reading back GPU buffers stalls,
			# and the headless renderer returns identity transforms.
			var roots := PackedVector3Array()
			for i in range(0, buffer.size(), 16):
				roots.append(Vector3(buffer[i+3],buffer[i+7],buffer[i+11]))
			instance.set_meta("roots", roots)
			instance.position = WorldGen.chunk_origin(_active * TILE_CHUNKS)
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.extra_cull_margin = 16.0
			instance.set_instance_shader_parameter("lod_fade_range", Vector4(fade_start, fade_end, END - 80.0, END))
			instance.visible = false
			parent.add_child(instance)
			_tiles[_active] = instance
			for position: Vector3 in _removed.get(_active, []):
				_hide(instance, position)
			_waiting_for_terrain[_active] = true
	if not _pending.is_empty():
		_active = _pending.pop_front()
		_task = WorkerThreadPool.add_task(_build.bind(_active, place), false, "Distant trees")


func _in_range(tile: Vector2i) -> bool:
	var delta := (tile - _center).abs()
	return maxi(delta.x, delta.y) <= RADIUS


## Use the same rule for detail meshes, promoted trees and billboards.
## Sample quadrants so mixed chunks at the treeline also benefit.
static func forest_chunk(origin: Vector3) -> bool:
	for z in [0.25, 0.75]:
		for x in [0.25, 0.75]:
			if WorldGen.get_biome(origin.x + x * WorldGen.CHUNK_SIZE, origin.z + z * WorldGen.CHUNK_SIZE) == WorldGen.Biome.FOREST:
				return true
	return false


func _build(tile: Vector2i, place: Callable) -> void:
	var buffer := PackedFloat32Array()
	var base := tile * TILE_CHUNKS
	for z in TILE_CHUNKS:
		for x in TILE_CHUNKS:
			var coord := base + Vector2i(x, z)
			var origin := WorldGen.chunk_origin(coord)
			var trees: Dictionary = place.call(coord, origin)
			var fade := FOREST_FADE if forest_chunk(origin) else Vector2.ZERO
			for i in TreeSpecies.TREE_VARIANTS.size():
				for tree: Transform3D in trees.get(TreeSpecies.TREE_VARIANTS[i]["name"], []):
					var p := origin - WorldGen.chunk_origin(base) + tree.origin
					var s := tree.basis.get_scale().x
					# Three transform rows followed by the atlas cell in custom data.
					buffer.append_array(PackedFloat32Array([
						s, 0, 0, p.x, 0, s, 0, p.y, 0, 0, s, p.z,
						i % 4, floori(i / 4.0), fade.x, fade.y]))
	_result.buffer = buffer


func remove_tree(position: Vector3) -> void:
	var tile := Vector2i(floori(position.x / TILE_SIZE), floori(position.z / TILE_SIZE))
	if not _removed.has(tile):
		_removed[tile] = []
	_removed[tile].append(position)
	if _tiles.has(tile):
		_hide(_tiles[tile], position)


func _hide(instance: MultiMeshInstance3D, position: Vector3) -> void:
	var batch := instance.multimesh
	var roots: PackedVector3Array = instance.get_meta("roots")
	for i in roots.size():
		if (instance.position + roots[i]).distance_squared_to(position) < .001:
			var t := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * .00001), roots[i])
			batch.set_instance_transform(i, t)
			return
