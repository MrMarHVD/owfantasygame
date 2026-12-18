class_name CityBackdrop
extends RefCounted
## Street trees, garden cypresses and the wooded hills beyond the playable district.

const HILL_SECTORS := 192
const HILL_RINGS := 54


static func build(m: CityMesh, plan: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.seed) ^ 0x4E5345
	for i: int in plan.trees.size():
		var foot: Vector3 = plan.trees[i]
		var narrow := i > 0 and rng.randf() < 0.45
		var thickness := 0.33 if narrow else 0.50
		m.collider(foot + Vector3.UP * 1.4, Vector3(thickness, 2.8, thickness))
		if narrow:
			_cypress(m, rng, foot, rng.randf_range(6.5, 11.0))
		else:
			_shade_tree(m, rng, foot, i == 0)
	_hills(m, rng)
	# Keep underplanting independent of the skyline and the tree silhouettes.
	for foot: Vector3 in plan.trees:
		_undergrowth(m, rng, foot)


static func _radial(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


## Rosettes beneath the canopy and arching fern fronds among the roots.
static func _undergrowth(m: CityMesh, rng: RandomNumberGenerator, foot: Vector3) -> void:
	var start := rng.randf() * TAU
	for i in 14:
		var outward := _radial(start + i * 2.4)
		var root := foot + outward * rng.randf_range(0.37, 0.88) - Vector3.UP * 0.072
		var fern := i % 4 == 0
		var size := rng.randf_range(0.32, 0.54) if fern else rng.randf_range(0.17, 0.30)
		for j in 8:
			var axis := _radial(i + j * 2.4) + outward * 0.36
			axis.y = rng.randf_range(0.5, 1.65)
			axis = axis.normalized()
			var height := size * rng.randf_range(0.69, 1.17)
			var tip := root + axis * height
			var half_width := height * (0.13 if fern else 0.24)
			var edge := axis.cross(Vector3.UP).normalized().rotated(axis, rng.randf_range(-0.42, 0.42)) * half_width
			m.card(root - edge, root + edge, tip + edge, tip - edge, &"fern" if fern else &"plantain")


## Flute the foot of the trunk where the buttress roots enter the soil.
## The lobes die away as the stem curves up towards the first fork.
static func _trunk(m: CityMesh, rng: RandomNumberGenerator, foot: Vector3, lean: Vector3) -> Vector3:
	var fork := foot + Vector3.UP * 2.82 + lean
	var root_twist := rng.randf() * TAU
	var crook := _radial(rng.randf() * TAU) * 0.083
	var last := PackedVector3Array()
	for level in 7:
		var y: float = [-0.1, 0.09, 0.34, 0.74, 1.46, 2.27, 2.82][level]
		var radius: float = [0.40, 0.34, 0.29, 0.24, 0.214, 0.196, 0.23][level]
		var t := y / 2.82
		var center := foot + Vector3.UP * y + lean * t * t + crook * sin(t * PI)
		var row := PackedVector3Array()
		for i in 18:
			var angle := i * TAU / 18.0 + root_twist
			var r := radius * (1.0 + 0.055 * sin(angle * 3.0 + y) + 0.032 * cos(angle * 7.0 - y))
			if i % 3 == 0:
				r += 0.29 * pow(maxf(0.0, 1.0 - y), 4.0) * rng.randf_range(0.64, 1.0)
			row.append(center + _radial(angle + t * 0.46) * r)
		if level > 0:
			for i in 18:
				m.quad(last[i - 1], row[i - 1], row[i], last[i], &"bark")
		last = row
	for i in 18:
		m.tri(fork, last[i], last[i - 1], &"bark")
	return fork


static func _shade_tree(m: CityMesh, rng: RandomNumberGenerator, foot: Vector3, entrance: bool) -> void:
	var lean := Vector3(-0.55, 0.0, -0.3) if entrance else _radial(rng.randf() * TAU) * 0.24
	var fork := _trunk(m, rng, foot, lean)
	var twist := rng.randf() * TAU
	var height := 4.36 if entrance else rng.randf_range(3.1, 4.7)
	var reach := rng.randf_range(1.65, 2.16)
	var leader := fork + Vector3.UP * height + lean
	var crotch := fork.lerp(leader, 0.52) + _radial(twist) * 0.24
	m.cylinder(fork - Vector3.UP * 0.14, crotch, 0.18, 0.105, &"bark", 10)
	m.cylinder(crotch, leader, 0.11, 0.03, &"bark", 7)
	# Alternate the boughs around the stem. The bottom branches arch out
	# over the road, leaving a gap between the canopy and the bell tower.
	var count := 14 if entrance else 12
	for i in count:
		var t := float(i) / count
		var start := fork.lerp(crotch, t * 2.0) if t < 0.5 else crotch.lerp(leader, 2.0 * t - 1.0)
		var angle := twist + i * 2.4 + rng.randf_range(-0.24, 0.24)
		var outward := _radial(angle)
		var tip := start + outward * reach * (1.0 - t * t * 0.86)
		tip.y += rng.randf_range(0.82, 1.47)
		if entrance and i < 3:
			tip = foot + Vector3(-1.22 - 0.56 * i, 4.55 + 0.46 * i, -1.48 + 1.56 * i)
			outward = (tip - start).slide(Vector3.UP).normalized()
		var flank := outward.cross(Vector3.UP)
		var joint := start.lerp(tip, 0.46) + flank * rng.randf_range(-0.25, 0.25) + Vector3.UP * 0.16
		var hand := joint.lerp(tip, 0.67) - Vector3.UP * 0.15
		var thick := 0.115 - t * 0.087
		m.cylinder(start - Vector3.UP * 0.05, joint, thick, thick * 0.64, &"bark", 7)
		m.cylinder(joint, hand, thick * 0.68, thick * 0.39, &"bark", 6)
		m.cylinder(hand, tip, thick * 0.44, 0.015, &"bark", 5)
		# Lateral branches carry leaves between the crown edge and trunk.
		for j in 4:
			var base := joint.lerp(hand, 0.22 + 0.48 * j) if j < 2 else tip
			var side := flank if j % 2 == 0 else -flank
			var end := base + side * rng.randf_range(0.34, 0.68) + outward * rng.randf_range(0.06, 0.39)
			end.y += rng.randf_range(-0.08, 0.45)
			m.cylinder(base, end, 0.025 if j < 2 else 0.016, 0.008, &"bark", 4)
			_twigs(m, rng, end, outward, entrance)


## Each leaf texture contains a real stem at bottom centre. Anchor the stem
## to the woody twig and roll the blades so that gaps still admit sunlight.
static func _sprig(m: CityMesh, rng: RandomNumberGenerator, origin: Vector3,
		direction: Vector3, length: float, width: float, kind: StringName) -> void:
	var axis := direction.normalized()
	var across := axis.cross(Vector3.UP).normalized().rotated(axis, rng.randf_range(-1.45, 1.45))
	var base := origin - axis * length * 0.034
	var tip := base + axis * length
	var edge := across * width * 0.5
	m.card(base - edge, base + edge, tip + edge, tip - edge, kind)


static func _twigs(m: CityMesh, rng: RandomNumberGenerator, start: Vector3,
		outward: Vector3, entrance: bool) -> void:
	var twist := rng.randf() * TAU
	for k in (4 if entrance else 3):
		var direction := _radial(twist + k * 2.4) + outward * 0.25
		direction.y = rng.randf_range(-0.62, 0.92)
		var end := start + direction * rng.randf_range(0.22, 0.43)
		m.cylinder(start, end, 0.011, 0.004, &"bark", 3)
		for i in 3:
			var axis := direction.rotated(Vector3.UP, (i - 1) * 1.13)
			axis.y += rng.randf_range(-0.95, 0.78)
			var size := rng.randf_range(0.64, 0.99)
			_sprig(m, rng, start.lerp(end, 1.0 if i == 1 else 0.42), axis, size, size, &"canopy")


static func _cypress(m: CityMesh, rng: RandomNumberGenerator, foot: Vector3, height: float) -> void:
	var radius := height * rng.randf_range(0.068, 0.104)
	var lean := _radial(rng.randf() * TAU) * radius * 0.35
	var leader := foot + Vector3.UP * height + lean
	m.cylinder(foot - Vector3.UP * 0.1, leader, 0.21, 0.023, &"bark", 9)
	# Ascending sprays make a narrow spire with a broken outline.
	for i in 66:
		var t := i / 66.0
		var spread := radius * (1.0 - pow(t, 2.3)) * rng.randf_range(0.75, 1.12)
		var base := foot.lerp(leader, 0.09 + t * 0.83)
		var angle := 2.4 * i
		var tip := base + _radial(angle) * spread * 0.53 + Vector3.UP * height * 0.073
		m.cylinder(base, tip, 0.031, 0.008, &"bark", 3)
		for j in 4:
			var axis := _radial(angle + (j - 1.5) * 0.60) * spread * rng.randf_range(0.38, 0.83)
			var size := height * rng.randf_range(0.095, 0.16) * (1.0 - 0.56 * t * t)
			axis.y = size
			_sprig(m, rng, base.lerp(tip, j / 3.0), axis, size, size * 0.74, &"cypress")


## The radial grid spends the most samples close to the city and continues
## uninterrupted behind the skyline. Each tree is rooted on a triangle of
## that same grid, including on steep slopes.
static func _hills(m: CityMesh, rng: RandomNumberGenerator) -> void:
	var relief := FastNoiseLite.new()
	relief.seed = rng.randi()
	relief.frequency = 0.014
	relief.fractal_octaves = 4
	var previous := PackedVector3Array()
	for ring in HILL_RINGS:
		var radius := 63.0 + 2.50 * ring + 0.042 * ring * ring
		var row := PackedVector3Array()
		for i in HILL_SECTORS:
			var p := _radial(i * TAU / HILL_SECTORS) * radius
			var contour := relief.get_noise_2d(p.x, p.z)
			var rise := smoothstep(63.0, 122.0, radius)
			var ridge := smoothstep(164.0, 300.0, radius)
			p.y = -0.15 + rise * (25.0 + contour * 24.0) + ridge * (49.0 + contour * 54.0)
			row.append(p)
		if ring > 0:
			for i in HILL_SECTORS:
				var j := (i + 1) % HILL_SECTORS
				var a := previous[i]
				var b := previous[j]
				var c := row[j]
				var d := row[i]
				var mat := &"hill" if radius > 97.0 else &"grass"
				if a.y > 46.0 or (a.y > 12.0 and (b - a).cross(c - a).normalized().y < 0.59):
					mat = &"mountain"
				m.quad(a, b, c, d, mat)
				if radius > 175.0 or mat == &"mountain":
					continue
				var grove := relief.get_noise_2d(a.x * 1.9 + 750.0, a.z * 1.9)
				if rng.randf() < 0.09 + 0.5 * grove:
					_grove_tree(m, rng, (a + b + c) / 3.0)
		previous = row


## Beyond walking range use fewer, larger sprays around a single stem.
static func _grove_tree(m: CityMesh, rng: RandomNumberGenerator, foot: Vector3) -> void:
	var height := rng.randf_range(4.0, 8.5)
	var narrow := rng.randf() < 0.42
	var top := foot + Vector3.UP * height * (0.83 if narrow else 0.65)
	m.cylinder(foot - Vector3.UP * 0.32, top, 0.21, 0.04, &"bark", 4)
	var twist := rng.randf() * TAU
	for i in (14 if narrow else 26):
		var direction := _radial(twist + i * 2.4)
		if narrow:
			var t := i / 14.0
			var size := height * (0.46 - t * 0.22)
			_sprig(m, rng, foot.lerp(top, 0.18 + t * 0.82), direction * 0.18 + Vector3.UP,
					size, size * 0.72, &"cypress")
		else:
			direction.y = rng.randf_range(-0.44, 1.4)
			var base := foot.lerp(top, rng.randf_range(0.64, 1.0))
			var size := height * rng.randf_range(0.33, 0.54)
			_sprig(m, rng, base, direction, size, size, &"canopy")
