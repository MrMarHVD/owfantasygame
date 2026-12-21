class_name WorldGen
extends RefCounted
## Deterministic world sampling shared by terrain, vegetation and gameplay.
## Every query is a pure function of (world_seed, x, z), so any system can ask
## for the ground height or biome anywhere without the terrain being loaded.
##
## Coordinates: Godot world space, metres, Y up. Infinite unless an atlas is installed.

enum Biome { GRASSLAND, FOREST }

const CHUNK_SIZE := 64.0
const SEA_LEVEL := -32.0
const LAKE_CELL := 336.0
const LAKE_FEATHER := 36.0

## Set before the world enters the tree and restore after all workers exit.
const AtlasLand := preload("res://scripts/world/atlas/land.gd")
static var atlas: AtlasLand:
	set(value):
		atlas = value
		if atlas:
			_prepare_basins()

# One jittered candidate per cell. Keep even the largest clearing's feather
# inside the cell so each sample needs just one hash, including at seams.
const _CLEARING_SALT := 587
const _CLEARING_CELL := 120.0
const _CLEARING_MARGIN := 29.0

static var world_seed := 1337:
	set(value):
		world_seed = value
		_noises_ready = false
		if atlas:
			_prepare_basins()

static var _lake_noise: FastNoiseLite
static var _ocean_noise: FastNoiseLite
static var _noises_ready := false
static var _continent_noise: FastNoiseLite
static var _hill_noise: FastNoiseLite
static var _detail_noise: FastNoiseLite
static var _warp_noise: FastNoiseLite
static var _moisture_noise: FastNoiseLite
static var _ridge_noise: FastNoiseLite
static var _forest_noise: FastNoiseLite
static var _clearing_noise: FastNoiseLite


## Low frequencies define continents. Two shorter displacements cut bays
## into the shelf. The sign governs the shoreline at every terrain LOD.
static func _coast(x: float, z: float) -> float:
	var coast := _ocean_noise.get_noise_2d(x + 4200.0, z + 4000.0)
	# A new seed must never begin under water. Fade this lower bound out
	# before the first kilometre, leaving the default seed unaffected.
	if coast < 0.27 and x * x + z * z < 900.0 * 900.0:
		coast = lerpf(0.27, coast, smoothstep(420.0, 900.0, sqrt(x * x + z * z)))
	return coast


static func _prepare_basins() -> void:
	if not _noises_ready:
		_ensure_noises()
	atlas.plan_basins(world_seed, LAKE_CELL, LAKE_FEATHER, _land_height)


## One jittered candidate per 336 m cell. The entire rim and its outer
## feather stay inside the cell, so height needs just one local lookup.
static func _lake(cell: Vector2i, point: Vector2, enumerate: bool) -> Vector4:
	if atlas:
		return atlas.basins.get(cell, Vector4.ZERO)
	var bits := hash(hash(cell) ^ world_seed)
	if (bits & 7) < 3:
		return Vector4.ZERO
	var size := float((bits >> 3) & 255) / 255.0
	var radius := 26.0 + 48.0 * size * size
	var margin := radius + LAKE_FEATHER
	var jitter := Vector2((bits >> 11) & 1023, (bits >> 21) & 1023) / 1023.0
	var center := Vector2(cell) * LAKE_CELL + Vector2.ONE * margin + jitter * (LAKE_CELL - 2.0 * margin)
	if not enumerate and point.distance_squared_to(center) >= margin * margin:
		return Vector4.ZERO
	if center.length_squared() < 225.0 ** 2 or center.distance_squared_to(Vector2(29, 210)) < 150.0 ** 2:
		return Vector4.ZERO
	if _coast(center.x, center.y) < 0.27:
		return Vector4.ZERO
	# Cut below local ground. Both geometry and water use the same rounded
	# level even when sampling across a streamed cell boundary.
	var ground := _land_height(center.x, center.y)
	var level := ground - 2.0 - maxf(0.0, ground * 0.18)
	if level <= SEA_LEVEL + 12.0:
		return Vector4.ZERO
	return Vector4(center.x, center.y, radius, level)


static func _lake_at(x: float, z: float) -> Vector4:
	var cell := Vector2i(floori(x / LAKE_CELL), floori(z / LAKE_CELL))
	return _lake(cell, Vector2(x, z), false)


static func get_height(x: float, z: float) -> float:
	if not _noises_ready:
		_ensure_noises()
	return _land_height(x, z, _lake_at(x, z))


static func _carve_lake(x: float, z: float, height: float, lake: Vector4) -> float:
	var local := Vector2(x - lake.x, z - lake.y)
	var outer := lake.z + LAKE_FEATHER
	# Each basin has an independent long axis. Small coves and peninsulas
	# break up the waterline without cutting across its enclosing disk.
	var axis := Vector2.from_angle(lake.x + lake.y)
	var transverse := local.normalized().dot(axis)
	var inlet := _lake_noise.get_noise_2d(x, z)
	var edge := lake.z * clampf(0.73 - transverse * transverse * 0.30 + inlet * 0.29, 0.37, 0.81)
	var distance := local.length()
	var shore := distance - edge
	var depth := lake.z * 0.14
	var bed := -depth * smoothstep(0.0, edge + 2.0, 2.0 - shore)
	# Blend back into existing slopes beyond the shallows. Only raise the
	# ground on downhill banks where a level lake would otherwise spill.
	var lip := lake.w + 1.5
	var bank := lake.w + bed + 1.5 * smoothstep(-1.0, 5.0, shore)
	bank = lerpf(bank, maxf(height, lip), smoothstep(edge + 4.0, lake.z + 18.0, distance))
	return lerpf(bank, height, smoothstep(lake.z, outer, distance))


## One sampler per worker job caches the surrounding lake cell. The bank
## evaluation and ground samples are identical to point queries.
class HeightSampler:
	var _cell := Vector2i.MAX
	var _seed := 0
	var _lake := Vector4.ZERO

	func get_height(x: float, z: float) -> float:
		var cell := Vector2i(floori(x / LAKE_CELL), floori(z / LAKE_CELL))
		if cell != _cell or _seed != WorldGen.world_seed:
			_cell = cell
			_seed = WorldGen.world_seed
			if not WorldGen._noises_ready:
				WorldGen._ensure_noises()
			_lake = WorldGen._lake(cell, Vector2.ZERO, true)
		return WorldGen._land_height(x, z, _lake)

	func get_normal(x: float, z: float, step := 0.5) -> Vector3:
		return Vector3(get_height(x - step, z) - get_height(x + step, z), 2.0 * step,
				get_height(x, z - step) - get_height(x, z + step)).normalized()


## For users already holding the actual ground height, skip evaluating
## the terrain noise again. Dry land has no finite surface.
static func get_water_level_at_height(x: float, z: float, height: float) -> float:
	if not _noises_ready:
		_ensure_noises()
	return _surface(x, z, height, _lake_at(x, z))


static func _surface(x: float, z: float, height: float, lake: Vector4) -> float:
	if height < SEA_LEVEL:
		return SEA_LEVEL
	if height < lake.w and Vector2(x - lake.x, z - lake.y).length_squared() < lake.z * lake.z:
		return lake.w
	return -INF


static func get_water_level(x: float, z: float) -> float:
	if not _noises_ready:
		_ensure_noises()
	var lake := _lake_at(x, z)
	return _surface(x, z, _land_height(x, z, lake), lake)


static func get_water_depth(x: float, z: float) -> float:
	if not _noises_ready:
		_ensure_noises()
	var lake := _lake_at(x, z)
	var height := _land_height(x, z, lake)
	return maxf(0.0, _surface(x, z, height, lake) - height)


static func lakes_in_rect(rect: Rect2) -> Array[Dictionary]:
	if not _noises_ready:
		_ensure_noises()
	var lakes: Array[Dictionary] = []
	for x in range(floori(rect.position.x / LAKE_CELL), floori(rect.end.x / LAKE_CELL) + 1):
		for z in range(floori(rect.position.y / LAKE_CELL), floori(rect.end.y / LAKE_CELL) + 1):
			var lake := _lake(Vector2i(x, z), Vector2.ZERO, true)
			var center := Vector2(lake.x, lake.y)
			if lake.z > 0.0 and center.distance_squared_to(center.clamp(rect.position, rect.end)) <= lake.z * lake.z:
				lakes.append({"center": center, "radius": lake.z, "level": lake.w})
	return lakes


static func _dry_clearing(center: Vector2) -> bool:
	if get_water_depth(center.x, center.y) > 0.0:
		return false
	for i in 8:
		var p := center + Vector2.from_angle(i * TAU / 8.0) * 6.0
		if get_water_depth(p.x, p.y) > 0.0:
			return false
	return true


static func _land_height(x: float, z: float, lake := Vector4.ZERO) -> float:
	var distance := 0.0
	if atlas:
		distance = atlas.coast.distance(x, z)
		if distance <= 0.0:
			return SEA_LEVEL + 0.105 * distance
	var warp_x := _warp_noise.get_noise_2d(x, z) * 40.0
	var warp_z := _warp_noise.get_noise_2d(x + 517.0, z - 291.0) * 40.0
	var wx := x + warp_x
	var wz := z + warp_z

	# Broad rolling landforms: long, gentle swells across hundreds of metres.
	var continent := _continent_noise.get_noise_2d(wx, wz)
	var height := continent * 24.0
	# The protected inland region always lies above the shelf after
	# allowing for both warp axes. Skip the ocean noise entirely there.
	var coast := 1.0
	if not atlas and x * x + z * z > 396.0 * 396.0:
		coast = _coast(x + warp_x * 0.4, z + warp_z * 0.4) + continent * 0.065
		if coast < 0.0:
			return SEA_LEVEL - 28.0 * (1.0 - exp(coast * 5.0)) + height * smoothstep(0.0, 0.3, -coast) * 0.25

	# Hills: amplitude is modulated by the continent value so some areas are
	# near-flat meadows and others become proper hill country.
	var hilliness := clampf(0.3 + continent * 1.1, 0.05, 1.0)
	var hills := _hill_noise.get_noise_2d(wx, wz)
	height += hills * 13.0 * hilliness

	# Ridges: sharp crests in hill country give steep, rocky slopes.
	if hilliness > 0.35:  # Below this, the ridge weight is exactly zero.
		var ridge := 1.0 - absf(_ridge_noise.get_noise_2d(wx, wz))
		height += ridge * ridge * ridge * 12.0 * smoothstep(0.35, 0.9, hilliness)

	# Small surface undulation so nothing is perfectly smooth up close.
	height += _detail_noise.get_noise_2d(x, z) * 0.35
	if atlas:
		var relief := 1.0 - absf(_ridge_noise.get_noise_2d(wx, wz))
		# Keep the long gradients but cut into jagged ridges and fill
		# hollows under the trail. Restore relief beyond the shoulders.
		var roads := atlas.roads
		var offset := roads.distance_to(Vector2(x, z))
		if offset < roads.RANGE:
			var natural := smoothstep(roads.HALF_WIDTH + 2.0, roads.RANGE, offset)
			height = lerpf(continent * 22.0 + 0.10 * hills, height, natural)
			relief = lerpf(0.74, relief, natural)
		height = SEA_LEVEL + atlas.elevation(x, z, distance, height, relief)
		if lake.z > 0.0 and Vector2(x - lake.x, z - lake.y).length_squared() < (lake.z + LAKE_FEATHER) ** 2:
			return _carve_lake(x, z, height, lake)
		return height
	if coast < 0.20:
		height = lerpf(SEA_LEVEL + coast * 140.0, height, smoothstep(0.0, 0.20, coast))
	if lake.z > 0.0:
		var outer := lake.z + LAKE_FEATHER
		if Vector2(x - lake.x, z - lake.y).length_squared() < outer * outer:
			return _carve_lake(x, z, height, lake)
	return height


## Surface normal from central differences of get_height.
static func get_normal(x: float, z: float, step := 0.5) -> Vector3:
	var height_left := get_height(x - step, z)
	var height_right := get_height(x + step, z)
	var height_back := get_height(x, z - step)
	var height_front := get_height(x, z + step)
	return Vector3(height_left - height_right, 2.0 * step, height_back - height_front).normalized()


## Slope in degrees (0 = flat, 90 = vertical).
static func get_slope_degrees(x: float, z: float) -> float:
	return rad_to_deg(acos(clampf(get_normal(x, z).y, -1.0, 1.0)))


## Moisture in [0, 1]; drives vegetation density and colour variation.
static func get_moisture(x: float, z: float) -> float:
	if not _noises_ready:
		_ensure_noises()
	return clampf(_moisture_noise.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)


static func get_biome(x: float, z: float) -> Biome:
	return Biome.FOREST if get_forest_weight(x, z) >= 0.5 else Biome.GRASSLAND


## Broad woodland boundaries, independent of any breaks in the canopy.
static func get_forest_weight(x: float, z: float) -> float:
	if not _noises_ready:
		_ensure_noises()
	# Offset keeps the starting meadow open on the default seed.
	var noise := _forest_noise.get_noise_2d(x + 1022.0, z)
	if atlas:
		return atlas.forest_weight(x, z, noise)
	return smoothstep(0.07, 0.22, noise)


## 1 at the heart of a glade, tapering to 0 at the treeline. The noise
## perturbs the perimeter by up to 4 m, leaving the centre fully open.
static func get_clearing_weight(x: float, z: float) -> float:
	var cell := Vector2i(floori(x / _CLEARING_CELL), floori(z / _CLEARING_CELL))
	var bits := chunk_seed(cell, _CLEARING_SALT)
	var centre := _clearing_centre(cell, bits)
	var distance := Vector2(x, z).distance_to(centre)
	var radius := _clearing_radius(bits)
	if distance >= radius + 7.0 or get_forest_weight(centre.x, centre.y) < 1.0:
		return 0.0
	return _clearing_profile(x, z, distance, radius)


## Density and shade shared by trees, understory and terrain.
static func get_canopy(x: float, z: float) -> float:
	var weight := get_forest_weight(x, z)
	if weight == 0.0:
		return 0.0
	return weight * (1.0 - get_clearing_weight(x, z))


## World XZ centres owned by this chunk. A clearing crossing a boundary
## still has exactly one owner for placing features such as boulders.
static func get_clearings(coord: Vector2i) -> Array[Vector2]:
	var centres: Array[Vector2] = []
	var start := Vector2(coord) * CHUNK_SIZE
	var end := start + Vector2.ONE * CHUNK_SIZE
	var bounds := Rect2(start, Vector2.ONE * CHUNK_SIZE)
	for x in range(floori(start.x / _CLEARING_CELL), ceili(end.x / _CLEARING_CELL)):
		for z in range(floori(start.y / _CLEARING_CELL), ceili(end.y / _CLEARING_CELL)):
			var cell := Vector2i(x, z)
			var centre := _clearing_centre(cell, chunk_seed(cell, _CLEARING_SALT))
			if bounds.has_point(centre) and get_forest_weight(centre.x, centre.y) == 1.0 and _dry_clearing(centre):
				centres.append(centre)
	return centres


static func _clearing_centre(cell: Vector2i, bits: int) -> Vector2:
	var jitter := Vector2(bits & 4095, (bits >> 12) & 4095) / 4095.0
	return Vector2(cell) * _CLEARING_CELL + Vector2.ONE * _CLEARING_MARGIN \
		+ jitter * (_CLEARING_CELL - 2.0 * _CLEARING_MARGIN)


static func _clearing_radius(bits: int) -> float:
	return 13.0 + 8.0 * float((bits >> 24) & 255) / 255.0


static func _clearing_profile(x: float, z: float, distance: float, radius: float) -> float:
	if distance <= radius - 7.0:
		return 1.0
	var edge := radius + _clearing_noise.get_noise_2d(x, z) * 4.0
	return 1.0 - smoothstep(edge - 3.0, edge + 3.0, distance)


## Allocate one sampler per terrain or grass job. Neighbouring vertices
## reuse the last clearing's geometry without sharing mutable worker state.
class ClearingSampler:
	var _cell := Vector2i.MAX
	var _seed := 0
	var _centre := Vector2.ZERO
	var _radius := 0.0

	func get_clearing_weight(x: float, z: float) -> float:
		var cell := Vector2i(floori(x / _CLEARING_CELL), floori(z / _CLEARING_CELL))
		if cell != _cell or _seed != WorldGen.world_seed:
			_cell = cell
			_seed = WorldGen.world_seed
			var bits := WorldGen.chunk_seed(cell, _CLEARING_SALT)
			_centre = WorldGen._clearing_centre(cell, bits)
			var forest := WorldGen.get_forest_weight(_centre.x, _centre.y)
			_radius = WorldGen._clearing_radius(bits) if forest == 1.0 else 0.0
		if _radius == 0.0:
			return 0.0
		var distance := Vector2(x, z).distance_to(_centre)
		if distance >= _radius + 7.0:
			return 0.0
		return WorldGen._clearing_profile(x, z, distance, _radius)


static func chunk_coord_for(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / CHUNK_SIZE), floori(position.z / CHUNK_SIZE))


static func chunk_origin(coord: Vector2i) -> Vector3:
	return Vector3(coord.x * CHUNK_SIZE, 0.0, coord.y * CHUNK_SIZE)


## Stable per-chunk seed for deterministic scattering.
static func chunk_seed(coord: Vector2i, salt: int = 0) -> int:
	return hash([world_seed, coord.x, coord.y, salt])


static func _ensure_noises() -> void:
	_continent_noise = _make_noise(world_seed, 0.0018, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_hill_noise = _make_noise(world_seed + 1, 0.009, 4, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_detail_noise = _make_noise(world_seed + 2, 0.06, 2, FastNoiseLite.TYPE_SIMPLEX)
	_warp_noise = _make_noise(world_seed + 3, 0.004, 2, FastNoiseLite.TYPE_SIMPLEX)
	_moisture_noise = _make_noise(world_seed + 4, 0.003, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_ridge_noise = _make_noise(world_seed + 5, 0.005, 2, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_forest_noise = _make_noise(world_seed + 70, 0.0019, 4, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_clearing_noise = _make_noise(world_seed + 71, 0.058, 2, FastNoiseLite.TYPE_SIMPLEX)
	_ocean_noise = _make_noise(world_seed + 78, 0.00022, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	_lake_noise = _make_noise(world_seed + 79, 0.011, 2, FastNoiseLite.TYPE_SIMPLEX)
	_noises_ready = true


static func _make_noise(noise_seed: int, frequency: float, octaves: int, noise_type: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = noise_type
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	return noise
