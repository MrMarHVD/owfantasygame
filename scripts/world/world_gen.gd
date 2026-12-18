class_name WorldGen
extends RefCounted
## Deterministic world sampling shared by terrain, vegetation and gameplay.
## Every query is a pure function of (world_seed, x, z), so any system can ask
## for the ground height or biome anywhere without the terrain being loaded.
##
## Coordinates: Godot world space, metres, Y up. The world is infinite in XZ.

enum Biome { GRASSLAND, FOREST }

const CHUNK_SIZE := 64.0

# One jittered candidate per cell. Keep even the largest clearing's feather
# inside the cell so each sample needs just one hash, including at seams.
const _CLEARING_SALT := 587
const _CLEARING_CELL := 120.0
const _CLEARING_MARGIN := 29.0

static var world_seed := 1337:
	set(value):
		world_seed = value
		_noises_ready = false

static var _noises_ready := false
static var _continent_noise: FastNoiseLite
static var _hill_noise: FastNoiseLite
static var _detail_noise: FastNoiseLite
static var _warp_noise: FastNoiseLite
static var _moisture_noise: FastNoiseLite
static var _ridge_noise: FastNoiseLite
static var _forest_noise: FastNoiseLite
static var _clearing_noise: FastNoiseLite


static func get_height(x: float, z: float) -> float:
	if not _noises_ready:
		_ensure_noises()
	var warp_x := _warp_noise.get_noise_2d(x, z) * 40.0
	var warp_z := _warp_noise.get_noise_2d(x + 517.0, z - 291.0) * 40.0
	var wx := x + warp_x
	var wz := z + warp_z

	# Broad rolling landforms: long, gentle swells across hundreds of metres.
	var continent := _continent_noise.get_noise_2d(wx, wz)
	var height := continent * 24.0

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
	return smoothstep(0.07, 0.22, _forest_noise.get_noise_2d(x + 1022.0, z))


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
			if bounds.has_point(centre) and get_forest_weight(centre.x, centre.y) == 1.0:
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
	_noises_ready = true


static func _make_noise(noise_seed: int, frequency: float, octaves: int, noise_type: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = noise_type
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	return noise
