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
##
## Clump attributes (Ghost of Tsushima style) are computed here per instance
## rather than per vertex in the shader: low-frequency noise picks coherent
## patches of taller/shorter grass (baked into the instance's vertical scale),
## drier/lusher hue, and whether seed stalks or weed rosettes are shown.

@export var material: Material
@export var tile_size := 16.0
## Grass is drawn out to this distance; the shader fades it before this.
@export var radius := 60.0
## Clumps per square metre at full density (close to the camera).
@export var max_density := 8.0
## Fraction of max density kept at the far edge.
@export var far_density_fraction := 0.1
## Distance where density starts dropping.
@export var density_falloff_start := 10.0
## Tiles closer than this use the detailed clump mesh.
@export var high_detail_distance := 11.0
@export var max_concurrent_builds := 3
@export var max_tiles_applied_per_frame := 4

const FLOATS_PER_INSTANCE := 16  # 12 transform + 4 custom data.
## Custom data .a flag values (summed): seed stalks shown, weed rosette shown.
const FLAG_STALKS := 0.5
const FLAG_WEEDS := 0.25


## Retain the worker buffer only while the tile is resident. Assigning a
## different mesh to a populated MultiMesh forces a synchronous GPU readback
## in Godot 4.8 Forward+. Build the new LOD directly from the same clumps.
class Tile extends MultiMeshInstance3D:
	var clumps: PackedFloat32Array

	func select_mesh(patch: ArrayMesh) -> void:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = patch
		batch.instance_count = clumps.size() / FLOATS_PER_INSTANCE
		if batch.instance_count > 0:
			batch.buffer = clumps
		multimesh = batch


static var _noise_seed := -1
static var _clump_height_noise: FastNoiseLite
static var _clump_hue_noise: FastNoiseLite
static var _stalk_noise: FastNoiseLite
static var _weed_noise: FastNoiseLite

var _high_mesh: ArrayMesh
var _low_mesh: ArrayMesh
## tile coord -> Tile.
var _tiles := {}
## tile coord -> task id.
var _building := {}
## tile coord -> PackedFloat32Array buffer.
var _finished := {}
var _finished_mutex := Mutex.new()
var _focus := Vector3.ZERO
var _tiles_current := false
var _last_radius := -1.0
var _last_lod := Vector4.ZERO
var _scan_center := Vector2.ZERO
var _scan_margin := 0.0


func _ready() -> void:
	TerrainSurface.warm_up()
	_ensure_clump_noises()
	var high := GrassMeshBuilder.PatchSettings.new()
	high.seed_value = 11
	_high_mesh = GrassMeshBuilder.build_patch(high)
	# Far patches: fewer, wider, two-segment blades that keep the same coverage.
	var low := GrassMeshBuilder.PatchSettings.new()
	low.grass_blades = 8
	low.grass_segments = 2
	low.stalks = 1
	low.stalk_segments = 3
	low.weed_leaves = 0
	low.blade_width = Vector2(0.02, 0.032)
	low.seed_value = 12
	_low_mesh = GrassMeshBuilder.build_patch(low)


func _exit_tree() -> void:
	for task_id: int in _building.values():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_building.clear()


## Called every frame by World. `focus` is the camera, `player_position` is
## used by the shader to push grass aside.
func update_focus(focus: Vector3, player_position: Vector3) -> void:
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("player_position", player_position)
		(material as ShaderMaterial).set_shader_parameter("fade_end", radius - 2.0)

	# Tile requests and LOD depend only on horizontal camera position. Wind
	# and player displacement still update when the camera is stationary.
	var lod := Vector4(high_detail_distance, density_falloff_start, far_density_fraction, tile_size)
	if _tiles_current and focus.x == _focus.x and focus.z == _focus.z and radius == _last_radius and lod == _last_lod:
		return
	if radius != _last_radius or tile_size != _last_lod.w:
		_scan_margin = 0.0
	_focus = focus
	_last_radius = radius
	_last_lod = lod
	if not _tiles_current or Vector2(focus.x, focus.z).distance_to(_scan_center) >= _scan_margin:
		_tiles_current = false
		if _building.size() < max_concurrent_builds:
			_request_missing_tiles()
	_apply_finished_tiles()
	_update_tile_lod()


func _request_missing_tiles() -> void:
	var center := Vector2i(floori(_focus.x / tile_size), floori(_focus.z / tile_size))
	var tile_reach := ceili(radius / tile_size) + 1
	# The camera must travel at least this far before any missing tile can
	# enter range. Half the unload margin also protects tiles dropped between
	# scans, even if the camera turns back immediately.
	_scan_center = Vector2(_focus.x, _focus.z)
	_scan_margin = tile_size * 0.5
	var missing: Array[Vector2i] = []
	for offset_z in range(-tile_reach, tile_reach + 1):
		for offset_x in range(-tile_reach, tile_reach + 1):
			var coord := center + Vector2i(offset_x, offset_z)
			if _tiles.has(coord) or _building.has(coord):
				continue
			var distance := _tile_distance(coord)
			if distance > radius:
				_scan_margin = minf(_scan_margin, distance - radius - 0.001)
				continue
			missing.append(coord)
	if missing.is_empty():
		_tiles_current = _building.is_empty()
		return
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _tile_distance(a) < _tile_distance(b))
	for coord in missing:
		if _building.size() >= max_concurrent_builds:
			break
		_building[coord] = WorkerThreadPool.add_task(_build_tile_task.bind(coord), false, "grass tile")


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
	for coord: Vector2i in _tiles.keys():
		var tile: Tile = _tiles[coord]
		var distance := _tile_distance(coord)
		if distance > radius + tile_size:
			tile.queue_free()
			_tiles.erase(coord)
			continue
		var wanted_mesh := _high_mesh if distance < high_detail_distance else _low_mesh
		if tile.multimesh.mesh != wanted_mesh:
			tile.select_mesh(wanted_mesh)
		var multimesh := tile.multimesh
		var wanted := mini(multimesh.instance_count, ceili(multimesh.instance_count * density_at(distance)) + 8)
		if multimesh.visible_instance_count != wanted:
			multimesh.visible_instance_count = wanted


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
		var distance := _tile_distance(coord)
		if distance > radius + tile_size:
			continue
		var tile := Tile.new()
		tile.name = "GrassTile_%d_%d" % [coord.x, coord.y]
		tile.clumps = buffer
		tile.select_mesh(_high_mesh if distance < high_detail_distance else _low_mesh)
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
## Custom data: r = dryness (0 lush .. 1 dry), g = random, b = rank (0..1),
## a = FLAG_STALKS / FLAG_WEEDS sum.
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

	var clearings := WorldGen.ClearingSampler.new()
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
			var cover := TerrainSurface.get_cover(world_x, world_z, clearings, slope_degrees)
			var index := z * grid_row + x
			coverage[index] = cover.a
			moisture[index] = cover.r
			dirt[index] = cover.g
			if cover.b > 0.0:
				# Shade leaves short, green tufts in irregular pockets among the ferns.
				var tuft := smoothstep(-0.15, 0.65, _clump_height_noise.get_noise_2d(world_x, world_z))
				coverage[index] *= lerpf(1.0, 0.04 + 0.28 * tuft, cover.b)
				moisture[index] += (1.0 - cover.r) * 0.45 * cover.b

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
		# All four layers share a cell and interpolation weights. Heights
		# have an extra ring around their grid for central differences.
		var x := clampi(floori(grid_x), 0, cells - 1)
		var z := clampi(floori(grid_z), 0, cells - 1)
		var fx := clampf(grid_x - x, 0.0, 1.0)
		var fz := clampf(grid_z - z, 0.0, 1.0)
		var index := z * grid_row + x
		var grass_coverage := _bilinear(coverage, grid_row, index, fx, fz)
		# Thin, ragged edges near dirt and rock instead of a hard border.
		if keep_random > grass_coverage * 1.15:
			continue
		var height := _bilinear(heights, row, (z + 1) * row + x + 1, fx, fz)
		var local_moisture := _bilinear(moisture, grid_row, index, fx, fz)
		var local_dirt := _bilinear(dirt, grid_row, index, fx, fz)
		var world_x := origin_x + local_x
		var world_z := origin_z + local_z
		var offset := written * FLOATS_PER_INSTANCE
		var clump_height := _write_clump_attributes(buffer, offset, world_x, world_z, local_moisture, local_dirt, colour_random)
		var scale := lerpf(0.8, 1.15, size_random) * lerpf(0.85, 1.1, local_moisture) * lerpf(0.55, 1.0, grass_coverage)
		var height_scale := scale * clump_height
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, height_scale, scale))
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
		buffer[offset + 13] = colour_random
		buffer[offset + 14] = float(i) / candidate_count
		written += 1
	buffer.resize(written * FLOATS_PER_INSTANCE)
	return buffer


## Write the dryness and flags directly and return the height multiplier,
## avoiding a temporary Dictionary per clump.
static func _write_clump_attributes(buffer: PackedFloat32Array, offset: int, world_x: float,
		world_z: float, moisture: float, dirt: float, random_value: float) -> float:
	var clump_height := _clump_height_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5
	var clump_hue := _clump_hue_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5
	var height_scale := lerpf(0.75, 1.3, smoothstep(0.25, 0.75, clump_height)) * lerpf(0.9, 1.1, random_value)
	var dryness := 1.0 - smoothstep(0.2, 0.8, moisture)
	dryness = clampf(dryness + (clump_hue - 0.5) * 1.1 + dirt * 0.4, 0.0, 1.0)
	var flags := 0.0
	var stalk_value := (_stalk_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5) * 0.75 + random_value * 0.25 + dryness * 0.15
	if stalk_value > 0.58:
		flags += FLAG_STALKS
	var weed_value := (_weed_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5) * 0.85 + random_value * 0.15
	if weed_value > 0.62:
		flags += FLAG_WEEDS
	buffer[offset + 12] = dryness
	buffer[offset + 15] = flags
	return height_scale


static func _ensure_clump_noises() -> void:
	if _noise_seed == WorldGen.world_seed:
		return
	_clump_height_noise = _make_noise(WorldGen.world_seed + 201, 0.11)
	_clump_hue_noise = _make_noise(WorldGen.world_seed + 202, 0.07)
	_stalk_noise = _make_noise(WorldGen.world_seed + 203, 0.16)
	_weed_noise = _make_noise(WorldGen.world_seed + 204, 0.22)
	_noise_seed = WorldGen.world_seed


static func _make_noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 2
	return noise


static func _bilinear(values: PackedFloat32Array, row: int, index: int, fx: float, fz: float) -> float:
	var top := lerpf(values[index], values[index + 1], fx)
	var bottom := lerpf(values[index + row], values[index + row + 1], fx)
	return lerpf(top, bottom, fz)
