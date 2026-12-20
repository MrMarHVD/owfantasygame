extends RefCounted
## One surface for walkers, trees and trail dressing. Positive Z is the
## trailhead. Basins flatten at the waterline, including under fallen petals.

const MAGIC_POOLS := [
	Vector4(-0.32, 18.5, 0.77, 1.55),
	Vector4(0.54, 9.6, 0.44, 0.92),
	Vector4(-0.62, 0.3, 0.61, 1.3),
	Vector4(-0.54, -9.3, 0.84, 1.9),
	Vector4(1.27, -23.1, 2.65, 3.1),
]
const ELDER_POOLS := [
	Vector4(0.48, 8.7, 0.40, 0.75),
	Vector4(-0.61, 0.1, 0.46, 0.96),
]
const CELL := 5.0
const STUDY_RADIUS := 103.0

var magic: bool
var tree_feet := PackedVector4Array()
var veteran_count := 0
var spruces: Dictionary[Vector2, bool] = {}
var wood_feet := PackedVector4Array()
var rock_feet := PackedVector4Array()
var fallen_logs := PackedVector2Array()
var fungi := PackedVector2Array()
var flowers := PackedVector2Array()
var _cells: Dictionary[Vector2i, Array] = {}
var _hills := FastNoiseLite.new()
var _hummocks := FastNoiseLite.new()
var pools: Array
var _levels := PackedFloat32Array()


func _init(is_magic: bool) -> void:
	magic = is_magic
	_hills.seed = WorldGen.chunk_seed(Vector2i.ZERO, 4061 if magic else 4062)
	_hills.frequency = 0.024
	_hills.fractal_octaves = 3
	_hummocks.seed = WorldGen.chunk_seed(Vector2i.ZERO, 4063)
	_hummocks.frequency = 0.37
	_hummocks.fractal_octaves = 3
	pools = MAGIC_POOLS if magic else ELDER_POOLS
	for pool: Vector4 in pools:
		_levels.append(_trail(pool.y) - 0.049)


func reserve(x: float, z: float, radius: float) -> void:
	tree_feet.append(Vector4(x, 0.0, z, radius))
	_block(x, z, radius)


func _block(x: float, z: float, radius: float) -> void:
	var foot := Vector3(x, z, radius * radius)
	for j in range(floori((z - radius) / CELL), floori((z + radius) / CELL) + 1):
		for i in range(floori((x - radius) / CELL), floori((x + radius) / CELL) + 1):
			var key := Vector2i(i, j)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append(foot)


func blocked(x: float, z: float) -> bool:
	var key := Vector2i(floori(x / CELL), floori(z / CELL))
	if _cells.has(key):
		for foot: Vector3 in _cells[key]:
			if (x - foot.x) * (x - foot.x) + (z - foot.y) * (z - foot.y) < foot.z:
				return true
	return false


func path_x(z: float) -> float:
	var t := 22.0 - z
	var bend := 3.2 * sin(t * 0.129) + 1.65 * sin(t * 0.232)
	# Follow the drainage beyond the hollow, disappearing behind the bank.
	bend += 18.0 * smoothstep(52.0, 93.0, t) - 11.0 * smoothstep(10.0, 58.0, -t)
	return 0.43 * sin(t * 0.24) + bend * smoothstep(9.0, 27.0, absf(t))


func _trail(z: float) -> float:
	var t := 22.0 - z
	var rise := t * 0.037 + 0.34 * sin(0.21 * t) - 0.23 * sin(0.35 * t)
	if magic:
		# The trail dips under the canopy into a wet hollow.
		return rise - 3.1 * exp(-pow((z + 24.0) / 11.0, 2.0))
	return 1.36 * rise + 0.57 * sin(t * 0.085)


func height(x: float, z: float) -> float:
	return surface(x, z, x - path_x(z)).x


## Return the height and signed water film mask. The rendered normal blends
## back to vertical over the shallow, nearly horizontal centre of each pool.
func surface(x: float, z: float, across: float) -> Vector2:
	var side := absf(across)
	var bank := smoothstep(0.8, 4.4, side)
	var noise := _hummocks.get_noise_2d(x, z)
	var h := _trail(z) + (0.038 + 0.31 * bank) * noise
	if side < 1.9:
		var wear := absf(across - 0.11 * sin(z * 0.73)) - 0.46
		h -= 0.047 * (1.0 - smoothstep(0.015, 0.35, absf(wear)))
	if bank > 0.0:
		var shoulder := 0.42 + 0.13 * sin(z * 0.78 + x * 0.65)
		h += bank * shoulder
		var rolling := smoothstep(2.0, 23.0, side)
		if rolling > 0.0:
			var relief := _hills.get_noise_2d(x, z)
			h += rolling * (1.1 + 0.65 * sin(x * 0.18 + z * 0.11) + relief * (6.8 if magic else 10.3))
	if side < 5.5:
		for i in pools.size():
			var pool: Vector4 = pools[i]
			var dz := (z - pool.y) / pool.w
			if absf(dz) > 1.53:
				continue
			var dx := (across - pool.x) / pool.z
			var rim := dx * dx + dz * dz + 0.18 * noise + 0.045 * sin(x * 11.0 + z * 9.0)
			if rim < 2.0:
				var bed := _levels[i] + maxf(0.0, rim - 0.63) * 0.043
				h = lerpf(bed, h, smoothstep(0.68, 2.0, rim))
				return Vector2(h, 0.63 - rim)
	var radius := sqrt(x * x + z * z)
	if radius > 72.0:
		var crest := 0.67 + 0.58 * _hills.get_noise_2d(x * 0.34, z * 0.34)
		h += smoothstep(72.0, 218.0, radius) * crest * (41.0 if magic else 62.0)
	return Vector2(h, -1.0)


func reserve_rock(x: float, z: float, radius: float) -> void:
	rock_feet.append(Vector4(x, 0.0, z, radius))
	_block(x, z, radius)


func reserve_wood(x: float, z: float, radius: float) -> void:
	wood_feet.append(Vector4(x, 0.0, z, radius))
	_block(x, z, radius)
