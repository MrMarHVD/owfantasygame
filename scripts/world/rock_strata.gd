extends RefCounted
## Cut a thin stone along bedding planes, retaining the irregular footprint of
## the sculpt. Scattered flakes and the original flat stones share this batch.

const SIDES := 12
# Radius, height relative to the exposed crown, normal slope. A recessed
# seam separates the weathered lower bed from a freshly chipped cap.
const PROFILE := [
	Vector3(0.80, -0.52, -0.8), Vector3(1.00, 0.16, -0.15),
	Vector3(0.96, 0.41, 0.48), Vector3(0.82, 0.50, 0.13),
	Vector3(0.94, 0.59, -0.42), Vector3(0.90, 0.84, 0.35),
	Vector3(0.73, 0.96, 2.8),
]


static func build(source: Mesh) -> ArrayMesh:
	var rim := PackedVector2Array()
	rim.resize(SIDES)
	for p: Vector3 in source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var point := Vector2(p.x, p.z)
		var i := posmod(roundi(point.angle() * SIDES / TAU), SIDES)
		if point.length_squared() > rim[i].length_squared():
			rim[i] = point

	var h := source.get_aabb().end.y
	var vertices := PackedVector3Array([Vector3(0, -h * 0.53, 0), Vector3(0, h, 0)])
	var normals := PackedVector3Array([Vector3.DOWN, Vector3.UP])
	for row: Vector3 in PROFILE:
		for i in SIDES:
			var p := rim[i]
			var tangent := (rim[(i + 1) % SIDES] - rim[i - 1]).normalized()
			# Inclined fracture with an uneven lip, deepest on the lee side.
			var fault := 0.11 * sin(2.3 * i) - 0.27 * p.x + 0.14 * p.y
			var cut := row.x + (0.16 * sin(1.7 * i) if row.y == 0.50 else 0.0)
			vertices.append(Vector3(p.x * cut, (row.y + fault) * h, p.y * cut))
			normals.append(Vector3(tangent.y, row.z, -tangent.x).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = _indices([0, 1, 2, 3, 4, 5, 6], 1)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [],
			{0.024: _indices([0, 1, 5, 6], 1), 0.075: _indices([0, 1, 6], 2)})
	return mesh


static func _indices(rows: Array, stride: int) -> PackedInt32Array:
	var triangles := PackedInt32Array()
	for i in range(0, SIDES, stride):
		var next := (i + stride) % SIDES
		var a := 2 + i
		var b := 2 + next
		triangles.append_array([0, b, a])
		for j in range(1, rows.size()):
			var c: int = 2 + rows[j] * SIDES + i
			var d: int = 2 + rows[j] * SIDES + next
			triangles.append_array([a, b, c, c, b, d])
			a = c
			b = d
		triangles.append_array([1, a, b])
	return triangles
