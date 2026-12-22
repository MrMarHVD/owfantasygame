class_name GrassField
extends Node3D
## GPU-instanced grass around the camera.
##
## Each grass tile has meadow grass, low woodland sedges or both. Each layer
## uses a MultiMeshInstance3D with transforms built on WorkerThreadPool from
## WorldGen/TerrainSurface (no grass on steep slopes or dirt). Instances are
## stored in random-rank order, so lowering visible_instance_count thins a tile
## uniformly; the shader additionally shrinks clumps by rank and distance so the
## density fades out smoothly instead of popping.
##
## Clump attributes (Ghost of Tsushima style) are computed here per instance
## rather than per vertex in the shader: low-frequency noise picks coherent
## patches of taller/shorter grass (baked into the instance's vertical scale),
## drier/lusher hue, and whether seed stalks or weed rosettes are shown.

## Tile-local circles also let companion herbs follow the same clearings.
signal tile_cleared(coord: Vector2i, center: Vector2, radius: float)

@export var material: Material
@export var tile_size := 16.0
## Grass is drawn out to this distance; the shader fades it before this.
@export var radius := 144.0
## Clumps per square metre at full density (close to the camera).
@export var max_density := 8.0
## Fraction of max density kept at the far edge.
@export var far_density_fraction := 0.1
## Distance where density starts dropping.
@export var density_falloff_start := 24.0
## Tiles closer than this retain every blade. The closest use curved blades.
@export var high_detail_distance := 11.0
@export var max_concurrent_builds := 3
@export var max_tiles_applied_per_frame := 4

# The outer ring uses only low-detail clumps at the far density.
const DENSITY_FALLOFF_END := 58.0
const LOD_STEP := 0.5
const FLOATS_PER_INSTANCE := 16  # 12 transform + 4 custom data.
## Custom data .a flag values (summed): seed stalks shown, weed rosette shown.
const FLAG_STALKS := 0.5
const FLAG_WEEDS := 0.25


## Retain the worker buffer only while the tile is resident. Assigning a
## different mesh to a populated MultiMesh forces a synchronous GPU readback
## in Godot 4.8 Forward+. Build the new LOD directly from the same clumps.
class Tile extends MultiMeshInstance3D:
	var clumps: PackedFloat32Array
	var meshes: Array
	var understory: Tile
	var cells: Array[Tile] = []
	var cell_min: Vector2
	# The first layer tracks the decision shared by the entire tile.
	var lod_level := -1
	var lod_density := -1.0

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

const MEADOW := ["bent", "fescue", "oat"]
var _profiles := []
var _high_mesh: ArrayMesh:
	get: return _profiles[0][0]
var _middle_mesh: ArrayMesh:
	get: return _profiles[0][1]
var _low_mesh: ArrayMesh:
	get: return _profiles[0][2]
var _sedge_high: ArrayMesh
var _sedge_middle: ArrayMesh
var _sedge_low: ArrayMesh
## tile coord -> Tile.
var _tiles := {}
## Scene-local, in tile coordinates (x, z, radius).
var clearings: Dictionary[Vector2i, PackedVector3Array] = {}
## tile coord -> task id.
var _building := {}
## tile coord -> meadow and woodland buffers.
var _finished := {}
var _finished_mutex := Mutex.new()
var _focus := Vector3.ZERO
var _last_player := Vector3.INF
var _tiles_current := false
var _lod_center := Vector2.ZERO
var _last_radius := -1.0
var _last_lod := Vector4.ZERO
var _scan_center := Vector2.ZERO
var _scan_margin := 0.0
var _pending_tiles: Array[Vector2i] = []


func _ready() -> void:
	TerrainSurface.warm_up()
	_ensure_clump_noises()
	_profiles.clear()
	for kind: String in MEADOW:
		var meshes: Array[ArrayMesh] = []
		for level in 3:
			meshes.append(GrassMeshBuilder.meadow_patch(kind, level, false))
		_profiles.append(meshes)
	# Short, broad, arching woodland sedges. No dormant stalk or rosette
	# geometry. The wider distant blades need only a triangle apiece.
	var sedge := GrassMeshBuilder.PatchSettings.new()
	sedge.seed_value = 37
	sedge.grass_blades = 12
	sedge.grass_segments = 2
	sedge.blade_height = Vector2(0.15, 0.34)
	sedge.blade_width = Vector2(0.022, 0.038)
	sedge.patch_radius = 0.31
	sedge.stalks = 0
	sedge.weed_leaves = 0
	_sedge_high = GrassMeshBuilder.build_patch(sedge)
	sedge.grass_segments = 1
	sedge.blade_width *= 1.16
	_sedge_middle = GrassMeshBuilder.build_patch(sedge)
	sedge.grass_blades = 4
	sedge.blade_height = Vector2(0.2, 0.34)
	sedge.blade_width = Vector2(0.051, 0.071)
	_sedge_low = GrassMeshBuilder.build_patch(sedge)
	_profiles.append([_sedge_high, _sedge_middle, _sedge_low])


func _exit_tree() -> void:
	for task_id: int in _building.values():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_building.clear()


## Called every frame by World. `focus` is the camera, `player_position` is
## used by the shader to push grass aside.
func update_focus(focus: Vector3, player_position: Vector3) -> void:
	var lod := Vector4(high_detail_distance, density_falloff_start, far_density_fraction, tile_size)
	if material is ShaderMaterial:
		var shader := material as ShaderMaterial
		if player_position != _last_player:
			shader.set_shader_parameter("player_position", player_position)
			_last_player = player_position
		if radius != _last_radius or lod != _last_lod:
			shader.set_shader_parameter("density_falloff_start", density_falloff_start)
			shader.set_shader_parameter("far_density_fraction", far_density_fraction)
			shader.set_shader_parameter("density_falloff_end", DENSITY_FALLOFF_END)
			shader.set_shader_parameter("fade_start", (radius - 2.0) * 0.75)
			shader.set_shader_parameter("fade_end", radius - 2.0)

	# Tile requests and LOD depend only on horizontal camera position. Wind
	# and player displacement still update when the camera is stationary.
	if _tiles_current and focus.x == _focus.x and focus.z == _focus.z and radius == _last_radius and lod == _last_lod:
		return
	if radius != _last_radius or tile_size != _last_lod.w:
		_scan_margin = 0.0
	# Round conservatively towards the camera. The shader still shrinks
	# each blade at the exact distance between these half-metre updates.
	var center := Vector2(focus.x, focus.z)
	var refresh := radius != _last_radius or lod != _last_lod \
			or center.distance_squared_to(_lod_center) >= LOD_STEP * LOD_STEP
	_focus = focus
	_last_radius = radius
	_last_lod = lod
	# Reuse the nearest-first queue while workers fill the extended ring.
	# A stationary camera needs no rescans or LOD updates between results.
	if center.distance_to(_scan_center) >= _scan_margin:
		_scan_missing_tiles()
		_tiles_current = false
	if not _tiles_current:
		refresh = _apply_finished_tiles() or refresh
		while not _pending_tiles.is_empty() and _building.size() < max_concurrent_builds:
			var coord: Vector2i = _pending_tiles.pop_back()
			_building[coord] = WorkerThreadPool.add_task(_build_tile_task.bind(coord), false, "grass tile")
		_tiles_current = _pending_tiles.is_empty() and _building.is_empty()
	if refresh:
		_lod_center = center
		_update_tile_lod()


func _scan_missing_tiles() -> void:
	var center := Vector2i(floori(_focus.x / tile_size), floori(_focus.z / tile_size))
	var tile_reach := ceili(radius / tile_size) + 1
	# The camera must travel at least this far before any missing tile can
	# enter range. Half the unload margin also protects tiles dropped between
	# scans, even if the camera turns back immediately.
	_scan_center = Vector2(_focus.x, _focus.z)
	_scan_margin = tile_size * 0.5
	_pending_tiles.clear()
	for offset_z in range(-tile_reach, tile_reach + 1):
		for offset_x in range(-tile_reach, tile_reach + 1):
			var coord := center + Vector2i(offset_x, offset_z)
			if _tiles.has(coord) or _building.has(coord):
				continue
			var distance := _tile_distance(coord)
			if distance > radius:
				_scan_margin = minf(_scan_margin, distance - radius - 0.001)
				continue
			_pending_tiles.append(coord)
	_pending_tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _tile_distance(a) > _tile_distance(b))


func _tile_distance(coord: Vector2i) -> float:
	var min_x := coord.x * tile_size
	var min_z := coord.y * tile_size
	var dx := maxf(maxf(min_x - _focus.x, 0.0), _focus.x - (min_x + tile_size))
	var dz := maxf(maxf(min_z - _focus.z, 0.0), _focus.z - (min_z + tile_size))
	return Vector2(dx, dz).length()


## Density fraction (0..1) at a horizontal distance from the camera. Must match
## the shader's density curve.
func density_at(distance: float) -> float:
	var end := radius - 2.0
	if distance >= end:
		return 0.0
	var thinning := maxf(0.01, minf(end, DENSITY_FALLOFF_END) - density_falloff_start)
	var t := smoothstep(0.0, thinning, distance - density_falloff_start)
	return lerpf(1.0, far_density_fraction, t)


func _update_tile_lod() -> void:
	for coord: Vector2i in _tiles.keys():
		var tile: Tile = _tiles[coord]
		var distance := _tile_distance(coord)
		if distance > radius + tile_size - LOD_STEP:
			tile.queue_free()
			_tiles.erase(coord)
			continue
		# A camera at a grid corner used to promote four whole 16 m tiles
		# to curved blades. Only split the closest tiles, then keep their
		# cells to the outer detail boundary so a step back won't rebuild.
		if distance < minf(6.0, high_detail_distance) + LOD_STEP and tile.cells.is_empty() and not tile.clumps.is_empty():
			_split_near(tile)
		if not tile.cells.is_empty():
			if distance < high_detail_distance + LOD_STEP:
				for cell in tile.cells:
					_set_lod(cell, _cell_distance(cell))
				continue
			for cell in tile.cells:
				cell.queue_free()
			tile.cells.clear()
		_set_lod(tile, distance)


## Partition existing transform rows without changing the generation seed,
## order of density ranks, wind phase, or position of a single grass clump.
func _split_near(tile: Tile) -> void:
	var layer := tile
	var size := tile_size / 4.0
	while layer:
		var groups: Dictionary[Vector2i, Tile] = {}
		var data := layer.clumps
		for i in range(0, data.size(), FLOATS_PER_INSTANCE):
			var key := Vector2i(int(data[i + 3] / size), int(data[i + 11] / size))
			if not groups.has(key):
				groups[key] = _make_layer(PackedFloat32Array(), layer.meshes)
			groups[key].clumps.append_array(data.slice(i, i + FLOATS_PER_INSTANCE))
		for key: Vector2i in groups:
			var cell := groups[key]
			cell.cell_min = Vector2(tile.position.x, tile.position.z) + Vector2(key) * size
			tile.add_child(cell)
			tile.cells.append(cell)
		layer.multimesh = null
		layer.lod_level = -1
		layer = layer.understory


func _cell_distance(cell: Tile) -> float:
	var point := Vector2(_focus.x, _focus.z)
	return point.distance_to(point.clamp(cell.cell_min, cell.cell_min + Vector2.ONE * (tile_size / 4.0)))


func _set_lod(tile: Tile, distance: float) -> void:
	distance = maxf(0.0, distance - LOD_STEP)
	var level := 2
	if distance < minf(6.0, high_detail_distance):
		level = 0
	elif distance < high_detail_distance:
		level = 1
	# The outer ring has constant density. Revisit its sorted ranks only
	# when the exact cutoff changes or a mesh switch creates a new batch.
	var density := density_at(distance)
	if tile.lod_level == level and tile.lod_density == density:
		return
	tile.lod_level = level
	tile.lod_density = density
	while tile:
		_set_layer_lod(tile, level, density)
		tile = tile.understory


func _set_layer_lod(tile: Tile, level: int, density: float) -> void:
	var mesh: ArrayMesh = tile.meshes[level]
	if not tile.multimesh or tile.multimesh.mesh != mesh:
		tile.select_mesh(mesh)
	var batch := tile.multimesh
	# Mixed tiles split a single stream. Ranks within a layer are sorted
	# but uneven, so multiplying density by count can drop visible clumps.
	var wanted := batch.instance_count
	if density == 0.0:
		wanted = 0
	elif density < 1.0:
		var low := 0
		while low < wanted:
			var mid := (low + wanted) >> 1
			if tile.clumps[mid * FLOATS_PER_INSTANCE + 14] <= density:
				low = mid + 1
			else:
				wanted = mid
	if batch.visible_instance_count != wanted:
		batch.visible_instance_count = wanted


func _make_layer(buffer: PackedFloat32Array, meshes: Array) -> Tile:
	var tile := Tile.new()
	tile.clumps = buffer
	tile.meshes = meshes
	tile.material_override = material
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile.extra_cull_margin = 1.5
	return tile


## Remove roots from the resident layers and their high-detail partitions.
## Filter future worker results on arrival so jobs already running are safe.
func clear_clumps(point: Vector3, reach: float) -> void:
	var center := Vector2(point.x, point.z)
	var first := Vector2i(((center - Vector2.ONE * reach) / tile_size).floor())
	var last := Vector2i(((center + Vector2.ONE * reach) / tile_size).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coord := Vector2i(x, z)
			var local := center - Vector2(coord) * tile_size
			if local.distance_to(local.clamp(Vector2.ZERO, Vector2.ONE * tile_size)) >= reach:
				continue
			var circle := Vector3(local.x, local.y, reach)
			var circles: PackedVector3Array = clearings.get(coord, PackedVector3Array())
			if circles.has(circle):
				continue
			circles.append(circle)
			clearings[coord] = circles
			var tile: Tile = _tiles.get(coord)
			if tile:
				var cut := PackedVector3Array([circle])
				var layer := tile
				while layer:
					_trim_layer(layer, cut, tile.lod_level, tile.lod_density)
					layer = layer.understory
				for cell in tile.cells:
					_trim_layer(cell, cut, cell.lod_level, cell.lod_density)
			tile_cleared.emit(coord, local, reach)


func _trim_layer(layer: Tile, cut: PackedVector3Array, level: int, density: float) -> void:
	var trimmed := remove_cleared(layer.clumps, cut)
	if trimmed.size() == layer.clumps.size():
		return
	layer.clumps = trimmed
	if layer.multimesh and level >= 0:
		layer.multimesh = null
		_set_layer_lod(layer, level, density)


## Copy consecutive runs to retain density rank, species and wind phase.
static func remove_cleared(buffer: PackedFloat32Array, circles: PackedVector3Array) -> PackedFloat32Array:
	var kept := PackedFloat32Array()
	var start := 0
	for i in range(0, buffer.size(), FLOATS_PER_INSTANCE):
		var root := Vector2(buffer[i + 3], buffer[i + 11])
		for circle in circles:
			if root.distance_squared_to(Vector2(circle.x, circle.y)) < circle.z * circle.z:
				kept.append_array(buffer.slice(start, i))
				start = i + FLOATS_PER_INSTANCE
				break
	if start == 0:
		return buffer
	kept.append_array(buffer.slice(start))
	return kept


func _apply_finished_tiles() -> bool:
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
		var layers: Array = _finished[coord]
		_finished.erase(coord)
		_finished_mutex.unlock()
		var distance := _tile_distance(coord)
		if distance > radius + tile_size:
			continue
		var tile: Tile
		var last: Tile
		for i in layers.size():
			if clearings.has(coord):
				layers[i] = remove_cleared(layers[i], clearings[coord])
			if layers[i].is_empty():
				continue
			var layer := _make_layer(layers[i], _profiles[i])
			if not tile:
				tile = layer
			else:
				last.understory = layer
				tile.add_child(layer)
			last = layer
		# Keep an empty tile resident so the streamer does not repeatedly
		# request dry cliffs or submerged terrain.
		if not tile:
			tile = _make_layer(layers[0], _profiles[0])
		tile.name = "GrassTile_%d_%d" % [coord.x, coord.y]
		tile.position = Vector3(coord.x * tile_size, 0.0, coord.y * tile_size)
		add_child(tile)
		_tiles[coord] = tile
		applied += 1
	return applied > 0


## Runs on a worker thread: generates the instance buffer for one tile.
func _build_tile_task(coord: Vector2i) -> void:
	var sedges := PackedFloat32Array()
	var layers := _build_layers(coord, tile_size, max_density, sedges, true)
	_finished_mutex.lock()
	_finished[coord] = layers
	_finished_mutex.unlock()


## Thread-safe. Instance transforms are relative to the tile origin.
## Custom data: r = dryness (0 lush .. 1 dry), g = random, b = rank (0..1),
## a = FLAG_STALKS / FLAG_WEEDS sum.
## Returns meadow clumps and writes woodland clumps into sedges.
static func build_tile_buffer(coord: Vector2i, size: float, density: float,
		sedges := PackedFloat32Array()) -> PackedFloat32Array:
	return _build_layers(coord, size, density, sedges, false)[0]


## A single ranked sample stream partitions directly into species on
## workers. Surveys request the same stream in one combined meadow layer.
static func _build_layers(coord: Vector2i, size: float, density: float,
		sedges: PackedFloat32Array, split: bool) -> Array:
	var layers := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), sedges]
	var origin_x := coord.x * size
	var origin_z := coord.y * size
	var cells := int(size)
	var spacing := size / cells
	var row := cells + 3  # Extra ring for slope differences.

	var sampler := WorldGen.HeightSampler.new()
	var heights := PackedFloat32Array()
	heights.resize(row * row)
	for gz in row:
		for gx in row:
			heights[gz * row + gx] = sampler.get_height(origin_x + (gx - 1) * spacing, origin_z + (gz - 1) * spacing)

	# All roots share this tile's small set of nearby basins. Reuse grid
	# heights for both shores and reject fully submerged tiles up front.
	var lakes := WorldGen.lakes_in_rect(Rect2(origin_x, origin_z, size, size))
	var near_water := not lakes.is_empty()
	var clearings := WorldGen.ClearingSampler.new()
	# The 16 m tiles nest in the chunk owning the entire landmark apron.
	var owner := WorldGen.chunk_coord_for(Vector3(origin_x + size * 0.5, 0, origin_z + size * 0.5))
	var ruin := RuinSites.site(owner)
	var cave := CaveSites.site(owner)
	var grid_row := cells + 1
	var coverage := PackedFloat32Array()
	var shade := PackedFloat32Array()
	shade.resize(grid_row * grid_row)
	var wooded := false
	var has_meadow := false
	var moisture := PackedFloat32Array()
	var dirt := PackedFloat32Array()
	coverage.resize(grid_row * grid_row)
	moisture.resize(grid_row * grid_row)
	dirt.resize(grid_row * grid_row)
	for z in grid_row:
		for x in grid_row:
			var sample := (z + 1) * row + (x + 1)
			if heights[sample] < WorldGen.SEA_LEVEL + TerrainSurface.OCEAN_SAND.y:
				near_water = true
			var normal := Vector3(heights[sample - 1] - heights[sample + 1], 2.0 * spacing, heights[sample - row] - heights[sample + row]).normalized()
			var slope_degrees := rad_to_deg(acos(clampf(normal.y, -1.0, 1.0)))
			var world_x := origin_x + x * spacing
			var world_z := origin_z + z * spacing
			if near_water:
				var level := TerrainSurface.water_plane(world_x, world_z, lakes)
				if heights[sample] <= level:
					continue
			if not cave.is_empty() and CaveSites.reserved(Vector2(world_x, world_z) - cave.center):
				continue
			var cover := TerrainSurface.get_cover(world_x, world_z, clearings, slope_degrees,
					heights[sample] - WorldGen.SEA_LEVEL)
			if not ruin.is_empty():
				var distance := Vector2(world_x, world_z).distance_to(ruin.center)
				cover.a *= smoothstep(5.5, 9.0, distance)
			var index := z * grid_row + x
			coverage[index] = cover.a
			moisture[index] = cover.r
			dirt[index] = cover.g
			if cover.b > 0.0 and cover.a > 0.0:
				# Damp hummocks carry taller tufts. Keep a low sedge layer in
				# dry pockets too, including where meadow dirt is normally bare.
				wooded = true
				var tuft := smoothstep(-0.45, 0.55, _clump_height_noise.get_noise_2d(world_x, world_z))
				var canopy := smoothstep(0.02, 0.83, cover.b)
				shade[index] = canopy * cover.a * (0.33 + 0.27 * tuft)
				coverage[index] *= 1.0 - canopy
				moisture[index] += (1.0 - cover.r) * 0.36 * canopy
			if coverage[index] > 0.0:
				has_meadow = true

	if not wooded and not has_meadow:
		sedges.clear()
		return layers

	var rng := RandomNumberGenerator.new()
	rng.seed = hash([WorldGen.world_seed, coord.x, coord.y, 7717])
	var candidate_count := int(size * size * density)
	var counts := [0, 0, 0, 0]
	if has_meadow:
		for j in (MEADOW.size() if split else 1):
			layers[j].resize(candidate_count * FLOATS_PER_INSTANCE)
	if wooded:
		sedges.resize(candidate_count * FLOATS_PER_INSTANCE)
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
		var grass_coverage := _bilinear(coverage, grid_row, index, fx, fz) if has_meadow else 0.0
		# Thin, ragged edges near dirt and rock instead of a hard border.
		var sedge_coverage := _bilinear(shade, grid_row, index, fx, fz) if wooded else 0.0
		if keep_random >= sedge_coverage + grass_coverage * 1.15:
			continue
		# Match TerrainMesher's alternating diagonals. A bilinear quad can
		# leave a root suspended above the rendered triangle on a ridge.
		var even := (x + z) % 2 == 0
		var right := fx + fz > 1.0 if even else fx > fz
		var bottom := right if even else not right
		var h := (z + 1 + int(bottom)) * row + x + 1 + int(right)
		var dx := (heights[h + 1 - int(right)] - heights[h - int(right)]) / spacing
		var dz := (heights[h + row * (1 - int(bottom))] - heights[h - row * int(bottom)]) / spacing
		var height := heights[h] + spacing * (dx * (fx - int(right)) + dz * (fz - int(bottom)))
		if near_water:
			# Test after interpolation so no grass leaks across a wet cell
			# edge. Match the sediment fade without changing RNG consumption.
			var level := TerrainSurface.water_plane(origin_x + local_x, origin_z + local_z, lakes)
			var band := TerrainSurface.LAKE_SAND if level > WorldGen.SEA_LEVEL else TerrainSurface.OCEAN_SAND
			var coverage_scale := smoothstep(band.x, band.y, height - level)
			if keep_random >= (sedge_coverage + grass_coverage * 1.15) * coverage_scale:
				continue
			sedge_coverage *= coverage_scale
		var local_moisture := _bilinear(moisture, grid_row, index, fx, fz)
		var width: float
		var rise: float
		var species := 0
		var attributes: Vector3
		if keep_random < sedge_coverage:
			species = MEADOW.size()
			width = .94 + size_random * .36
			rise = (.38 + sedge_coverage) * (.7 + .65 * size_random)
			attributes = Vector3(1, clampf(.78 - local_moisture + colour_random * .32, 0.0, 1.0), 0)
		else:
			var local_dirt := _bilinear(dirt, grid_row, index, fx, fz)
			attributes = _clump_attributes(origin_x + local_x, origin_z + local_z, local_moisture, local_dirt, colour_random)
			# Oats grow in seeding stands. Fescue takes the dry breaks,
			# with scattered neighbours mixed in at the edges.
			if split:
				if attributes.z >= FLAG_STALKS:
					species = 2
				elif attributes.y > .47 + colour_random * .18:
					species = 1
			width = lerpf(.8, 1.15, size_random) * lerpf(.85, 1.1, local_moisture) * lerpf(.55, 1.0, grass_coverage)
			rise = width * attributes.x
		# Shear the crown along the terrain without tipping the blades.
		var c := cos(yaw) * width
		var s := sin(yaw) * width
		var k: int = counts[species] * FLOATS_PER_INSTANCE
		var buffer: PackedFloat32Array = layers[species]
		buffer[k] = c
		buffer[k + 1] = 0.0
		buffer[k + 2] = s
		buffer[k + 3] = local_x
		buffer[k + 4] = dx * c - dz * s
		buffer[k + 5] = rise
		buffer[k + 6] = dx * s + dz * c
		buffer[k + 7] = height - .012
		buffer[k + 8] = -s
		buffer[k + 9] = 0.0
		buffer[k + 10] = c
		buffer[k + 11] = local_z
		buffer[k + 12] = attributes.y
		buffer[k + 13] = colour_random
		buffer[k + 14] = float(i) / candidate_count
		buffer[k + 15] = attributes.z
		counts[species] += 1
	for j in layers.size():
		layers[j].resize(counts[j] * FLOATS_PER_INSTANCE)
	return layers


## Returns height multiplier, dryness and flags without per-clump allocations.
static func _clump_attributes(world_x: float, world_z: float, moisture: float, dirt: float, random_value: float) -> Vector3:
	var clump_height := _clump_height_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5
	var clump_hue := _clump_hue_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5
	var height_scale := lerpf(0.75, 1.3, smoothstep(0.25, 0.75, clump_height)) * lerpf(0.9, 1.1, random_value)
	var dryness := 1.0 - smoothstep(0.2, 0.8, moisture)
	dryness = clampf(dryness + (clump_hue - 0.5) * 1.1 + dirt * 0.4, 0.0, 1.0)
	var flags := 0.0
	var stalk_value := (_stalk_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5) * 0.75 + random_value * 0.25 + dryness * 0.15
	if stalk_value > 0.68:
		flags += FLAG_STALKS
	var weed_value := (_weed_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5) * 0.85 + random_value * 0.15
	if weed_value > 0.62:
		flags += FLAG_WEEDS
	return Vector3(height_scale, dryness, flags)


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
