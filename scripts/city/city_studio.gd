class_name CityStudio
extends RefCounted
## Third-floor trades. A work surface sits under the rear window. Tools and
## storage match the trade and line the walls, keeping the central aisle clear.

enum Trade { SCRIBE, HERBALIST, WEAVER }

const DYES: Array[StringName] = [&"blue", &"navy", &"terracotta", &"walnut", &"leaf_dark"]
const TIMBERS: Array[StringName] = [&"cedar", &"oak", &"wood"]
const GLAZES: Array[StringName] = [&"blue", &"terracotta", &"cream", &"leaf_dark"]

var _rng := RandomNumberGenerator.new()
var _m: CityMesh
var _wood: StringName
var _dye: StringName


static func build(m: CityMesh, lot: Dictionary, level: int) -> void:
	var atelier := CityStudio.new()
	atelier._m = m
	atelier._rng.seed = int(lot.seed) ^ 0xA713 ^ level
	atelier._wood = TIMBERS[atelier._rng.randi_range(0, TIMBERS.size() - 1)]
	atelier._dye = DYES[atelier._rng.randi_range(0, DYES.size() - 1)]
	var saved := m.frame
	m.frame = saved.translated_local(Vector3(0.25 - lot.width * 0.5, 0.007, 0.25 - lot.depth))
	atelier._furnish(lot.width - 3.1, lot.depth - 2.37)
	m.frame = saved


func _furnish(width: float, depth: float) -> void:
	var trade := _rng.randi_range(0, 2)
	var room := _m.frame
	# Origin at the left rear corner. Centre on a window, but keep the
	# corner clear of the shelf unit on even the smallest lot.
	var x := (width + 3.1) * 0.27 - 0.25 + _rng.randf_range(-0.17, 0.17)
	_m.frame = room.translated_local(Vector3(x, 0, 0.55))
	_workbench()
	match trade:
		Trade.SCRIBE:
			_manuscript()
		Trade.HERBALIST:
			_mortar()
		Trade.WEAVER:
			_thread()
	_m.frame = room.translated_local(Vector3(x + _rng.randf_range(-0.19, 0.19), 0, 1.22))
	_stool()
	var along := _rng.randf_range(1.4, depth - 1.1)
	_m.frame = room.translated_local(Vector3(width - 0.13, 0, along)).rotated_local(Vector3.UP, -PI * 0.5)
	if trade == Trade.WEAVER:
		_loom()
	else:
		_rack(trade)
	if depth > 4.9 and along < depth - 2.8:
		_m.frame = room.translated_local(Vector3(width - 0.13, 0, depth - 1.05)).rotated_local(Vector3.UP, -PI * 0.5)
		_rack(Trade.SCRIBE, 2)
	_m.frame = room.translated_local(Vector3(0.43, 0, depth - 0.78)).rotated_local(Vector3.UP, PI * 0.5)
	_chest()
	_m.frame = room.translated_local(Vector3(1.85, 0.002, (depth + 1.6) * 0.5))
	_rug(minf(depth - 1.86, 2.7))


func _workbench() -> void:
	_m.collider(Vector3(0, 0.38, 0), Vector3(1.86, 0.76, 0.78))
	for i in 4:
		_m.box(Vector3(0, 0.72, (i - 1.5) * 0.195), Vector3(1.86, 0.08, 0.192), _wood)
	for s: float in [-1.0, 1.0]:
		_m.box(Vector3(0, 0.61, s * 0.30), Vector3(1.64, 0.14, 0.07), &"walnut")
		for end: float in [-1.0, 1.0]:
			var leg := Vector3(s * 0.77, 0.34, end * 0.30)
			_m.box(leg, Vector3(0.11, 0.68, 0.11), _wood)
			_m.box(leg + Vector3.DOWN * 0.25, Vector3(0.13, 0.055, 0.13), &"walnut")
		_m.box(Vector3(s * 0.77, 0.18, 0), Vector3(0.065, 0.10, 0.60), &"wood")
		_m.box(Vector3(s * 0.39, 0.611, 0.342), Vector3(0.59, 0.113, 0.025), _wood)
		_m.cylinder(Vector3(s * 0.39, 0.61, 0.353), Vector3(s * 0.39, 0.61, 0.39), 0.018, 0.024, &"gold", 7)
	_m.box(Vector3(0, 0.18, 0), Vector3(1.55, 0.078, 0.07), &"wood")


func _stool() -> void:
	_m.collider(Vector3(0, 0.23, 0), Vector3(0.43, 0.46, 0.43))
	_m.cylinder(Vector3.UP * 0.39, Vector3.UP * 0.46, 0.21, 0.23, _wood, 10)
	_m.cylinder(Vector3.UP * 0.46, Vector3.UP * 0.49, 0.204, 0.18, _dye, 10)
	for i in 3:
		var radial := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 3)
		_m.cylinder(radial * 0.18, radial * 0.13 + Vector3.UP * 0.4, 0.024, 0.037, &"walnut", 6)


## Brass fittings on the board corners and a ribbon across the gutter.
func _manuscript() -> void:
	for s: float in [-1.0, 1.0]:
		_m.box(Vector3(s * 0.132, 0.774, 0.08), Vector3(0.264, 0.028, 0.36), _dye)
		_m.box(Vector3(s * 0.124, 0.809, 0.08), Vector3(0.244, 0.042, 0.33), &"linen")
		for end: float in [-1.0, 1.0]:
			_m.box(Vector3(s * 0.247, 0.789, end * 0.164 + 0.08), Vector3(0.034, 0.005, 0.032), &"gold")
		for i in 10:
			var ink := &"terracotta" if i == 0 else &"wood"
			var w := _rng.randf_range(0.125, 0.194)
			_m.box(Vector3(s * 0.123, 0.831, i * 0.026 - 0.04), Vector3(w, 0.002, 0.004), ink)
	_m.box(Vector3(0.017, 0.834, 0.174), Vector3(0.014, 0.004, 0.30), &"rose")
	for i in 3:
		var y := 0.76 + i * 0.056
		var tilt := Basis(Vector3.UP, _rng.randf_range(-0.23, 0.23))
		_m.box(Vector3(-0.60, y + 0.028, 0), Vector3(0.269, 0.056, 0.345), DYES[i], tilt)
		_m.box(Vector3(-0.60, y + 0.028, 0.010), Vector3(0.245, 0.036, 0.342), &"cream", tilt)
	_vessel(Vector3(0.49, 0.76, -0.06), 0.13, &"iron")
	var tip := Vector3(0.70, 1.25, -0.17)
	var stem := Vector3(0.535, 0.958, -0.085)
	_m.beam(Vector3(0.49, 0.87, -0.06), tip, 0.009, 0.009, &"gold")
	for s: float in [-1.0, 1.0]:
		_m.tri(stem, tip, stem.lerp(tip, 0.53) + Vector3(0.05, -0.03, 0) * s, &"linen")


func _mortar() -> void:
	for i in 4:
		_vessel(Vector3(-0.72 + i * 0.26, 0.76, -0.224), _rng.randf_range(0.14, 0.28), GLAZES[i])
	_m.cylinder(Vector3(0, 0.76, 0.15), Vector3(0, 0.9, 0.15), 0.082, 0.146, &"marble")
	_m.cylinder(Vector3(0, 0.9, 0.15), Vector3(0, 0.901, 0.15), 0.119, 0.119, &"leaf_dark")
	_m.cylinder(Vector3(0, 0.90, 0.15), Vector3(0.176, 1.075, 0.15), 0.035, 0.024, &"sand", 7)
	_vessel(Vector3(0.6, 0.76, -0.089), 0.32, _dye)
	for i in 11:
		var tip := Vector3(0.6 + _rng.randf_range(-0.19, 0.19), _rng.randf_range(1.29, 1.57), _rng.randf_range(-0.22, 0.08))
		var base := Vector3(0.6, 1.07, -0.089)
		_m.beam(base, tip, 0.007, 0.007, &"leaf_dark")
		_m.cylinder(tip.lerp(base, 0.23), tip, 0.02, 0.008, &"lavender", 5)
		var leaf := base.lerp(tip, 0.3)
		_m.tri(leaf, leaf + Vector3(0, 0.05, 0), leaf + Vector3((tip.x - base.x) * 0.63, 0.05, 0.04), &"leaf")


func _thread() -> void:
	for i in 4:
		var base := Vector3(-0.69 + i * 0.21, 0.76, -0.17)
		_m.cylinder(base, base + Vector3.UP * 0.24, 0.035, 0.035, _wood, 7)
		_m.cylinder(base + Vector3.UP * 0.02, base + Vector3.UP * 0.22, 0.076, 0.076, DYES[i], 9)
	for i in 3:
		_m.box(Vector3(0.52, 0.794 + 0.068 * i, 0.0), Vector3(0.49, 0.068, 0.41), &"linen" if i == 1 else _dye)
	for i in 2:
		var center := Vector3(-0.30, 0.78, 0.052 + 0.08 * i)
		_m.cylinder(center - Vector3.RIGHT * 0.32, center + Vector3.RIGHT * 0.32, 0.02, 0.02, &"cedar", 7)


func _vessel(base: Vector3, height: float, glaze: StringName) -> void:
	var shoulder := base + Vector3.UP * height * 0.62
	var rim := base + Vector3.UP * height * 0.86
	_m.cylinder(base, shoulder, height * 0.26, height * 0.36, glaze, 8)
	_m.cylinder(shoulder, rim, height * 0.36, height * 0.17, glaze, 8)
	_m.cylinder(rim, base + Vector3.UP * height, height * 0.18, height * 0.18, glaze, 8)
	_m.cylinder(base + Vector3.UP * height, base + Vector3.UP * (height + 0.008), height * 0.19, height * 0.19, &"gold", 8)


## Either a scriptorium book press or open shelving for glazed herb jars.
func _rack(trade: int, rows := 4) -> void:
	var height := rows * 0.44 + 0.18
	_m.collider(Vector3(0, height * 0.5, 0.21), Vector3(1.54, height, 0.46))
	_m.box(Vector3(0, height * 0.5, 0.02), Vector3(1.50, height, 0.04), &"walnut")
	for side: float in [-1.0, 1.0]:
		_m.box(Vector3(side * 0.72, height * 0.5, 0.22), Vector3(0.08, height, 0.42), _wood)
	_m.box(Vector3(0, height - 0.04, 0.215), Vector3(1.62, 0.08, 0.49), &"walnut")
	for row in rows:
		var y := 0.14 + 0.44 * row
		_m.box(Vector3(0, y - 0.032, 0.23), Vector3(1.41, 0.064, 0.415), _wood)
		if trade == Trade.HERBALIST:
			for i in 5:
				var jar := Vector3((i - 2) * 0.265, y, _rng.randf_range(0.21, 0.30))
				_vessel(jar, _rng.randf_range(0.16, 0.31), GLAZES[row])
		else:
			var left := -0.675
			while left < 0.55:
				var w := _rng.randf_range(0.069, 0.119)
				var h := _rng.randf_range(0.20, 0.35)
				var spine := _rng.randf_range(0.324, 0.411)
				var book := Vector3(left + w * 0.5, y + h * 0.5, spine - 0.126)
				_m.box(book, Vector3(w, h, 0.252), DYES[_rng.randi_range(0, 4)])
				_m.box(book + Vector3(0, h * 0.28, 0.126), Vector3(w * 0.88, 0.017, 0.004), &"gold")
				left += w + 0.006


func _loom() -> void:
	_m.collider(Vector3(0, 1.01, 0.23), Vector3(1.53, 2.02, 0.56))
	for s: float in [-1.0, 1.0]:
		_m.box(Vector3(s * 0.68, 1.03, 0.20), Vector3(0.115, 2.06, 0.11), _wood)
		_m.box(Vector3(s * 0.68, 0.055, 0.20), Vector3(0.14, 0.11, 0.625), &"walnut")
		_m.beam(Vector3(s * 0.68, 0.06, 0.47), Vector3(s * 0.68, 0.65, 0.2), 0.062, 0.062, _wood)
	for y: float in [0.39, 1.86]:
		_m.cylinder(Vector3(-0.82, y, 0.20), Vector3(0.82, y, 0.20), 0.074, 0.074, &"walnut", 10)
	for i in 34:
		_m.box(Vector3((i - 16.5) * 0.032, 1.15, 0.224), Vector3(0.007, 1.42, 0.007), &"linen")
	_m.box(Vector3(0, 0.76, 0.25), Vector3(1.09, 0.82, 0.026), _dye)
	_m.box(Vector3(0, 1.19, 0.24), Vector3(1.22, 0.045, 0.09), &"cedar")
	for i in 5:
		_m.box(Vector3((i - 2) * 0.203, 0.745, 0.264), Vector3(0.13, 0.13, 0.008),
				&"linen", Basis(Vector3.BACK, PI * 0.25))
	for y: float in [0.51, 0.55, 0.94, 0.98]:
		_m.box(Vector3(0, y, 0.264), Vector3(1.086, 0.016, 0.008), &"gold")


func _chest() -> void:
	_m.collider(Vector3(0, 0.31, 0), Vector3(1.21, 0.62, 0.57))
	for i in 4:
		_m.box(Vector3(0, 0.065 + i * 0.13, 0), Vector3(1.18, 0.127, 0.54), _wood)
	_m.box(Vector3(0, 0.57, 0), Vector3(1.21, 0.10, 0.57), &"walnut")
	for x: float in [-0.45, 0.45]:
		_m.box(Vector3(x, 0.313, 0), Vector3(0.067, 0.626, 0.586), &"iron")
		for i in 4:
			var pin := Vector3(x, i * 0.15 + 0.085, 0.293)
			_m.cylinder(pin, pin + Vector3.BACK * 0.013, 0.017, 0.011, &"gold", 6)
	_m.box(Vector3(0, 0.449, 0.286), Vector3(0.134, 0.25, 0.038), &"iron")
	_m.box(Vector3(0, 0.435, 0.312), Vector3(0.08, 0.068, 0.023), &"gold")


func _rug(length: float) -> void:
	_m.box(Vector3.ZERO, Vector3(1.55, 0.004, length), _dye)
	for s: float in [-1.0, 1.0]:
		_m.box(Vector3(s * 0.683, 0.003, 0), Vector3(0.04, 0.003, length - 0.16), &"sand")
		_m.box(Vector3(0, 0.003, s * (length * 0.5 - 0.10)), Vector3(1.32, 0.003, 0.04), &"sand")
		for i in 24:
			_m.box(Vector3((i - 11.5) * 0.063, 0, s * (length * 0.5 + 0.029)), Vector3(0.018, 0.003, 0.067), &"linen")
	for x in [-0.39, 0.0, 0.39]:
		for i in 3:
			_m.box(Vector3(x, 0.003, length * (i - 1) * 0.235), Vector3(0.185, 0.003, 0.185),
					&"sand", Basis(Vector3.UP, PI * 0.25))
