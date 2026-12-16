class_name GrassField
extends Node3D
## GPU-instanced grass around the camera.
##
## The ground is split into square tiles; each tile is one MultiMeshInstance3D
## of grass clumps whose transforms are generated on WorkerThreadPool from
## WorldGen/TerrainSurface (no grass on steep slopes or dirt). Instances are
## stored in random-rank order, so lowering visible_instance_count thins a tile
## uniformly; the shader additionally shrinks clumps by rank and distance so the
## density fades out smoothly instead of popping.

@export var material: Material
@export var tile_size := 16.0
## Grass is drawn out to this distance; the shader fades it before this.
@export var radius := 76.0
## Clumps per square metre at full density (close to the camera).
@export var max_density := 12.0
## Fraction of max density kept at the far edge.
@export var far_density_fraction := 0.18
## Distance where density starts dropping.
@export var density_falloff_start := 14.0
## Tiles closer than this use the detailed clump mesh.
@export var high_detail_distance := 26.0
@export var max_concurrent_builds := 3
@export var max_tiles_applied_per_frame := 4

const FLOATS_PER_INSTANCE := 16  # 12 transform + 4 custom data.

var _high_mesh: ArrayMesh
var _low_mesh: ArrayMesh
## tile coord -> MultiMeshInstance3D.
var _tiles := {}
## tile coord -> task id.
var _building := {}
## tile coord -> PackedFloat32Array buffer.
var _finished := {}
var _finished_mutex := Mutex.new()
var _focus := Vector3.ZERO


func _ready() -> void:
	TerrainSurface.warm_up()
	_high_mesh = GrassMeshBuilder.build_clump(12, 4, 0.16, 0.045, 0.6, 11)
	_low_mesh = GrassMeshBuilder.build_clump(6, 2, 0.2, 0.08, 0.6, 12)


func _exit_tree() -> void:
	for task_id: int in _building.values():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_building.clear()


## Called every frame by World. `focus` is the camera, `player_position` is
## used by the shader to push grass aside.
func update_focus(focus: Vector3, player_position: Vector3) -> void:
	_focus = focus
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("player_position", player_position)
		(material as ShaderMaterial).set_shader_parameter("fade_end", radius - 2.0)

	var center := Vector2i(floori(focus.x / tile_size), floori(focus.z / tile_size))
	var tile_reach := ceili(radius / tile_size) + 1

	# Drop tiles that are out of range.
	for coord: Vector2i in _tiles.keys():
		if _tile_distance(coord) > radius + tile_size:
			_tiles[coord].queue_free()
			_tiles.erase(coord)

	# Request missing tiles, nearest first.
	var missing: Array[Vector2i] = []
	for offset_z in range(-tile_reach, tile_reach + 1):
		for offset_x in range(-tile_reach, tile_reach + 1):
			var coord := center + Vector2i(offset_x, offset_z)
			if _tiles.has(coord) or _building.has(coord) or _tile_distance(coord) > radius:
				continue
			missing.append(coord)
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _tile_distance(a) < _tile_distance(b))
	for coord in missing:
		if _building.size() >= max_concurrent_builds:
			break
		_building[coord] = WorkerThreadPool.add_task(_build_tile_task.bind(coord), false, "grass tile")

	_apply_finished_tiles()
	_update_tile_lod()


func _tile_distance(coord: Vector2i) -> float:
	var min_x := coord.x * tile_size
	var min_z := coord.y * tile_size
	var dx := maxf(maxf(min_x - _focus.x, 0.0), _focus.x - (min_x + tile_size))
	var dz := maxf(maxf(min_z - _focus.z, 0.0), _focus.z - (min_z + tile_size))
	return Vector2(dx, dz).length()


## Density fraction (0..1) at a horizontal distance from the camera. Must match
## the shader's density curve.
func density_at(distance: float) -> float:
	var t := clampf((distance - density_falloff_start) / (radius - density_falloff_start), 0.0, 1.0)
	return lerpf(1.0, far_density_fraction, sqrt(t))


func _update_tile_lod() -> void:
	for coord: Vector2i in _tiles:
		var tile: MultiMeshInstance3D = _tiles[coord]
		var distance := _tile_distance(coord)
		var multimesh := tile.multimesh
		var wanted := mini(multimesh.instance_count, ceili(multimesh.instance_count * density_at(distance)) + 8)
		if multimesh.visible_instance_count != wanted:
			multimesh.visible_instance_count = wanted
		var wanted_mesh := _high_mesh if distance < high_detail_distance else _low_mesh
		if multimesh.mesh != wanted_mesh:
			multimesh.mesh = wanted_mesh


func _apply_finished_tiles() -> void:
	var applied := 0
	for coord: Vector2i in _building.keys():
		if applied >= max_tiles_applied_per_frame:
			break
		var task_id: int = _building[coord]
		if not WorkerThreadPool.is_task_completed(task_id):
			continue
		WorkerThreadPool.wait_for_task_completion(task_id)
		_building.erase(coord)
		_finished_mutex.lock()
		var buffer: PackedFloat32Array = _finished[coord]
		_finished.erase(coord)
		_finished_mutex.unlock()
		if _tile_distance(coord) > radius + tile_size:
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = _high_mesh
		multimesh.instance_count = buffer.size() / FLOATS_PER_INSTANCE
		if multimesh.instance_count > 0:
			multimesh.buffer = buffer
		var tile := MultiMeshInstance3D.new()
		tile.name = "GrassTile_%d_%d" % [coord.x, coord.y]
		tile.multimesh = multimesh
		tile.material_override = material
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.extra_cull_margin = 1.5
		tile.position = Vector3(coord.x * tile_size, 0.0, coord.y * tile_size)
		add_child(tile)
		_tiles[coord] = tile
		applied += 1


## Runs on a worker thread: generates the instance buffer for one tile.
func _build_tile_task(coord: Vector2i) -> void:
	var buffer := build_tile_buffer(coord, tile_size, max_density)
	_finished_mutex.lock()
	_finished[coord] = buffer
	_finished_mutex.unlock()


## Thread-safe. Instance transforms are relative to the tile origin.
## Custom data: r = moisture, g = random, b = rank (0..1), a = dirt amount.
static func build_tile_buffer(coord: Vector2i, size: float, density: float) -> PackedFloat32Array:
	var origin_x := coord.x * size
	var origin_z := coord.y * size
	var cells := int(size)
	var spacing := size / cells
	var row := cells + 3  # Extra ring for slope differences.

	var heights := PackedFloat32Array()
	heights.resize(row * row)
	for gz in row:
		for gx in row:
			heights[gz * row + gx] = WorldGen.get_height(origin_x + (gx - 1) * spacing, origin_z + (gz - 1) * spacing)

	var grid_row := cells + 1
	var coverage := PackedFloat32Array()
	var moisture := PackedFloat32Array()
	var dirt := PackedFloat32Array()
	coverage.resize(grid_row * grid_row)
	moisture.resize(grid_row * grid_row)
	dirt.resize(grid_row * grid_row)
	for z in grid_row:
		for x in grid_row:
			var sample := (z + 1) * row + (x + 1)
			var normal := Vector3(heights[sample - 1] - heights[sample + 1], 2.0 * spacing, heights[sample - row] - heights[sample + row]).normalized()
			var slope_degrees := rad_to_deg(acos(clampf(normal.y, -1.0, 1.0)))
			var world_x := origin_x + x * spacing
			var world_z := origin_z + z * spacing
			var dirt_amount := TerrainSurface.get_dirt_amount(world_x, world_z)
			var index := z * grid_row + x
			coverage[index] = TerrainSurface.get_grass_coverage(slope_degrees, dirt_amount)
			moisture[index] = WorldGen.get_moisture(world_x, world_z)
			dirt[index] = dirt_amount

	var rng := RandomNumberGenerator.new()
	rng.seed = hash([WorldGen.world_seed, coord.x, coord.y, 7717])
	var candidate_count := int(size * size * density)
	var buffer := PackedFloat32Array()
	buffer.resize(candidate_count * FLOATS_PER_INSTANCE)
	var written := 0
	for i in candidate_count:
		var local_x := rng.randf() * size
		var local_z := rng.randf() * size
		var yaw := rng.randf() * TAU
		var size_random := rng.randf()
		var colour_random := rng.randf()
		var keep_random := rng.randf()
		var grid_x := local_x / spacing
		var grid_z := local_z / spacing
		var grass_coverage := _bilinear(coverage, grid_row, grid_x, grid_z)
		# Thin, ragged edges near dirt and rock instead of a hard border.
		if keep_random > grass_coverage * 1.15:
			continue
		var height := _bilinear(heights, row, grid_x + 1.0, grid_z + 1.0)
		var local_moisture := _bilinear(moisture, grid_row, grid_x, grid_z)
		var local_dirt := _bilinear(dirt, grid_row, grid_x, grid_z)
		var scale := lerpf(0.65, 1.25, size_random) * lerpf(0.75, 1.1, local_moisture) * lerpf(0.55, 1.0, grass_coverage)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale))
		var offset := written * FLOATS_PER_INSTANCE
		buffer[offset + 0] = basis.x.x
		buffer[offset + 1] = basis.y.x
		buffer[offset + 2] = basis.z.x
		buffer[offset + 3] = local_x
		buffer[offset + 4] = basis.x.y
		buffer[offset + 5] = basis.y.y
		buffer[offset + 6] = basis.z.y
		buffer[offset + 7] = height
		buffer[offset + 8] = basis.x.z
		buffer[offset + 9] = basis.y.z
		buffer[offset + 10] = basis.z.z
		buffer[offset + 11] = local_z
		buffer[offset + 12] = local_moisture
		buffer[offset + 13] = colour_random
		buffer[offset + 14] = float(i) / candidate_count
		buffer[offset + 15] = local_dirt
		written += 1
	buffer.resize(written * FLOATS_PER_INSTANCE)
	return buffer


static func _bilinear(values: PackedFloat32Array, row: int, x: float, z: float) -> float:
	var x0 := clampi(floori(x), 0, row - 2)
	var z0 := clampi(floori(z), 0, row - 2)
	var fx := clampf(x - x0, 0.0, 1.0)
	var fz := clampf(z - z0, 0.0, 1.0)
	var top := lerpf(values[z0 * row + x0], values[z0 * row + x0 + 1], fx)
	var bottom := lerpf(values[(z0 + 1) * row + x0], values[(z0 + 1) * row + x0 + 1], fx)
	return lerpf(top, bottom, fz)
