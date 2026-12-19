extends RefCounted
## One metre-scale reference for the channel, banks and all planted surfaces.
## Z increases downstream. The two glacial steps feed calmer, deeper reaches.

var seed := 72319
var tree_feet := PackedVector4Array()
var rock_feet := PackedVector4Array()
var wood_feet := PackedVector4Array()
var _sites := {}
var _relief := FastNoiseLite.new()
var _groves := FastNoiseLite.new()


func _init() -> void:
	_relief.seed = seed
	_relief.frequency = 0.021
	_relief.fractal_octaves = 4
	_relief.fractal_gain = 0.46
	_groves.seed = seed + 1
	_groves.frequency = 0.029
	_groves.fractal_octaves = 3


func river_x(z: float) -> float:
	return 11.0 * sin(z * 0.048) - 3.2 * sin(z * 0.103) + 6.0 * sin(z * 0.019)


func width(z: float) -> float:
	return 6.8 + 1.25 * cos(0.085 * z) + 0.65 * sin(0.23 * z) + 0.38 * sin(0.49 * z) + 0.23 * cos(1.14 * z)


func water(z: float) -> float:
	return -0.038 * z + 4.2 * smoothstep(32, 40, -z) + 9.5 * smoothstep(76, 90, -z) \
			+ 47.0 * smoothstep(150, 493, -z)


func water_level(x: float, z: float) -> float:
	return water(z) if absf(x - river_x(z)) <= width(z) else -INF


func height(x: float, z: float) -> float:
	var distance := absf(x - river_x(z))
	var radius := width(z)
	var bank := distance - radius
	var level := water(z)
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
	var bank := absf(x - river_x(z)) - width(z)
	if bank < 2.8:
		return 0.0
	var patch := _groves.get_noise_2d(x, z)
	var groves := smoothstep(-0.39, 0.18, patch + 0.13)
	var clearing := smoothstep(12, 22, absf(x + 34) + 0.55 * absf(z - 61))
	if z < 66 and z > 18:
		clearing *= smoothstep(0.0, 7.0, absf(x + 35 - (66 - z) * 0.23) - 6 - (66 - z) * 0.49)
	# Let the tops of the rapids show through between the stands.
	if z > -67 and z < 26:
		var corridor := absf(x + 35 - (66 - z) * 0.36)
		clearing *= smoothstep(3.5, 9.5, corridor)
	var arch := smoothstep(17, 26, absf(x - 58 + (z + 118) * 0.48) + maxf(0, absf(z + 97) - 30))
	clearing *= smoothstep(5, 10, Vector2(x - 16, z + 44).length())
	return groves * clearing * arch * smoothstep(2.8, 8.0, bank)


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
	var key := Vector2i(floori(x), floori(z))
	if not _sites.has(key):
		return false
	for site: Vector3 in _sites[key]:
		if (x - site.x) ** 2 + (z - site.y) ** 2 <= site.z:
			return true
	return false
