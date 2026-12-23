extends RefCounted
## Each blast trims the same sphere out of the exterior, occupied rooms,
## fittings, distant proxy and Jolt shapes. Only lost bearing walls contribute
## to a progressive structural failure.

const Cut := preload("res://scripts/world/blast_cut.gd")
const Collision := preload("res://scripts/world/blast_collision.gd")
const Debris := preload("res://scripts/world/blast_debris.gd")
const Flash := preload("res://scripts/world/blast_fx.gd")
const STONES := [&"limestone", &"sand", &"cream", &"mortar"]
const SLATES := [&"slate", &"slate_blue", &"slate_light"]
const TIMBERS := [&"wood", &"oak", &"cedar", &"walnut", &"blue", &"navy"]
const SUPPORT_SPACING := .3
const FAILURE := .48

var _city: City
var _lot: Dictionary
var _point: Vector3
var _radius: float
var _finish: Material
var _rng := RandomNumberGenerator.new()
var _samples := {}
var _contact: Dictionary
var _palette := CityPaint.COLORS.keys()
var _falling: Array[MeshInstance3D] = []


static func blast(host: Node3D, point: Vector3, radius: float, contact := {}) -> bool:
	if radius <= 0.0 or not host.is_inside_tree():
		return false
	var changed := false
	for city: City in host.get_tree().get_nodes_in_group(&"city_districts"):
		if city.get_world_3d() != host.get_world_3d() or city.is_queued_for_deletion():
			continue
		var hit := city.to_local(point)
		for i in city.plan.houses.size():
			var lot: Dictionary = city.plan.houses[i]
			var p: Vector3 = lot.frame.affine_inverse() * hit
			# Include overhanging balconies, pitched roofs and street stalls.
			var reach := radius + 2.5
			if absf(p.x) > lot.width * .5 + reach or p.z > reach or p.z < -lot.depth - reach:
				continue
			var shell := city.house(i)
			if not shell or shell.is_queued_for_deletion() or shell.has_meta(&"collapsing"):
				continue
			var damage := new()
			damage._contact = contact
			if damage._breach(city, i, shell, point, radius):
				changed = true
	return changed


func _breach(city: City, index: int, shell: MeshInstance3D, point: Vector3, radius: float) -> bool:
	_city = city
	_lot = city.plan.houses[index]
	_point = point
	_radius = radius
	_rng.seed = hash([_lot.seed, point, radius])
	_finish = shell.material_override
	var rooms := city.get_node("Rooms%02d" % index) as MeshInstance3D
	var skyline := city.get_node_or_null("Skyline%02d" % index) as MeshInstance3D
	var exterior := _cut_part(shell)
	var interior := _cut_part(rooms)
	if not exterior and not interior:
		return false
	if skyline:
		# Godot rebuilds the HLOD parent's rendering instance on mesh swaps.
		var dependency := shell.visibility_parent
		shell.visibility_parent = NodePath()
		Cut.cut(skyline, point, radius)
		if shell.mesh and skyline.mesh:
			shell.visibility_parent = dependency
	if exterior:
		# The old occluder covered the entire wall and a closed door used to
		# hide furniture. Breaches create new sight lines into the building.
		for wall: OccluderInstance3D in shell.find_children("*", "OccluderInstance3D", true, false):
			wall.hide()
		rooms.show()
		for door in shell.get_children():
			if door is CityDoorway:
				door.breached = true
				var leaf := door.find_child("Leaf", true, false) as MeshInstance3D
				if not leaf or not leaf.mesh:
					door.queue_free()
	_scatter()
	if exterior and _unsupported(shell):
		shell.set_meta(&"collapsing", true)
		_falling = [shell, rooms]
		if skyline:
			_falling.append(skyline)
		# A brief delay separates the initial pressure front from gravity.
		var fall := shell.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		fall.tween_interval(.24)
		fall.tween_callback(_give_way.bind(index))
		var height: float = _lot.floors * CityHouse.STOREY + 5.0
		fall.tween_method(_fall, 0.0, 1.0, sqrt(2.0 * height / 9.81)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_callback(_settled)
	return true


func _cut_part(part: MeshInstance3D) -> bool:
	var models := part.find_children("*", "MeshInstance3D", true, false)
	var changed := _cut_mesh(part, true)
	for model: MeshInstance3D in models:
		if _cut_mesh(model):
			changed = true
	for body: StaticBody3D in part.find_children("*", "StaticBody3D", true, false):
		if Collision.cut(body, _point, _radius):
			changed = true
	for lamp: OmniLight3D in part.find_children("*", "OmniLight3D", true, false):
		if lamp.global_position.distance_to(_point) <= _radius:
			lamp.hide()
			lamp.queue_free()
	return changed


func _cut_mesh(model: MeshInstance3D, structural := false) -> bool:
	if not model.mesh:
		return false
	var samples := []
	var edges := []
	if not Cut.cut(model, _point, _radius, samples, edges):
		return false
	if model.name == &"Foliage" or model.has_meta(&"broken_edge"):
		return true
	if structural and model.mesh:
		_fracture(model, edges)
	# One candidate per small cell keeps ornate carved windows from claiming
	# the entire debris budget at the expense of nearby timber and plaster.
	for sample: Dictionary in samples:
		var offset: Vector3 = sample.point - _point
		if offset.length_squared() > _radius * _radius or sample.normal.is_zero_approx():
			continue
		# Flowers, curtains and food in the same batch cannot make stone
		# fragments. Pick only material with a matching physical response.
		var swatch := _swatch(sample.color)
		if swatch in TIMBERS:
			sample.material = &"wood"
		elif swatch in STONES or swatch in SLATES or swatch in [&"marble", &"trim", &"terracotta"]:
			sample.material = &"stone"
		elif swatch in [&"iron", &"gold"]:
			sample.material = &"metal"
		elif swatch in [&"glass", &"plaster"]:
			sample.material = swatch
		else:
			continue
		if offset.length_squared() < _contact.get("distance_squared", INF):
			_contact.distance_squared = offset.length_squared()
			_contact.material = sample.material
			_contact.tint = Color(sample.color, 1)
		var cell := Vector3i((offset / .39).floor())
		if not _samples.has(cell) or swatch in STONES:
			sample.finish = model.material_override
			sample.swatch = swatch
			_samples[cell] = sample
	return true


func _swatch(tint: Color) -> StringName:
	return _palette[clampi(roundi(tint.a * 255), 0, _palette.size() - 1)]


## Expose irregular aggregate and splintered ends along the actual cut.
## A later blast trims this batch just like the surviving masonry.
func _fracture(model: MeshInstance3D, edges: Array) -> void:
	var m := CityMesh.new()
	var cells := {}
	var local := model.global_transform.affine_inverse()
	for edge: Dictionary in edges:
		var mat := _swatch(edge.color)
		var wood := mat in TIMBERS
		if not wood and mat not in STONES and mat != &"plaster":
			continue
		var length: float = edge.a.distance_to(edge.b)
		var count := ceili(length / .32)
		var x: Vector3 = (edge.b - edge.a) / length
		for j in count:
			var p: Vector3 = edge.a.lerp(edge.b, (j + .5) / count)
			var cell := Vector3i(((p - _point) / .16).floor())
			if cells.has(cell):
				continue
			cells[cell] = true
			var z := x.cross(_point - p).normalized()
			if z.is_zero_approx():
				continue
			var inward := z.cross(x)
			m.frame = local * Transform3D(Basis(x, inward, z), p - inward * .055)
			var start := m.colors.size()
			if wood:
				var tip := Vector3(_rng.randf_range(-.065, .065), _rng.randf_range(.1, .34), 0)
				m.beam(Vector3.ZERO, tip, _rng.randf_range(.021, .058), .04, mat)
			else:
				var reach := minf(.14 * _radius, _rng.randf_range(.13, .43))
				_chip(m, Vector3(length / count * 1.58, reach, _rng.randf_range(.24, .42)), mat)
			for i in range(start, m.colors.size()):
				var value := _rng.randf_range(.61, 1.08)
				m.colors[i] = edge.color * Color(value, value, value)
	if not m.vertices.is_empty():
		var detail := m.instantiate(model, "Fracture", model.material_override)
		detail.visibility_range_end = 34.0
		detail.set_meta(&"broken_edge", true)


func _scatter() -> void:
	var pieces := _samples.values()
	for i in mini(pieces.size(), clampi(ceili(5 * _radius), 2, 22)):
		var sample: Dictionary = pieces.pop_at(_rng.randi_range(0, pieces.size() - 1))
		var tint: Color = sample.color
		var swatch: StringName = sample.swatch
		var m := CityMesh.new()
		var scale := minf(_radius * .25, 1.0) * _rng.randf_range(.4, 1.12)
		if sample.material == &"wood":
			_timber(m, .87 * scale)
		else:
			if sample.material in [&"glass", &"metal"]:
				scale *= .38
			var thickness := .07 if swatch in SLATES or sample.material != &"stone" else .28
			var size := Vector3(.64, thickness, _rng.randf_range(.25, .52)) * scale
			m.frame.origin.y = -.36 * size.y
			_chip(m, size, swatch)
		m.colors.fill(tint)
		var normal: Vector3 = sample.normal
		var basis := Basis(Quaternion(Vector3.UP, normal)).rotated(normal, _rng.randf() * TAU)
		Debris.launch_piece(_city, m.to_mesh(), Transform3D(basis, sample.point),
				_point, _radius, sample.material, sample.finish)


## Sample vertical load paths through the ground storey, excluding the door.
## Interrupting an already severed path never counts as more lost support.
func _unsupported(shell: MeshInstance3D) -> bool:
	var lost: Dictionary = shell.get_meta(&"lost_support", {})
	var hit: Vector3 = _lot.frame.affine_inverse() * _city.to_local(_point)
	var door_x: float = _lot.width * (-.31 if _lot.style % 2 == 0 else .31)
	var faces := Collision.planes(_point, _radius, true)
	var total := 0
	for side in 4:
		var facing := Basis(Vector3.UP, side * PI * .5)
		var span: float = _lot.width if side % 2 == 0 else _lot.depth
		var offset: float = _lot.depth if side % 2 == 0 else _lot.width
		var count := ceili(span / SUPPORT_SPACING)
		for i in count:
			var along := span * ((i + .5) / count - .5)
			if side == 0 and absf(along - door_x) < CityHouse.DOOR_HALF:
				continue
			total += 1
			var site: Vector3 = Vector3.FORWARD * _lot.depth * .5 + facing * Vector3(along,
					clampf(hit.y, .14, CityHouse.STOREY - .24), (offset - CityHouse.WALL) * .5)
			# A superficial chip in a facing stone cannot cut a load path.
			var relative: Vector3 = _city.global_transform * (_lot.frame * site) - _point
			if relative.length() > _radius:
				continue
			var severed := true
			for face in faces:
				if face.distance_to(relative) > -CityHouse.WALL * .5:
					severed = false
					break
			if severed:
				lost[Vector2i(side, i)] = true
	shell.set_meta(&"lost_support", lost)
	return lost.size() >= FAILURE * total


func _give_way(index: int) -> void:
	for node in _falling:
		for door in node.get_children():
			if door is CityDoorway:
				door.set_process(false)
		for body: CollisionObject3D in node.find_children("*", "CollisionObject3D", true, false):
			body.collision_layer = 0
			body.collision_mask = 0
		for lamp: OmniLight3D in node.find_children("*", "OmniLight3D", true, false):
			lamp.hide()
	_ruin(index)
	_roof(_falling[0])
	Flash.collapse(_city, _city.global_transform * _lot.frame,
			Vector3(_lot.width, _lot.floors * CityHouse.STOREY, _lot.depth), CityPaint.COLORS[&"limestone"])


## Accelerate downward and lean toward the failed wall, preserving every
## existing cut and the relative placement of doors, upper floors and roof.
func _fall(progress: float) -> void:
	var base: Vector3 = _lot.frame * Vector3(0, 0, -_lot.depth * .5)
	var axis := Vector3.UP.cross(_city.to_local(_point) - base).normalized()
	var tilt := Basis(axis, .098 * progress) if not axis.is_zero_approx() else Basis.IDENTITY
	var sink: float = (_lot.floors * CityHouse.STOREY + 5.0) * progress
	for node in _falling:
		node.transform = Transform3D(tilt, base - tilt * base - Vector3.UP * sink)


func _settled() -> void:
	for node in _falling:
		node.queue_free()


## The sloped roof colliders follow the generated hips, pitch and gables.
## Lift shingled pieces of sarking directly off those planes.
func _roof(shell: MeshInstance3D) -> void:
	var slopes: Array[CollisionShape3D] = []
	for body: StaticBody3D in shell.find_children("*", "StaticBody3D", false, false):
		for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
			if shape.shape is BoxShape3D and shape.position.y > _lot.floors * CityHouse.STOREY and shape.basis.y.y < 0.99:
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
		var pose := slope.global_transform.translated_local(Vector3(x, 0.055, z))
		Debris.drop_piece(_city, m.to_mesh(), pose, &"wood", _finish)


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
	# Darken the deck under the settling dust. Leave the swatch index in alpha intact so
	# the exposed grain and metal nails still catch the sun independently.
	var origin := _city.to_local(_point)
	origin.y = base.origin.y
	for i in m.vertices.size():
		var distance := m.vertices[i].distance_to(origin)
		var dust := smoothstep(0.35, _radius * 1.6, distance)
		var value := (0.52 + 0.28 * dust) * _rng.randf_range(0.79, 1.1)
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
	# The replacement deck must not bridge craters or seal an earlier breach.
	var rooms := _falling[1]
	if rooms.mesh:
		for volume: Transform3D in rooms.mesh.get_meta(&"blast_cuts", []):
			var reach := volume.basis.x.length()
			if absf(volume.origin.y - CityInterior.FLOOR) > reach + .45:
				continue
			var center := rooms.to_global(volume.origin)
			Cut.cut(ruin, center, reach)
			for child in ruin.get_children():
				if child is StaticBody3D:
					Collision.cut(child, center, reach)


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
			m.tri(Vector3.ZERO, prev, p, stone)
		prev = p
		last = q
	m.quad(prev, last, top, first, stone)
	m.tri(last, Vector3.UP * size.y, top, stone)
	m.tri(Vector3.ZERO, prev, first, stone)
