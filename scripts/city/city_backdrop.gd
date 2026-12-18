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


static func _radial(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


static func _shade_tree(m: CityMesh, rng: RandomNumberGenerator, foot: Vector3, entrance: bool) -> void:
	var lean := Vector3(-0.55, 0.0, -0.3) if entrance else _radial(rng.randf() * TAU) * 0.24
	var elbow := foot + Vector3.UP * 1.8 + lean * 0.25
	var fork := foot + Vector3.UP * 2.9 + lean
	m.cylinder(foot - Vector3.UP * 0.10, elbow, 0.31, 0.21, &"bark")
	m.cylinder(elbow, fork, 0.22, 0.16, &"bark")
	for i in 7:
		var root := foot + _radial(i * TAU / 7.0) * rng.randf_range(0.38, 0.69)
		m.cylinder(foot + Vector3.UP * 0.57, root - Vector3.UP * 0.09, 0.21, 0.07, &"bark", 6)

	# Spiral the limbs upward, shortening their reach towards the leader.
	var count := 12 if entrance else 8
	var twist := rng.randf() * TAU
	var height := rng.randf_range(3.3, 4.7)
	for i in count:
		var t := float(i) / count
		var outward := _radial(twist + i * 2.4)
		var tip := fork + lean + outward * (1.88 - t * t * 1.5) + Vector3.UP * (1.36 + t * height)
		if entrance and i < 3:
			# Let the first boughs reach over the lane, above head height.
			tip = foot + Vector3(-1.15 - 0.45 * i, 4.42 + 0.44 * i, -1.53 + 1.10 * i)
		var mid := fork.lerp(tip, 0.49) + Vector3.UP * rng.randf_range(-0.26, 0.28)
		m.cylinder(fork, mid, 0.135 - 0.04 * t, 0.079, &"bark", 7)
		m.cylinder(mid, tip, 0.084, 0.037, &"bark", 6)
		for j in 3:
			var arm := _radial(j * TAU / 3.0 + i)
			var center := tip + arm * 0.49 + Vector3.UP * rng.randf_range(-0.28, 0.32)
			m.cylinder(tip, center, 0.046, 0.018, &"bark", 5)
			var size := rng.randf_range(0.63, 0.84)
			_crown(m, rng, center, size, size * 0.85, 7)
			for k in (13 if entrance else 4):
				var ray := _radial(k * 2.4 + i + j)
				ray.y = rng.randf_range(-0.88, 0.66)
				var start := center + ray * size * 0.54
				_spray(m, rng, start, ray.normalized(), entrance)


## Pinnate leaves break up the solid canopy silhouette and cast dappled shadows.
static func _spray(m: CityMesh, rng: RandomNumberGenerator, start: Vector3, ray: Vector3, close: bool) -> void:
	var crosswise := ray.cross(Vector3.UP).normalized()
	var bend := Vector3.UP * rng.randf_range(-0.32, 0.11)
	var end := start + ray * rng.randf_range(0.48, 0.73) + bend
	var width := crosswise * 0.01
	m.tri(start - width, start + width, end, &"bark")
	for i in 9:
		var sign_x := 1.0 if i % 2 == 0 else -1.0
		var base := start.lerp(end, (i + 2) * 0.10)
		var delta := crosswise * sign_x * (0.17 - i * 0.012) + ray * (0.10 + i * 0.01)
		delta.y += rng.randf_range(-0.13, 0.08)
		var span := delta.cross(Vector3.UP).normalized() * rng.randf_range(0.041, 0.072)
		var center := base + delta * 0.43
		var mat := &"leaf_light" if rng.randf() < 0.35 else &"leaf"
		if close:
			var ridge := center + Vector3.UP * 0.026
			m.quad(center + span, base + delta, ridge, base, mat)
			m.quad(center - span, base, ridge, base + delta, mat)
		else:
			m.quad(base, center + span, base + delta, center - span, mat)


## Uneven rings form an irregular crown. Bias leaf colour by distance from the sky.
static func _crown(m: CityMesh, rng: RandomNumberGenerator, center: Vector3, radius: float, height: float, sides: int) -> void:
	var previous := PackedVector3Array()
	var twist := rng.randf() * TAU
	var bottom := center - Vector3.UP * height
	var top := center + Vector3.UP * height
	for level in 3:
		var row := PackedVector3Array()
		var r := radius if level == 1 else radius * 0.73
		for i in sides:
			var direction := _radial(twist + (i + 0.3 * level) * TAU / sides)
			var point := center + direction * r * rng.randf_range(0.76, 1.23)
			point.y += height * (0.58 * (level - 1) + rng.randf_range(-0.24, 0.24))
			row.append(point)
		for i in sides:
			var j := (i + 1) % sides
			if level == 0:
				m.tri(bottom, row[i], row[j], &"leaf_dark")
			else:
				var mat := &"leaf_dark" if level == 1 and rng.randf() < 0.72 else &"leaf"
				m.quad(previous[i], row[i], row[j], previous[j], mat)
			if level == 2:
				m.tri(row[i], top, row[j], &"leaf_light" if rng.randf() < 0.43 else &"leaf")
		previous = row


static func _cypress(m: CityMesh, rng: RandomNumberGenerator, foot: Vector3, height: float) -> void:
	var radius := height * rng.randf_range(0.067, 0.112)
	m.cylinder(foot - Vector3.UP * 0.1, foot + Vector3.UP * height * 0.65, 0.21, 0.08, &"bark", 8)
	var lean := _radial(rng.randf() * TAU) * radius * 0.35
	for i in 37:
		var t := i / 37.0
		var spread := radius * (1.0 - pow(t, 2.4))
		var base := foot + lean * t + Vector3.UP * height * (0.15 + t * 0.71)
		var axis := _radial(2.4 * i)
		var origin := base + axis * spread * 0.54
		var reach := height * rng.randf_range(0.12, 0.19)
		var end := origin + Vector3.UP * reach + axis * spread * 0.14
		m.cylinder(base - Vector3.UP * 0.26, origin, spread * 0.52 + 0.10, spread * 0.50 + 0.06, &"leaf_dark", 6)
		m.cylinder(origin, end, spread * 0.54 + 0.04, 0.0, &"leaf_dark" if i % 3 else &"leaf", 6)
		# Smaller ascending sprays give the spire a feathered outline.
		for j in 5:
			var side := _radial(2.4 * i + (j - 2) * 0.29)
			var start := origin + side * spread * 0.33
			var edge := start + side * spread * rng.randf_range(0.2, 0.45)
			edge.y += reach * rng.randf_range(0.28, 0.66)
			var across := side.cross(Vector3.UP) * (0.06 + 0.09 * spread)
			m.tri(start - across, edge, start + across, &"leaf" if j == 2 else &"leaf_dark")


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


static func _grove_tree(m: CityMesh, rng: RandomNumberGenerator, foot: Vector3) -> void:
	var height := rng.randf_range(4.0, 8.5)
	var stem := foot + Vector3.UP * height * 0.48
	m.cylinder(foot - Vector3.UP * 0.32, stem, 0.24, 0.11, &"bark", 5)
	if rng.randf() < 0.4:
		var radius := height * rng.randf_range(0.079, 0.132)
		m.cylinder(stem - Vector3.UP * height * 0.3, stem, radius * 0.58, radius, &"leaf_dark", 6)
		m.cylinder(stem, foot + Vector3.UP * height * 1.32, radius, 0.04, &"leaf_dark", 6)
	else:
		for i in 3:
			var p := stem + _radial(i * 2.4) * height * 0.135
			p.y += height * rng.randf_range(0.04, 0.23)
			_crown(m, rng, p, 0.245 * height, 0.28 * height, 5)
