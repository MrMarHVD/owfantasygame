class_name OreicJail
extends Node3D
## A pair of cells recessed into the back of a ten-metre chamber.
## Each barred leaf rides an overhead iron track toward the nearest wall.

## The rails are clear and the prisoner can move.
signal opened(index: int)

const SIDES := [-1.0, 1.0]
const CENTRE := 2.2
const FRONT := -0.65
const HALF_GAP := 0.82
const TRAVEL := 1.71
const STRAW := [&"oak", &"cedar", &"wood", &"mortar", &"sand"]

var _unlocked := [false, false]
var _leaves: Array[MeshInstance3D] = []
var _locks: Array[StaticBody3D] = []
var _rng := RandomNumberGenerator.new()


func build(site_seed: int) -> void:
	_rng.seed = site_seed ^ 0x9BE7
	var material := OreicFurnishings.material()
	var m := CityMesh.new()
	# Floor-to-vault partition. Keep the front central post clear of the
	# moving leaves, which run in a plane just ahead of the fixed grillage.
	m.frame = Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0, FRONT))
	_grille(m, 0.0, 4.55)
	m.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, FRONT))
	_post(m, 0.0)
	_grille(m, -CENTRE + HALF_GAP, CENTRE - HALF_GAP)
	for side: float in SIDES:
		var x := side * CENTRE
		var outer := x + side * HALF_GAP
		_grille(m, outer, side * 5.16)
		_post(m, x - side * (HALF_GAP + 0.06))
		_post(m, outer + side * 0.06)
		_track(m, x, side)
		_gate(x, side, material)
		m.frame = Transform3D.IDENTITY
		_shackles(m, x)
		_pallet(m, side)
		_pail(m, Vector3(side * 0.51, 0, _rng.randf_range(-4.25, -3.61)))
		m.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, FRONT))
	m.instantiate(self, "Stockade", material)


func is_open(index: int) -> bool:
	return _unlocked[index]


func unlock(index: int) -> void:
	if is_open(index):
		return
	_unlocked[index] = true
	var leaf := _leaves[index]
	var stop: float = leaf.position.x + SIDES[index] * TRAVEL
	# The rollers take up the slack, run down the rail and hit its stop.
	var slide := create_tween().set_trans(Tween.TRANS_SINE)
	slide.tween_property(leaf, "position:y", 0.016, 0.10)
	slide.tween_property(leaf, "position:x", stop, 0.68)
	slide.tween_property(leaf, "position:y", 0.0, 0.08)
	slide.tween_callback(_release.bind(index))


func _release(index: int) -> void:
	_locks[index].collision_layer = 0
	opened.emit(index)


func _post(m: CityMesh, x: float) -> void:
	m.box(Vector3(x, 2.15, 0), Vector3(0.12, 4.3, 0.135), &"walnut")
	for y: float in [0.19, 0.89, 2.55, 3.16]:
		m.box(Vector3(x, y, 0), Vector3(0.14, 0.115, 0.16), &"iron")
		_rivet(m, Vector3(x, y, 0.08))


func _grille(m: CityMesh, a: float, b: float) -> void:
	var length := absf(b - a)
	var x := (a + b) / 2.0
	m.collider(Vector3(x, 2.15, 0), Vector3(length, 4.3, 0.14))
	for y: float in [0.19, 0.89, 2.55, 3.16]:
		m.box(Vector3(x, y, 0), Vector3(length, 0.075, 0.092), &"iron")
	var count := ceili(length / 0.20)
	for i in count:
		var px := lerpf(a, b, (i + 0.5) / count)
		var lean := _rng.randf_range(-0.022, 0.022)
		m.cylinder(Vector3(px, 0, 0), Vector3(px + lean, 4.3, 0), 0.026, 0.019, &"iron", 6)
		for y: float in [0.89, 2.55]:
			_rivet(m, Vector3(px + lean * y / 4.3, y, 0.046))


func _track(m: CityMesh, x: float, side: float) -> void:
	# Solid beam above the bars. Its fixed collision leaves 2.6 m of headroom.
	m.box(Vector3(x, 2.87, 0), Vector3(1.67, 0.21, 0.16), &"walnut")
	m.collider(Vector3(x, 3.45, 0), Vector3(1.64, 1.7, 0.22))
	for i in 8:
		var start := Vector3(x + (i - 3.5) * 0.205, 2.87, 0)
		m.cylinder(start, start + Vector3.UP * 1.43, 0.024, 0.022, &"iron", 6)
	m.box(Vector3(x + side * 0.84, 2.64, 0.15), Vector3(3.67, 0.057, 0.09), &"iron")
	for offset: float in [-0.89, 0.88, 2.58]:
		var anchor := Vector3(x + side * offset, 2.64, 0.08)
		m.box(anchor, Vector3(0.11, 0.054, 0.21), &"iron")


func _gate(x: float, side: float, material: Material) -> void:
	var gate := CityMesh.new()
	for edge: float in SIDES:
		gate.box(Vector3(edge * 0.82, 1.29, 0), Vector3(0.09, 2.52, 0.09), &"iron")
		var wheel := Vector3(edge * 0.6, 2.74, 0)
		gate.cylinder(wheel + Vector3.FORWARD * 0.04, wheel + Vector3.BACK * 0.04, 0.075, 0.075, &"iron")
		gate.beam(wheel + Vector3.BACK * 0.07, Vector3(edge * 0.6, 2.44, 0.07), 0.055, 0.032, &"iron")
		_rivet(gate, wheel + Vector3.BACK * 0.09)
	for y: float in [0.11, 0.36, 2.37, 2.51]:
		gate.box(Vector3(0, y, 0), Vector3(1.65, 0.082, 0.097), &"iron")
		for edge: float in SIDES:
			_rivet(gate, Vector3(edge * 0.82, y, 0.05))
	# Even count leaves a straight sightline to the prisoner's chest.
	for j in 8:
		var start := Vector3((j - 3.5) * 0.186, 0.11, 0)
		gate.cylinder(start, start + Vector3.UP * 2.4, 0.022, 0.023, &"iron", 6)
		for y: float in [0.36, 2.37]:
			_rivet(gate, Vector3(start.x, y, 0.048))
	_lock_plate(gate, Vector3(-side * 0.694, 1.19, 0.055))
	var leaf := gate.instantiate(self, "CellGate%d" % _leaves.size(), material)
	leaf.position = Vector3(x, 0, FRONT + 0.15)
	_leaves.append(leaf)
	var lock := StaticBody3D.new()
	lock.collision_layer = 2
	lock.collision_mask = 0
	var blocker := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0 * HALF_GAP, 2.6, 0.16)
	blocker.shape = box
	blocker.position = leaf.position + Vector3.UP * 1.3
	lock.add_child(blocker)
	add_child(lock)
	_locks.append(lock)


func _rivet(m: CityMesh, p: Vector3) -> void:
	m.cylinder(p, p + Vector3.BACK * 0.016, 0.021, 0.012, &"iron", 6)


func _lock_plate(m: CityMesh, p: Vector3) -> void:
	m.box(p, Vector3(0.32, 0.355, 0.07), &"iron")
	m.box(p + Vector3.BACK * 0.042, Vector3(0.168, 0.168, 0.023), &"iron", Basis(Vector3.BACK, PI / 4.0))
	for s: float in SIDES:
		for t: float in SIDES:
			_rivet(m, p + Vector3(s * 0.124, t * 0.143, 0.036))
	var boss := p + Vector3(0, 0.017, 0.053)
	m.cylinder(boss, boss + Vector3.BACK * 0.016, 0.055, 0.046, &"gold", 8)
	m.cylinder(boss + Vector3.BACK * 0.016, boss + Vector3.BACK * 0.02, 0.024, 0.024, &"shadow", 8)
	m.box(boss + Vector3(0, -0.041, 0.012), Vector3(0.021, 0.063, 0.013), &"shadow")
	var hinge := p + Vector3(0, -0.145, 0.079)
	m.cylinder(hinge + Vector3.LEFT * 0.043, hinge + Vector3.RIGHT * 0.043, 0.033, 0.033, &"iron", 7)
	_ring(m, hinge + Vector3.DOWN * 0.077, Vector3.RIGHT * 0.073, 0.077, 0.014)


func _ring(m: CityMesh, center: Vector3, across: Vector3, radius: float, gauge: float) -> void:
	var previous := center + across
	for i in range(1, 11):
		var angle := i * TAU / 10.0
		var point := center + across * cos(angle) + Vector3.UP * (radius * sin(angle))
		m.beam(previous, point, gauge, gauge, &"iron")
		previous = point


func _shackles(m: CityMesh, x: float) -> void:
	var beam := Vector3(x, 1.94, -4.7)
	m.box(beam, Vector3(1.98, 0.19, 0.5), &"walnut")
	for side: float in SIDES:
		var pin := beam + Vector3(side * 0.62, 0.0, 0.26)
		m.box(pin, Vector3(0.164, 0.2, 0.05), &"iron")
		m.cylinder(pin, pin + Vector3.BACK * 0.105, 0.04, 0.037, &"iron", 6)
		var link := pin + Vector3(0, -0.057, 0.085)
		for i in _rng.randi_range(7, 11):
			var axis := Vector3.RIGHT if i % 2 == 0 else Vector3.BACK
			_ring(m, link, axis * 0.029, 0.061, 0.014)
			link.y -= 0.097
		var axis := Vector3.RIGHT.rotated(Vector3.UP, side * 0.44)
		_ring(m, link + Vector3.DOWN * 0.025, axis * 0.08, 0.083, 0.033)
		m.box(link + axis * 0.084 + Vector3.DOWN * 0.025, Vector3(0.052, 0.066, 0.045), &"iron")


func _pallet(m: CityMesh, side: float) -> void:
	# A worn straw bed and scattered stalks. Keep the whole fall zone
	# under the captive and the passage to the gate free of furniture.
	var base := Vector3(side * 3.99, 0.0, -3.17)
	for i in 4:
		var slat := base + Vector3((i - 1.5) * 0.25, 0.047, _rng.randf_range(-0.08, 0.08))
		m.box(slat, Vector3(0.235, 0.088, 2.05), &"walnut")
	for i in 9:
		var tuft := base + Vector3(0.0, 0.118, (i - 4) * 0.208)
		m.ball(tuft, Vector3(_rng.randf_range(0.45, 0.54), 0.084, 0.223), &"wood", 7, 3)
	for i in 275:
		var loose := i > 220
		var point := base + Vector3(_rng.randf_range(-0.47, 0.47), _rng.randf_range(0.184, 0.21),
				_rng.randf_range(-0.94, 0.94))
		if loose:
			point = Vector3(side * _rng.randf_range(0.35, 3.6), 0.005, _rng.randf_range(-4.45, -0.96))
		var length := _rng.randf_range(0.064, 0.24)
		var heading := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(-1.6, 1.6))
		var half := heading * length
		var tip := Vector3.DOWN * (0.0 if loose else _rng.randf_range(0.006, 0.072))
		var edge := Vector3.UP.cross(heading) * _rng.randf_range(0.003, 0.01)
		var color: StringName = STRAW[_rng.randi_range(0, STRAW.size() - 1)]
		m.tri(point - half + tip, point - edge, point + edge, color)
		m.tri(point + half + tip, point + edge, point - edge, color)
	var bolster := base + Vector3(0, 0.237, -0.74)
	m.ball(bolster, Vector3(0.4, 0.108, 0.148), &"soil")
	for dx: float in [-0.23, 0.29]:
		_ring(m, bolster + Vector3.RIGHT * dx, Vector3.BACK * 0.121, 0.089, 0.019)


func _pail(m: CityMesh, base: Vector3) -> void:
	for i in 12:
		var axes := Basis(Vector3.UP, i * TAU / 12.0)
		var h := _rng.randf_range(0.31, 0.34)
		var dye := &"walnut" if i % 3 == 0 else &"wood"
		m.box(base + axes.z * 0.16 + Vector3.UP * h * 0.5, Vector3(0.085, h, 0.02), dye, axes)
	for h: float in [0.046, 0.265]:
		var band := base + Vector3.UP * h
		m.cylinder(band, band + Vector3.UP * 0.03, 0.177, 0.177, &"iron", 12)
	m.cylinder(base + Vector3.UP * 0.29, base + Vector3.UP * 0.297, 0.15, 0.15, &"shadow", 12)
