class_name CityFlora
extends RefCounted
## Climbing roses, planted railings and ceramic planters. Everything grows in
## house-local space so a lot can rotate or move without changing its planting.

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
		_fan(root, 0.16, 8, &"sorrel" if i % 2 else &"plantain")


## Woody cane following the masonry, with lateral shoots and a drooping tip.
func _trail(path: PackedVector3Array, flower: StringName, scale: float) -> void:
	var prev := path[0]
	var phase := _rng.randf_range(0.0, TAU)
	for i in range(1, path.size()):
		var start := path[i - 1]
		var count := ceili(start.distance_to(path[i]) / (0.255 * scale))
		for step in range(1, count + 1):
			var p := start.lerp(path[i], float(step) / count)
			phase += _rng.randf_range(0.65, 1.22)
			p += Vector3(0.09 * sin(phase), 0.05 * cos(phase), 0.055 * cos(phase * 2.0))
			_m.cylinder(prev, p, 0.024 * scale, 0.022 * scale, &"bark", 3)
			var spread := _rng.randf_range(0.7, 1.14) * scale
			var leaf := &"bramble" if _rng.randf() < 0.74 else &"canopy"
			_fan(p, 0.405 * spread, 9, leaf, true)
			var offset := Vector3(0.24 * sin(phase * 2.7), 0.20 * cos(phase * 2.1), 0.22)
			var tip := p + offset * spread
			_m.cylinder(p, tip, 0.009 * scale, 0.004 * scale, &"leaf_dark", 3)
			_fan(tip, 0.245 * spread, 5, &"bramble", true)
			if _rng.randf() < 0.74:
				_bloom(tip, _rng.randf_range(0.074, 0.119) * spread, flower)
				if _rng.randf() < 0.52:
					var side := Vector3(0.105, -0.09, 0.055) * spread
					var base := tip.lerp(p, 0.35)
					_m.cylinder(base, tip + side, 0.005, 0.003, &"leaf", 3)
					_bloom(tip + side, 0.069 * spread, flower)
			prev = p


## Map each spray from its stem to its tip, rolling around the stem so
## the neighbouring leaf surfaces catch different amounts of light.
func _fan(center: Vector3, size: float, count: int, kind: StringName, trailing := false) -> void:
	var aspect := 0.94
	if kind == &"fern":
		aspect = 0.27
	elif kind == &"plantain":
		aspect = 0.47
	var angle := _rng.randf_range(0.0, TAU)
	for i in count:
		angle += GOLDEN_ANGLE
		var radial := Vector3(cos(angle), 0, sin(angle))
		var reach := size * _rng.randf_range(0.68, 1.26)
		var y := 0.96 - (1.78 if trailing else 0.97) * float(i) / count
		var axis := Vector3.UP * y + radial * sqrt(1.0 - y * y)
		var tip := center + axis * reach
		var edge := radial.cross(Vector3.UP) * aspect * reach * 0.5
		var roll := _rng.randf_range(-0.98, 0.98)
		var base := edge.rotated(axis, roll - 0.21)
		var end := edge.rotated(axis, roll + 0.21)
		_m.card(center - base, center + base, tip + end, tip - end, kind)


## Overlapping rows of cupped petals. The outer lips roll away from the
## flower, while tightly furled inner petals enclose the pollen centre.
func _bloom(center: Vector3, radius: float, flower: StringName) -> void:
	var normal := Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(0.0, 1.2), 1).normalized()
	var x := Vector3.UP.cross(normal).normalized() * radius
	var y := normal.cross(x)
	var up := normal * radius
	var angle := _rng.randf_range(0.0, TAU)
	for layer in 3:
		var count := 6 - layer
		var tint := flower
		if (flower == &"pink" and layer == 2) or (flower == &"rose" and layer > 0):
			tint = &"rose"
		elif flower == &"rose":
			tint = &"pink"
		var foot := center + up * (layer * 0.18)
		for i in count:
			angle += TAU / count + _rng.randf_range(-0.12, 0.12)
			var out := (cos(angle) * x + sin(angle) * y) * _rng.randf_range(0.91, 1.09)
			var across := normal.cross(out)
			var spread := 1.0 - layer * 0.36
			var edge := across * (0.54 - layer * 0.13)
			var heart := foot + out * (0.64 * spread) + up * 0.37
			var lip := center + up * (0.40 + layer * 0.24) + out * spread
			var left := heart - edge + up * 0.085
			var right := heart + edge + up * 0.14
			var a := lip - edge * 0.68 - out * 0.08
			var b := lip + edge * 0.68 - out * 0.08 + up * 0.06
			_m.tri(foot, left, heart, tint)
			_m.tri(foot, heart, right, tint)
			_m.quad(left, a, lip, heart, tint)
			_m.quad(heart, lip, b, right, tint)
	_m.cylinder(center + up * 0.48, center + up * 0.72, radius * 0.15, radius * 0.12, &"gold", 5)


## Lavender florets sit in separate whorls, tightly spaced at the tip.
func _lavender(base: Vector3, axis: Vector3, length: float) -> void:
	var lateral := axis.cross(Vector3.BACK).normalized()
	var turn := _rng.randf_range(0.0, TAU)
	var stalk := axis * length
	_m.cylinder(base, base + stalk, 0.003, 0.001, &"leaf", 3)
	for i in 7:
		var t := float(i) / 7
		var joint := base + stalk * (t * (1.42 - 0.42 * t))
		var width := length * (0.112 - 0.045 * t)
		for petal in 4:
			turn += PI * 0.5 + _rng.randf_range(-0.18, 0.18)
			var out := lateral.rotated(axis, turn) * width
			var side := out.cross(axis) * 0.56
			var tip := joint + out + axis * width * _rng.randf_range(0.52, 1.38)
			var top := tip + axis * width * 0.84
			_m.quad(joint, tip + side, top, tip - side, &"lavender")
			_m.tri(tip + side, tip + out * 0.48, top, &"lavender")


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
	var sides := 20 if height > 0.35 else 14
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
	# A low skirt of leaves softens the lip of each pot. Flower stems
	# emerge among taller central growth and lean away from their neighbours.
	_fan(soil, height * 0.63, 16, &"plantain")
	_fan(soil, height * 0.94, 14, &"fern" if tall else &"bramble")
	var count := _rng.randi_range(12, 16) if tall else _rng.randi_range(6, 10)
	var phase := _rng.randf_range(0, TAU)
	for i in count:
		var a := phase + GOLDEN_ANGLE * i
		var radial := Vector3(cos(a), 0, sin(a))
		var spread := sqrt(float(i) / count)
		var reach := _rng.randf_range(0.85, 1.18) - 0.29 * spread
		var tip := soil + (radial * spread * 0.68 + Vector3.UP * reach * (1.42 if tall else 0.93)) * height
		var elbow := soil.lerp(tip, _rng.randf_range(0.32, 0.64)) + radial * height * 0.08
		_m.cylinder(soil, elbow, 0.005, 0.004, &"leaf_dark", 3)
		_m.cylinder(elbow, tip, 0.004, 0.002, &"leaf", 3)
		_fan(elbow, height * 0.66, 4, &"sprig" if tall else &"bramble", tall)
		if tall:
			_lavender(tip, elbow.direction_to(tip), _rng.randf_range(0.23, 0.39) * height)
		else:
			_bloom(tip, minf(0.095, height * _rng.randf_range(0.17, 0.28)), flower)
