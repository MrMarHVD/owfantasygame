class_name CityFlora
extends RefCounted
## Climbing roses, planted railings and ceramic planters. Everything grows in
## house-local space so a lot can rotate or move without changing its planting.

const GREENS: Array[StringName] = [&"leaf_dark", &"leaf", &"leaf", &"leaf_light"]
const FLOWERS: Array[StringName] = [&"rose", &"pink", &"white"]
const GOLDEN_ANGLE := 2.399963

var _m: CityMesh
var _rng := RandomNumberGenerator.new()


static func house(m: CityMesh, lot: Dictionary) -> void:
	var garden := CityFlora.new()
	garden._m = m
	garden._rng.seed = int(lot.seed) ^ 0xF105A
	garden._plant(lot.width, lot.style)


func _plant(width: float, style: int) -> void:
	var side := 1.0 if style % 2 == 0 else -1.0 # Opposite the entrance.
	var vine_side := -side if style == 0 else side
	var corner := vine_side * (width * 0.5 - 0.24)
	var flower := &"rose" if style == 0 else FLOWERS[_rng.randi_range(0, 2)]
	# Grow around a window or continue up to a cornice. On the loggia
	# the stem turns out along the end of the balcony to reach the arches.
	if style < 2 or _rng.randf() < 0.58:
		var path := PackedVector3Array([
			Vector3(corner, 0, 0.22), Vector3(corner - vine_side * 0.14, 1.4, 0.16),
			Vector3(corner, 2.8, 0.21)])
		if style == 0:
			path.append(Vector3(corner, 3.36, 1.21))
			path.append(Vector3(corner - vine_side * 0.22, 4.38, 1.25))
		if style < 2 or _rng.randf() < 0.5:
			var depth := 1.50 if style == 0 else 0.21
			path.append(Vector3(corner, 6.15, depth))
			path.append(Vector3(corner - vine_side * 0.85, 6.46, depth))
			path.append(Vector3(corner - vine_side * _rng.randf_range(1.6, 3.9), 6.42, depth))
		else:
			path.append(Vector3(corner - vine_side * 2.3, 3.07, 0.21))
		_trail(path, flower, 1.0)

	# Vary the height, clay and species of neighbouring pots.
	var entrance := -side * width * 0.31
	var urn := Vector3(entrance + side * 1.48, 0.0, 0.52)
	_pot(urn, _rng.randf_range(0.44, 0.64), _rng.randf() < 0.35, &"lavender")
	if _rng.randf() < 0.78:
		_pot(urn + Vector3(side * 0.49, 0.0, 0.15), 0.29, false, flower)
	if style == 0:
		# Give the far end of the loggia a second cascade above the plinth.
		var edge := width * 0.5 - 0.13
		_trail(PackedVector3Array([
			Vector3(edge, 0.06, 0.22), Vector3(edge - 0.1, 2.5, 0.16),
			Vector3(edge, 3.41, 1.29), Vector3(edge - 0.12, 4.96, 1.35),
			Vector3(edge - 0.55, 6.20, 1.48), Vector3(edge - 2.8, 6.38, 1.45)
		]), &"pink", 1.1)
		_pot(Vector3(edge - 0.49, 0.02, 0.66), 0.58, true, &"white")
		# Centre the pot within the outer bay to clear the two pillars.
		var span := width - 0.96
		var pitch := span / maxi(3, roundi(span / 1.95))
		var base := Vector3(vine_side * (span - pitch) * 0.5, 4.13, 1.2)
		_pot(base, 0.25, false, &"white")
		var start := base + Vector3(0, 0.23, 0.0)
		_trail(PackedVector3Array([
			start, start + Vector3(-vine_side * 0.45, -0.32, 0.16),
			start + Vector3(-vine_side * 1.12, -0.52, 0.14),
			start + Vector3(-vine_side * 1.8, -0.23, 0.11),
			start + Vector3(-vine_side * 2.15, -0.72, 0.15)]), flower, 0.81)
	elif style == 1:
		_pot(Vector3(-0.87, 4.13, 1.14), 0.26, false, &"white")
		_pot(Vector3(0.19, 4.13, 1.14), 0.22, true, flower)
	else:
		_pot(Vector3(-entrance - side * 0.31, 0.85, 0.19), 0.26, false, &"white")
	if style != 0:
		_pot(Vector3(-entrance + side * 0.46, 0.0, 0.55), 0.4, false, &"white")
	for i in range(9):
		var root := Vector3(corner - vine_side * _rng.randf_range(0.0, 1.1), 0, _rng.randf_range(0.15, 0.38))
		_spray(root, 0.17, 0.05, 9)


## Woody cane following the masonry, with lateral shoots and a drooping tip.
func _trail(path: PackedVector3Array, flower: StringName, scale: float) -> void:
	var prev := path[0]
	var phase := _rng.randf_range(0.0, TAU)
	for i in range(1, path.size()):
		var start := path[i - 1]
		var count := ceili(start.distance_to(path[i]) / (0.24 * scale))
		for step in range(1, count + 1):
			var p := start.lerp(path[i], float(step) / count)
			phase += _rng.randf_range(0.65, 1.22)
			p += Vector3(0.09 * sin(phase), 0.05 * cos(phase), 0.055 * cos(phase * 2.0))
			_m.cylinder(prev, p, 0.024 * scale, 0.022 * scale, &"bark", 3)
			var spread := _rng.randf_range(0.7, 1.14) * scale
			_spray(p, 0.30 * spread, 0.17 * spread, 11, true)
			var offset := Vector3(0.25 * sin(phase * 2.7), 0.22 * cos(phase * 2.1), 0.18)
			var tip := p + offset * spread
			_m.cylinder(p, tip, 0.012 * scale, 0.006 * scale, &"leaf_dark", 3)
			_spray(tip, 0.23 * spread, 0.13 * spread, 8, true)
			if _rng.randf() < 0.80:
				_bloom(tip, 0.135 * spread, flower)
				if _rng.randf() < 0.66:
					_bloom(tip + Vector3(0.105, -0.05, 0.025) * spread, 0.097 * spread, flower)
			prev = p


## Lanceolate leaves in a spiral, tipping outwards as they approach the base.
func _spray(center: Vector3, length: float, breadth: float, count: int, trailing := false) -> void:
	var angle := _rng.randf_range(0.0, TAU)
	for i in range(count):
		angle += GOLDEN_ANGLE
		var y := 1.0 - (1.72 if trailing else 0.8) * float(i) / count
		var radial := Vector3(cos(angle), 0, sin(angle))
		var axis := Vector3.UP * y + radial * sqrt(1.0 - y * y)
		var tip := center + axis * length * _rng.randf_range(0.65, 1.16)
		var hip := center.lerp(tip, 0.48) + Vector3.UP * length * 0.14
		var edge := radial.cross(Vector3.UP) * breadth * 0.5
		_m.quad(center, hip + edge, tip, hip - edge, GREENS[_rng.randi_range(0, 3)])


## Open, cupped flowers with a second layer of inset petals and a pollen disk.
func _bloom(center: Vector3, radius: float, flower: StringName) -> void:
	var normal := Vector3(_rng.randf_range(-0.65, 0.65), _rng.randf_range(0.05, 0.8), 1).normalized()
	var x := Vector3.UP.cross(normal).normalized() * radius
	var y := normal.cross(x)
	var angle := _rng.randf_range(0.0, TAU)
	var heart := center + normal * radius * 0.38
	for i in range(10):
		angle += TAU / 10.0
		var out := cos(angle) * x + sin(angle) * y
		var tangent := normal.cross(out)
		var inner := i % 2 == 1
		var reach := out * (0.62 if inner else 1.0)
		var lip := center + normal * radius * (0.51 if inner else 0.25)
		var mat := &"pink" if not inner and flower == &"rose" else flower
		var edge := tangent * (0.34 if inner else 0.62)
		_m.quad(center, lip + reach * 0.76 - edge, lip + reach, lip + reach * 0.76 + edge, mat)
	_m.quad(heart - x * 0.25, heart - y * 0.25, heart + x * 0.25, heart + y * 0.25, &"gold")


## Lathed earthenware with a raised foot, rounded belly, contrasting band and rolled rim.
func _pot(base: Vector3, height: float, glazed: bool, flower: StringName) -> void:
	var clay := &"navy" if glazed else &"terracotta"
	var band := &"gold" if glazed else &"sand"
	var neck := 0.34 if glazed else 0.46
	var profile := [
		Vector2(0.32, 0.0), Vector2(0.36, 0.08), Vector2(0.33, 0.12),
		Vector2(0.51, 0.48), Vector2(0.51, 0.55), Vector2(neck, 0.84),
		Vector2(neck + 0.05, 0.87), Vector2(neck + 0.05, 1.0),
		Vector2(neck - 0.03, 1.0), Vector2(neck - 0.03, 0.92)]
	var sides := 12 if height > 0.35 else 8
	var prev := PackedVector3Array()
	var soil := base + Vector3.UP * height * 0.92
	for i in range(sides + 1):
		var angle := TAU * i / sides
		var radial := Vector3(cos(angle), 0, sin(angle))
		var ring := PackedVector3Array()
		for p: Vector2 in profile:
			ring.append(base + (radial * p.x + Vector3.UP * p.y) * height)
		if i > 0:
			for j in range(1, ring.size()):
				var mat := band if j == 4 or j == 8 else clay
				_m.quad(prev[j - 1], prev[j], ring[j], ring[j - 1], mat)
			_m.tri(soil, ring[-1], prev[-1], &"soil")
		prev = ring
	var tall := flower == &"lavender"
	_spray(soil, height * (1.18 if tall else 0.84), height * 0.24, 32)
	for i in range(9 if tall else 5):
		var a := GOLDEN_ANGLE * i
		var offset := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.12, 0.66)
		var length := _rng.randf_range(0.75, 1.18) * (1.53 if tall else 0.79)
		var tip := soil + (offset + Vector3.UP * length) * height
		_m.cylinder(soil, tip, 0.009, 0.004, &"leaf_dark", 3)
		if tall:
			_m.cylinder(tip, tip + Vector3.UP * height * 0.32, 0.029, 0.009, flower, 5)
		else:
			_bloom(tip, height * 0.24, flower)
