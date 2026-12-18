class_name CityMesh
extends RefCounted
## One indexed surface per spatial batch. Author faces counterclockwise around
## the outward normal, then reverse the indices for Godot's clockwise fronts.

var frame := Transform3D.IDENTITY
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var cards: CityMesh
var uv := PackedVector2Array()
var _walls := PackedVector3Array()
var solids: Array[Transform3D] = []
static var _swatches: Dictionary[StringName, Color] = {}


func _init() -> void:
	if _swatches.is_empty():
		for key in CityPaint.COLORS:
			var color: Color = CityPaint.COLORS[key]
			color.a = float(_swatches.size()) / 255.0
			_swatches[key] = color


func collider(center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	solids.append(frame * Transform3D(basis.scaled_local(size), center))


## Reuse the six wall panels as a low-cost occluder with a real doorway.
func occlude_wall(center: Vector3, size: Vector3) -> void:
	var origin := frame * center
	var x := frame.basis.x * size.x * 0.5
	var y := frame.basis.y * size.y * 0.5
	_walls.append(origin - x - y)
	_walls.append(origin - x + y)
	_walls.append(origin + x + y)
	_walls.append(origin + x - y)


func _install_walls(node: Node3D) -> void:
	var faces := PackedInt32Array()
	for i in range(0, _walls.size(), 4):
		faces.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))
	var walls := ArrayOccluder3D.new()
	walls.set_arrays(_walls, faces)
	var instance := OccluderInstance3D.new()
	instance.occluder = walls
	node.add_child(instance)


func tri(a: Vector3, b: Vector3, c: Vector3, mat: StringName) -> void:
	_triangle(frame * a, frame * b, frame * c, _swatches[mat])


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, mat: StringName) -> void:
	_face(frame * a, frame * b, frame * c, frame * d, _swatches[mat])


## Alpha-tested plants share a second surface. Keep the opaque architecture
## on its own pass so only foliage pays the alpha test and wind cost.
func card(a: Vector3, b: Vector3, c: Vector3, d: Vector3, mat: StringName) -> void:
	if not cards:
		cards = CityMesh.new()
	var before := cards.vertices.size()
	cards._face(frame * a, frame * b, frame * c, frame * d, _swatches[mat])
	if before < cards.vertices.size():
		cards.uv.append(Vector2(0, 1))
		cards.uv.append(Vector2(1, 1))
		cards.uv.append(Vector2(1, 0))
		cards.uv.append(Vector2(0, 0))


func reverse_winding() -> void:
	for i in range(0, indices.size(), 3):
		var v := indices[i + 1]
		indices[i + 1] = indices[i + 2]
		indices[i + 2] = v
	for i in normals.size():
		normals[i] = -normals[i]
	if cards:
		cards.reverse_winding()


func _triangle(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n == Vector3.ZERO:
		return
	var start := vertices.size()
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	for i in 3:
		normals.append(n)
		colors.append(col)
	indices.append(start)
	indices.append(start + 2)
	indices.append(start + 1)


func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (c - a).cross(d - b).normalized()
	if n == Vector3.ZERO:
		return
	var start := vertices.size()
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	vertices.append(d)
	for i in 4:
		normals.append(n)
		colors.append(col)
	indices.append(start)
	indices.append(start + 2)
	indices.append(start + 1)
	indices.append(start)
	indices.append(start + 3)
	indices.append(start + 2)


func box(center: Vector3, size: Vector3, mat: StringName, basis := Basis.IDENTITY) -> void:
	var axes := frame.basis * basis
	var x := axes.x * size.x
	var y := axes.y * size.y
	var z := axes.z * size.z
	var a := frame * center - (x + y + z) * 0.5
	var b := a + x
	var c := b + y
	var d := a + y
	var col: Color = _swatches[mat]
	_face(d, c, b, a, col)
	_face(a + z, b + z, c + z, d + z, col)
	_face(a, a + z, d + z, d, col)
	_face(b + z, b, c, c + z, col)
	_face(d + z, c + z, c, d, col)
	_face(a, b, b + z, a + z, col)


static func _axes(direction: Vector3) -> Basis:
	var y := direction.normalized()
	var x := Vector3.UP.cross(y).normalized() if absf(y.y) < 0.9999 else Vector3.RIGHT
	var z := x.cross(y).normalized()
	return Basis(y.cross(z), y, z)


func beam(a: Vector3, b: Vector3, width: float, depth: float, mat: StringName) -> void:
	if a != b:
		box((a + b) * 0.5, Vector3(width, a.distance_to(b), depth), mat, _axes(b - a))


func cylinder(a: Vector3, b: Vector3, r0: float, r1: float, mat: StringName, sides := 10) -> void:
	if a == b:
		return
	var axes := frame.basis * _axes(b - a)
	var start := frame * a
	var end := frame * b
	var col: Color = _swatches[mat]
	var p := start + axes.x * r0
	var q := end + axes.x * r1
	for i in sides:
		var angle := TAU * (i + 1) / sides
		var unit := axes.x * cos(angle) + axes.z * sin(angle)
		var s := start + unit * r0
		var t := end + unit * r1
		if r0 == 0.0:
			_triangle(start, q, t, col)
		elif r1 == 0.0:
			_triangle(p, end, s, col)
		else:
			_face(p, q, t, s, col)
		if r0 > 0.0:
			_triangle(start, p, s, col)
		if r1 > 0.0:
			_triangle(end, t, q, col)
		p = s
		q = t


func ball(center: Vector3, radii: Vector3, mat: StringName, sides := 8, rings := 5) -> void:
	var col: Color = _swatches[mat]
	var row := PackedVector3Array()
	row.resize(sides)
	row.fill(frame * (center - Vector3.UP * radii.y))
	for j in range(1, rings + 1):
		var latitude := PI * (float(j) / rings - 0.5)
		var next := PackedVector3Array()
		var origin := frame * (center + Vector3.UP * radii.y * sin(latitude))
		for i in sides:
			var angle := TAU * i / sides
			var offset := Vector3(cos(angle) * radii.x, 0, sin(angle) * radii.z)
			next.append(origin + frame.basis * offset * cos(latitude))
		for i in sides:
			var k := (i + 1) % sides
			if j == 1:
				_triangle(row[i], next[i], next[k], col)
			elif j == rings:
				_triangle(row[i], origin, row[k], col)
			else:
				_face(row[i], next[i], next[k], row[k], col)
		row = next


func instantiate(parent: Node3D, label: String, material: Material, layer := 2) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	if not uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uv
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	node.mesh = surface
	node.material_override = material
	parent.add_child(node)
	if not _walls.is_empty():
		_install_walls(node)
	if cards:
		cards.instantiate(node, "Foliage", CityPaint.leaves())
	if solids.is_empty():
		return node
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	node.add_child(body)
	for solid in solids:
		var shape := BoxShape3D.new()
		shape.size = solid.basis.get_scale().abs()
		var collision := CollisionShape3D.new()
		collision.shape = shape
		# BoxShape3D is symmetric about X. Keep physics transforms right-handed.
		if solid.basis.determinant() < 0:
			solid.basis.x *= -1.0
		collision.transform = solid.orthonormalized()
		body.add_child(collision)
	return node
