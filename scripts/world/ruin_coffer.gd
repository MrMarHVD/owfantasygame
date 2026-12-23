extends RefCounted
## One shared surface for the oak strongbox and one for the hinged barrel lid.

const HINGE := Vector3(0, 0.49, -0.34)
const STRAPS := [-0.585, -0.338, 0.338, 0.585]
const PLANKS := [&"wood", &"walnut", &"wood", &"oak"]
static var _finish: ShaderMaterial
static var _meshes: Dictionary[String, Mesh] = {}


static func build(parent: Node3D) -> MeshInstance3D:
	if not _finish:
		_finish = CityPaint.material()
	_part(parent, "Coffer")
	var lid := _part(parent, "Lid")
	lid.position = HINGE
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	parent.add_child(body)
	var shape := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(1.29, 0.67, 0.69)
	shape.position.y = 0.32
	shape.shape = bounds
	body.add_child(shape)
	return lid


static func _part(parent: Node3D, label: String) -> MeshInstance3D:
	var node: MeshInstance3D
	if not _meshes.has(label):
		var m := CityMesh.new()
		if label == "Lid":
			m.frame.origin = -HINGE
			_lid(m)
		else:
			_base(m)
		node = m.instantiate(parent, label, _finish)
		_meshes[label] = node.mesh
	else:
		node = MeshInstance3D.new()
		node.name = label
		node.mesh = _meshes[label]
		node.material_override = _finish
		parent.add_child(node)
	node.visibility_range_end = 76.0
	return node


static func _base(m: CityMesh) -> void:
	m.box(Vector3(0, 0.065, 0), Vector3(1.25, 0.082, 0.654), &"walnut")
	m.box(Vector3(0, 0.11, 0), Vector3(1.19, 0.017, 0.598), &"navy")
	for side in [-1.0, 1.0]:
		for i in 4:
			var y := 0.135 + i * 0.095
			m.box(Vector3(0, y, 0.315 * side), Vector3(1.26, 0.092, 0.042), PLANKS[i])
			m.box(Vector3(0.607 * side, y, 0), Vector3(0.046, 0.092, 0.594), PLANKS[i])
		for y in [0.078, 0.462]:
			m.box(Vector3(0, y, side * 0.336), Vector3(1.285, 0.049, 0.022), &"iron")
			m.box(Vector3(0.634 * side, y, 0), Vector3(0.023, 0.049, 0.662), &"iron")
			m.box(Vector3(0, y, side * 0.348), Vector3(1.25, 0.009, 0.006), &"gold")
		for x in STRAPS:
			m.box(Vector3(x, 0.268, side * 0.345), Vector3(0.071, 0.435, 0.02), &"iron")
			for y in [0.083, 0.207, 0.333, 0.462]:
				var rivet := Vector3(x, y, side * 0.354)
				m.cylinder(rivet, rivet + Vector3.BACK * side * 0.011, 0.013, 0.009, &"gold", 7)
		# D-shaped iron grips and brass anchors on the end grain.
		for sign_z in [-1.0, 1.0]:
			var point := Vector3(side * 0.631, 0.319, sign_z * 0.111)
			m.cylinder(point, point + Vector3.RIGHT * side * 0.028, 0.047, 0.031, &"gold")
			m.cylinder(point + Vector3.RIGHT * side * 0.026, Vector3(side * 0.667, 0.213, sign_z * 0.09), 0.012, 0.014, &"iron")
			m.box(Vector3(side * 0.555, 0.003, sign_z * 0.268), Vector3(0.134, 0.118, 0.12), &"iron")
		m.cylinder(Vector3(side * 0.667, 0.213, -0.09), Vector3(side * 0.667, 0.213, 0.09), 0.016, 0.016, &"iron")
		m.cylinder(HINGE + Vector3.RIGHT * side * 0.245, HINGE + Vector3.RIGHT * side * 0.431, 0.026, 0.026, &"gold")
	_sun(m)


static func _sun(m: CityMesh) -> void:
	var center := Vector3(0, 0.279, 0.337)
	# The clasp echoes the shrine's concentric gilt dials.
	for i in 12:
		var radial := Vector3.UP.rotated(Vector3.BACK, TAU * i / 12)
		var tangent := radial.cross(Vector3.BACK)
		var tip := center + radial * (0.184 if i % 2 == 0 else 0.144)
		var edge := center + radial * 0.08
		m.tri(edge + tangent * 0.025, tip + Vector3.BACK * 0.004, edge - tangent * 0.025, &"gold")
	for ring in [[0.112, &"iron"], [0.093, &"gold"], [0.074, &"navy"], [0.043, &"gold"]]:
		m.cylinder(center, center + Vector3.BACK * 0.011, ring[0], ring[0] * 0.94, ring[1], 24)
		center.z += 0.011
	m.cylinder(center, center + Vector3.BACK * 0.012, 0.015, 0.014, &"shadow", 12)
	m.box(center + Vector3(0, -0.014, 0.006), Vector3(0.012, 0.028, 0.01), &"shadow")


static func _lid(m: CityMesh) -> void:
	const COUNT := 14
	var arc := PI / COUNT
	for i in COUNT:
		var angle := arc * (i + 0.5)
		var radial := Vector3(0, sin(angle), cos(angle))
		var basis := Basis(Vector3.RIGHT, -angle)
		var center := Vector3.UP * HINGE.y
		m.box(center + radial * 0.318, Vector3(1.255, 0.641 * tan(arc / 2), 0.038), PLANKS[i % 4], basis)
		for side in [-1, 1]:
			var end: Vector3 = center + Vector3.RIGHT * 0.632 * side
			var a := Vector3(0, sin(arc * i), cos(arc * i)) * 0.334
			var b := Vector3(0, sin(arc * (i + 1)), cos(arc * (i + 1))) * 0.334
			var inset: Vector3 = Vector3.RIGHT * -0.024 * side
			if side > 0:
				m.tri(end, end + b, end + a, &"walnut")
				m.tri(end + inset, end + a + inset, end + b + inset, &"wood")
			else:
				m.tri(end, end + a, end + b, &"walnut")
				m.tri(end + inset, end + b + inset, end + a + inset, &"wood")
			m.box(end + radial * 0.305, Vector3(0.011, 0.631 * tan(arc / 2), 0.019), &"gold", basis)
		for x in STRAPS:
			var at: Vector3 = center + radial * 0.345 + Vector3.RIGHT * x
			m.box(at, Vector3(0.071, 0.714 * tan(arc / 2), 0.022), &"iron", basis)
			m.box(at + radial * 0.012, Vector3(0.01, 0.709 * tan(arc / 2), 0.005), &"gold", basis)
			if i % 3 == 0:
				m.cylinder(at + radial * 0.012, at + radial * 0.024, 0.013, 0.009, &"gold", 7)
