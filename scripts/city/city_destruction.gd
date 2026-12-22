extends RefCounted
## Reuse the district's joinery, masonry and slating at their original scale.
## Only build loose sections at impact. Intact houses remain single batches.

const Debris := preload("res://scripts/world/blast_debris.gd")
const Flash := preload("res://scripts/world/blast_fx.gd")
const STONES := [&"limestone", &"sand", &"cream", &"mortar"]
const SLATES := [&"slate", &"slate_blue", &"slate_light"]

var _city: City
var _lot: Dictionary
var _point: Vector3
var _radius: float
var _finish: Material
var _rng := RandomNumberGenerator.new()


## Test in each lot's street frame. Only the nearest house in the high-pressure
## core fails, even on narrow lanes where the shock reaches both terraces.
static func blast(host: Node3D, point: Vector3, radius: float) -> bool:
	if radius <= 0.0 or not host.is_inside_tree():
		return false
	var district: City
	var index := -1
	var best := radius * 0.5
	for city: City in host.get_tree().get_nodes_in_group(&"city_districts"):
		if city.get_world_3d() != host.get_world_3d() or city.is_queued_for_deletion():
			continue
		var hit := city.to_local(point)
		for i in city.plan.houses.size():
			var lot: Dictionary = city.plan.houses[i]
			var p: Vector3 = lot.frame.affine_inverse() * hit
			var half: float = lot.width * 0.5
			var dx := maxf(0, absf(p.x) - half)
			var dz := maxf(0, maxf(p.z, -lot.depth - p.z))
			if dx > best or dz > best:
				continue
			var shell := city.house(i)
			if not shell or shell.is_queued_for_deletion():
				continue
			var dy := maxf(0, maxf(-p.y, p.y - shell.get_aabb().end.y))
			var distance := Vector3(dx, dy, dz).length()
			if distance <= best:
				district = city
				index = i
				best = distance
	if index < 0:
		return false
	var collapse := new()
	collapse._destroy(district, index, point, radius)
	return true


func _destroy(city: City, index: int, point: Vector3, radius: float) -> void:
	_city = city
	_lot = city.plan.houses[index]
	_point = point
	_radius = radius
	_rng.seed = _lot.seed ^ 0xA553
	var shell := city.house(index)
	_finish = shell.material_override
	# Tear the actual leaf from its hinges, including an open or moving door.
	var leaf := shell.find_child("Leaf", true, false) as MeshInstance3D
	Debris.launch_piece(city, leaf.mesh, leaf.global_transform, point, radius, &"wood", _finish)
	_roof(shell)
	_walls()
	Flash.collapse(city, city.global_transform * _lot.frame,
			Vector3(_lot.width, _lot.floors * CityHouse.STOREY, _lot.depth))
	# The doorway owns the proximity trigger, the rooms own the lights.
	# Retire their collisions before any more physics queries this tick.
	for node: Node3D in [shell, city.get_node("Rooms%02d" % index),
			city.get_node_or_null("Skyline%02d" % index)]:
		if not node:
			continue
		node.hide()
		for body: CollisionObject3D in node.find_children("*", "CollisionObject3D", true, false):
			body.collision_layer = 0
			body.collision_mask = 0
		node.queue_free()
	_ruin(index)


func _launch(m: CityMesh, pose: Transform3D, kind: StringName) -> void:
	Debris.launch_piece(_city, m.to_mesh(), _city.global_transform * pose, _point, _radius, kind, _finish)


## The sloped roof colliders follow the generated hips, pitch and gables.
## Lift shingled pieces of sarking directly off those planes.
func _roof(shell: MeshInstance3D) -> void:
	var slopes: Array[CollisionShape3D] = []
	for body: StaticBody3D in shell.find_children("*", "StaticBody3D", false, false):
		for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
			if shape.position.y > _lot.floors * CityHouse.STOREY and shape.basis.y.y < 0.99:
				slopes.append(shape)
	if slopes.is_empty():
		return
	for i in 6:
		var slope := slopes[floori(i * slopes.size() / 6.0)]
		var size: Vector3 = slope.shape.size
		var half_span := minf(size.x * 0.42, _rng.randf_range(0.55, 1.1))
		var run := minf(size.z * 0.9, _rng.randf_range(0.92, 1.65))
		var end := size.x * 0.5 - half_span
		var x := lerpf(-end, end, (i + 0.5) / 6.0)
		var z := (size.z - run) * _rng.randf_range(-0.5, 0.5)
		var m := CityMesh.new()
		m.box(Vector3.DOWN * 0.043, Vector3(half_span * 2, 0.086, run), &"walnut")
		m.frame.origin.y = -CityRoof.EAVE
		CityRoof._slope(m, _rng, half_span, run, 0, 0, run * 0.5, SLATES[i % 2])
		_launch(m, slope.transform.translated_local(Vector3(x, 0.055, z)), &"wood")


func _walls() -> void:
	var height: float = _lot.floors * CityHouse.STOREY
	var center := Vector3(0, 0, -_lot.depth * 0.5)
	for side in 4:
		var rotation := Basis(Vector3.UP, side * PI * 0.5)
		var span: float = _lot.width if side % 2 == 0 else _lot.depth
		var depth: float = _lot.depth if side % 2 == 0 else _lot.width
		var wall: Transform3D = _lot.frame * Transform3D(rotation, center + rotation.z * depth * 0.5)
		# The street window opposite the entrance and the simpler service bays.
		var x := 0.23 * span if side == 2 else 0.0
		if side == 0:
			x = span * (0.31 if _lot.style % 2 == 0 else -0.31)
		var bay := CityMesh.new()
		CityDoors.window(bay, 0, 0, _lot.style if side == 0 else _lot.style + 4)
		_launch(bay, wall.translated_local(Vector3.RIGHT * x), &"stone")
		for j in 3:
			var m := CityMesh.new()
			var y := _rng.randf_range(2.9, height - 0.68)
			var offset := (j - 1.0 + _rng.randf_range(-0.21, 0.21)) * span * 0.32
			for row in _rng.randi_range(1, 3):
				var left := _rng.randf_range(-0.94, -0.49)
				var right := _rng.randf_range(0.47, 0.97)
				var seam := _rng.randf_range(-0.23, 0.23)
				var low := row * 0.4 - 0.25
				for interval in [Vector2(left, seam), Vector2(seam, right)]:
					var stone: StringName = STONES[_rng.randi() % 3]
					var width: float = interval.y - interval.x
					var origin := Vector3(interval.x + width * 0.5, low + 0.2, -CityHouse.WALL * 0.5)
					m.box(origin, Vector3(width - 0.009, 0.39, CityHouse.WALL), stone)
					CityHouse._block(m, interval.x, interval.y, low, low + 0.4, stone, _rng)
			_launch(m, wall.translated_local(Vector3(offset, y, 0)), &"stone")
		var beam := CityMesh.new()
		_timber(beam, _rng.randf_range(1.9, 3.2))
		_launch(beam, wall.translated_local(Vector3(0, CityHouse.STOREY - 0.14, -0.41)), &"wood")


## Keep a walkable deck with nail heads and split boards. Broken courses sit
## over the old wall footprint, thinning out toward the breach.
func _ruin(index: int) -> void:
	var m := CityMesh.new()
	m.frame = _lot.frame
	var half: float = _lot.width * 0.5
	var depth: float = _lot.depth
	var hit: Vector3 = m.frame.affine_inverse() * _city.to_local(_point)
	hit.y = 0
	m.frame.origin.y += CityInterior.FLOOR
	CityStair._slab(m, -half, half, -depth, 0, 0)
	CityDecor._boards(m, _rng, -half, half, -depth, 0)
	var base := m.frame
	# Soot follows the strike. Leave the swatch index in alpha intact so
	# the exposed grain and metal nails still catch the sun independently.
	var origin := _city.to_local(_point)
	origin.y = base.origin.y
	for i in m.vertices.size():
		var distance := m.vertices[i].distance_to(origin)
		var charred := smoothstep(0.35, _radius * 1.6, distance)
		var value := (0.19 + 0.61 * charred) * _rng.randf_range(0.79, 1.1)
		m.colors[i] *= Color(value, value, value, 1)
	for side in 4:
		var span := half * 2.0 if side % 2 == 0 else depth
		var inset := depth * 0.5 if side % 2 == 0 else half
		var facing := Basis(Vector3.UP, PI * 0.5 * side)
		var edge := Transform3D(facing, Vector3.FORWARD * depth * 0.5 + facing.z * inset)
		var count := ceili(span / 0.76)
		for i in count:
			var p := edge * Vector3(((i + 0.5) / count - 0.5) * span, 0, -0.13)
			if p.distance_to(hit) < 1.4 or _rng.randf() < 0.23:
				continue
			var h := _rng.randf_range(0.12, 0.34)
			m.frame = base * Transform3D(facing, p)
			var size := Vector3(span / count * 0.99, h, _rng.randf_range(0.28, 0.44))
			_chip(m, size, STONES[_rng.randi() % STONES.size()])
			m.collider(Vector3.UP * h * 0.45, size * 0.9)
			if _rng.randf() < 0.65:
				_heap(m)
	for i in 115:
		var p := Vector3(_rng.randf_range(-half, half), 0.004, _rng.randf_range(-depth, 0))
		m.frame = base * Transform3D(Basis(Vector3.UP, TAU * _rng.randf()), p)
		if i < 10:
			m.frame.origin.y += 0.067
			_timber(m, _rng.randf_range(0.62, 2.4))
		elif i < 31:
			_chip(m, Vector3(0.37, 0.04, 0.26) * _rng.randf_range(0.54, 1.34), SLATES[i % 3])
		else:
			_chip(m, Vector3(0.32, 0.16, 0.24) * _rng.randf_range(0.21, 1.21), STONES[i % 4])
			if i % 8 == 0:
				_heap(m)
	var ruin := m.instantiate(_city, "Ruin%02d" % index, _finish)
	ruin.set_instance_shader_parameter(&"board_axis", Vector2(base.basis.x.x, base.basis.x.z))


func _heap(m: CityMesh) -> void:
	var anchor := m.frame.translated_local(Vector3.FORWARD * 0.45)
	m.frame = anchor
	_chip(m, Vector3(1.15, 0.185, 1.19), &"mortar")
	for i in 19:
		var t := (i + 0.5) / 19
		var spread := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * t
		spread.y = maxf(0.0, 0.103 - t * 0.21)
		m.frame = anchor.translated_local(spread).rotated_local(Vector3.UP, _rng.randf() * TAU)
		var size := (1.0 - t * 0.83) * _rng.randf_range(0.77, 1.18)
		if i % 3 == 0:
			_chip(m, Vector3(0.69, 0.086, 0.48) * size, SLATES[_rng.randi() % 3])
		else:
			_chip(m, Vector3(0.62, 0.34, 0.42) * size, STONES[_rng.randi() % 4])


func _timber(m: CityMesh, length: float) -> void:
	m.box(Vector3.ZERO, Vector3(length, 0.14, 0.15), &"walnut")
	for i in 5:
		var start := Vector3(length * 0.5, 0, i * 0.03 - 0.06)
		var end := start + Vector3(_rng.randf_range(0.032, 0.31), _rng.randf_range(-0.026, 0.026), 0)
		m.beam(start, end, 0.027, _rng.randf_range(0.055, 0.13), &"oak")


## Chip the upper edges and vary the exposed mortar around each stone.
func _chip(m: CityMesh, size: Vector3, stone: StringName) -> void:
	var first := Vector3.ZERO
	var top := Vector3.ZERO
	var prev := Vector3.ZERO
	var last := Vector3.ZERO
	for i in 8:
		var angle := (i + 0.5) * TAU / 8
		var p := Vector3(cos(angle), 0, sin(angle))
		p *= size * _rng.randf_range(0.34, 0.57)
		var q := p * _rng.randf_range(0.68, 1.0) + Vector3.UP * size.y * _rng.randf_range(0.55, 1.0)
		if i == 0:
			first = p
			top = q
		else:
			m.quad(prev, last, q, p, &"mortar" if i % 3 == 0 else stone)
			m.tri(last, Vector3.UP * size.y, q, stone)
		prev = p
		last = q
	m.quad(prev, last, top, first, stone)
	m.tri(last, Vector3.UP * size.y, top, stone)
