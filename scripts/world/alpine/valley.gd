extends RefCounted
## One metre-scale reference for the channel, banks and all planted surfaces.
## Z increases downstream. The two glacial steps feed calmer, deeper reaches.

const Peaks := preload("res://scripts/world/alpine/peaks.gd")
const HOME := Rect2(-420, -500, 840, 740)
const SIZE := Vector2i(120, 148)
const ORIGIN := Vector2i(-60, -56)
const DIVIDE := 1080

var seed := 72319
var _peaks: Peaks
var _district := FastNoiseLite.new()
# Each streamed tile owns a private placement index. Only the main scene
# registers loaded indices here, for grass and actor queries across borders.
var neighbours := {}
var tree_feet := PackedVector4Array()
var rock_feet := PackedVector4Array()
var wood_feet := PackedVector4Array()
var _sites := {}
var _relief := FastNoiseLite.new()
var _groves := FastNoiseLite.new()


func _init() -> void:
	_peaks = Peaks.new(seed)
	_district.seed = seed + 604
	_district.frequency = .0035
	_district.fractal_octaves = 3
	_relief.seed = seed
	_relief.frequency = 0.021
	_relief.fractal_octaves = 4
	_relief.fractal_gain = 0.46
	_groves.seed = seed + 1
	_groves.frequency = 0.029
	_groves.fractal_octaves = 3


static func tile_at(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x - ORIGIN.x) / SIZE.x), floori((z - ORIGIN.y) / SIZE.y))


static func bounds(key: Vector2i) -> Rect2i:
	return Rect2i(ORIGIN + key * SIZE, SIZE)


static func basin(x: float) -> int:
	return floori(x / DIVIDE + .5)


func river_x(z: float, lane := 0) -> float:
	var bends := 11.0 * sin(z * .048) - 3.2 * sin(z * .103) + 6.0 * sin(z * .019)
	if lane == 0 and z >= -500 and z <= 240:
		return bends
	var mix_in := smoothstep(0, 140, maxf(-500 - z, z - 240)) if lane == 0 else 1.0
	var east := lane * DIVIDE
	var drift := 36 * _district.get_noise_2d(east, z * 2.3) + 9 * _relief.get_noise_2d(east, z * .55)
	return east + lerpf(bends, clampf(drift, -42, 42), mix_in)


func width(z: float, lane := 0) -> float:
	var r := 6.8 + 1.25 * cos(.085 * z) + .65 * sin(.23 * z) + .38 * sin(.49 * z) + .23 * cos(1.14 * z)
	var mix_in := smoothstep(0, 120, maxf(-500 - z, z - 240)) if lane == 0 else 1.0
	return r + mix_in * 3.7 * _district.get_noise_2d(lane * DIVIDE + 88, z * 3.0)


func bank(x: float, z: float) -> float:
	var lane := basin(x)
	return absf(x - river_x(z, lane)) - width(z, lane)


## Sample the head and tail of a glacial step from its global address.
## Neighbouring reaches share a sill, so a jump needs no upstream traversal.
func chute(row: int, lane: int) -> Vector2:
	var bend := _relief.get_noise_2d(lane * 381 + 34, row * 155)
	var run := _relief.get_noise_2d(row * 331, lane * 56 + 42)
	var start := ORIGIN.y + row * SIZE.y + 59.0 + 39.0 * bend
	return Vector2(start, start + 16.0 + 11.0 * run)


func water(z: float, lane := 0) -> float:
	if lane == 0 and z >= -500 and z <= 240:
		return -.038 * z + 4.2 * smoothstep(32, 40, -z) + 9.5 * smoothstep(76, 90, -z) + 47.0 * smoothstep(150, 493, -z)
	var row := floori((z - ORIGIN.y) / SIZE.y)
	var fall := chute(row, lane)
	var head := _sill(row, lane)
	var tail := _sill(row + 1, lane)
	var drop := lerpf(head, tail, smoothstep(fall.x, fall.y, z))
	if lane == 0:
		return (-9.12 - .012 * (z - 240) - (drop - 12)) if z > 240 else (79.7 - .012 * (z + 500) - (drop + 18))
	return 17.0 - .012 * z - drop + 24 * _district.get_noise_2d(lane * DIVIDE, 0)


func _sill(row: int, lane: int) -> float:
	if lane == 0 and row in [-3, 2]:
		return row * 6.0
	return row * 6.0 + 2.85 * _relief.get_noise_2d(row * 115 + 471, lane * 398)


func water_level(x: float, z: float) -> float:
	return water(z, basin(x)) if bank(x, z) <= 0 else -INF


## Keep climate belts local to the valleys as the rivers descend.
static func datum(z: float) -> float:
	return (clampf(z, -500, 240) - z) * (.012 + 6.0 / SIZE.y)


func height(x: float, z: float) -> float:
	var lane := basin(x)
	var distance := absf(x - river_x(z, lane))
	var radius := width(z, lane)
	var bank := distance - radius
	var level := water(z, lane)
	if bank < 0.0:
		return level - 2.15 * (1.0 - pow(distance / radius, 2.3))

	var noise := _relief.get_noise_2d(x, z)
	var ripple := _relief.get_noise_2d(x * 5.5, z * 5.5)
	var shelves := 1.4 * smoothstep(0, 8, bank) + 0.20 * minf(bank, 11)
	var fold := _relief.get_noise_2d(x * 0.24, z * 0.28)
	var hills := 0.145 + 0.073 * sin(z * 0.022 + x * 0.012) + fold * 0.23
	var rise := minf(bank, 280) * hills
	rise += (8.0 + 11.0 * sin(x * 0.016 - z * 0.029) + 11.0 * noise) * smoothstep(25, 135, bank)
	rise += 19.0 * smoothstep(80, 168, bank)
	var ground := level + shelves + smoothstep(4, 24, bank) * maxf(0, rise)
	ground += smoothstep(0, 5, bank) * (0.93 * noise + 0.29 * ripple)
	var edge := maxf(absf(x) - 420, maxf(-500 - z, z - 240))
	if edge > 0:
		# Lower passes cut across the main divides. Blend completely to a
		# shared ridge before changing catchments, even on a tight meander.
		var district := _district.get_noise_2d(x, z)
		var pass_height := 192.0 + 138.0 * district
		var ridge := smoothstep(52, 327, bank + 58 * fold) * smoothstep(0, 110, edge)
		# Buttresses run closer to the channel where the valley narrows.
		var gorge := smoothstep(.21, .68, _district.get_noise_2d(x, z * 1.74))
		ridge = maxf(ridge, gorge * smoothstep(19, 124, bank) * smoothstep(0, 110, edge))
		var north := smoothstep(-500, -654, z) * smoothstep(-980, -880, z) * smoothstep(820, 580, absf(x))
		ridge = maxf(ridge, north * smoothstep(6, 41, bank))
		if ridge > 0:
			var peak := _peaks.height(x, z, pass_height + 110 * fold)
			peak += datum(z) + (1.0 - north) * (74 * district + 32 * noise)
			ground = lerpf(ground, peak + .34 * ripple, ridge)
		return ground
	# An exposed shoulder above the west bank, dropping abruptly at its lip.
	var lip := smoothstep(39, 59, z + noise * 4) * smoothstep(96, 72, z)
	var shelf := smoothstep(-13, -30, x + noise * 3) * smoothstep(-76, -49, x)
	var lookout := 22.0 - 0.065 * (x + 35) + 0.055 * (z - 66) + noise * 1.45 + ripple * 0.17
	ground = lerpf(ground, lookout, lip * shelf)
	# A tilted limestone bench anchors both piers of the arch.
	var bench := smoothstep(19, 35, x) * smoothstep(120, 90, x) * smoothstep(49, 21, absf(z + 118))
	return lerpf(ground, 32.0 + x * 0.085 + noise * 5.4, bench)


func slope(x: float, z: float) -> float:
	var dx := height(x + 0.5, z) - height(x - 0.5, z)
	var dz := height(x, z + 0.5) - height(x, z - 0.5)
	return sqrt(dx * dx + dz * dz)


func tree_cover(x: float, z: float) -> float:
	var bank := bank(x, z)
	if bank < 6.0:
		return 0.0
	var patch := _groves.get_noise_2d(x, z)
	# Keep the floodplain walkable and open sunlit pockets in the forest.
	# The same cover field drives ground colour, herbs, bear sites and the map.
	var groves := smoothstep(-.30, .24, patch) * smoothstep(6.0, 15.0, bank)
	if not HOME.has_point(Vector2(x, z)):
		var pocket := _district.get_noise_2d(x * 1.8, z * 1.8)
		return groves * smoothstep(-.57, -.09, pocket)
	var clearing := smoothstep(12, 22, absf(x + 34) + 0.55 * absf(z - 61))
	if z < 66 and z > 18:
		clearing *= smoothstep(0.0, 7.0, absf(x + 35 - (66 - z) * 0.23) - 6 - (66 - z) * 0.49)
	# Let the tops of the rapids show through between the stands.
	if z > -67 and z < 26:
		var corridor := absf(x + 35 - (66 - z) * 0.36)
		clearing *= smoothstep(5.5, 13.0, corridor)
	var arch := smoothstep(17, 26, absf(x - 58 + (z + 118) * 0.48) + maxf(0, absf(z + 97) - 30))
	clearing *= smoothstep(5, 10, Vector2(x - 16, z + 44).length())
	return groves * clearing * arch


## A metre-scale spatial index avoids scanning whole groves or scree beds
## for every new plant. Keep the radii for the terrain's contact pass.
func register_tree(foot: Vector3, radius: float) -> void:
	tree_feet.append(Vector4(foot.x, foot.y, foot.z, radius))
	_reserve(foot, radius * 1.15)


func register_wood(foot: Vector3, radius: float) -> void:
	wood_feet.append(Vector4(foot.x, foot.y, foot.z, radius))
	_reserve(foot, radius)


func register_rock(foot: Vector3, radius: float) -> void:
	if radius < 0.11:
		return
	rock_feet.append(Vector4(foot.x, foot.y, foot.z, radius))
	_reserve(foot, radius)


func _reserve(p: Vector3, r: float) -> void:
	for z in range(floori(p.z - r), floori(p.z + r) + 1):
		for x in range(floori(p.x - r), floori(p.x + r) + 1):
			_sites.get_or_add(Vector2i(x, z), []).append(Vector3(p.x, p.z, r * r))


func blocked(x: float, z: float) -> bool:
	if not neighbours.is_empty():
		var region: RefCounted = neighbours.get(tile_at(x, z))
		if region and region.blocked(x, z):
			return true
	var key := Vector2i(floori(x), floori(z))
	if not _sites.has(key):
		return false
	for site: Vector3 in _sites[key]:
		if (x - site.x) ** 2 + (z - site.y) ** 2 <= site.z:
			return true
	return false
