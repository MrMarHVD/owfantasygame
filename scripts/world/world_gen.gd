class_name WorldGen
extends RefCounted
## Deterministic world sampling shared by terrain, vegetation and gameplay.
## Every query is a pure function of (world_seed, x, z), so any system can ask
## for the ground height or biome anywhere without the terrain being loaded.
##
## Coordinates: Godot world space, metres, Y up. The world is infinite in XZ.

enum Biome { GRASSLAND }

const CHUNK_SIZE := 64.0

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


static func get_biome(_x: float, _z: float) -> Biome:
	return Biome.GRASSLAND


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
	_noises_ready = true


static func _make_noise(noise_seed: int, frequency: float, octaves: int, noise_type: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = noise_type
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	return noise
