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
var stock := PackedVector2Array()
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


## All faces of a board share a cut from the timber scan. Pack a direction
## and cut number in UV2, leaving UV free for banners and leaf cards.
func finish_stock(first: int, center: Vector3, size: Vector3, mat: StringName, basis := Basis.IDENTITY) -> void:
	if mat not in [&"cedar", &"wood", &"oak", &"walnut", &"blue"]:
		return
	var axis := frame.basis * basis[size.max_axis_index()]
	if axis.y < 0:
		axis = -axis
	axis /= absf(axis.x) + absf(axis.y) + absf(axis.z)
	var cut := 1 + (hash(frame * center) & 255)
	var data := Vector2(axis.x + 4 * cut, axis.z)
	stock.resize(vertices.size())
	for i in range(first, vertices.size()):
		stock[i] = data


func box(center: Vector3, size: Vector3, mat: StringName, basis := Basis.IDENTITY,
		back_finish: StringName = &"") -> void:
	var first := vertices.size()
	var axes := frame.basis * basis
	var x := axes.x * size.x
	var y := axes.y * size.y
	var z := axes.z * size.z
	var a := frame * center - (x + y + z) * 0.5
	var b := a + x
	var c := b + y
	var d := a + y
	var col: Color = _swatches[mat]
	_face(d, c, b, a, col if back_finish == &"" else _swatches[back_finish])
	_face(a + z, b + z, c + z, d + z, col)
	_face(a, a + z, d + z, d, col)
	_face(b + z, b, c, c + z, col)
	_face(d + z, c + z, c, d, col)
	_face(a, b, b + z, a + z, col)
	finish_stock(first, center, size, mat, basis)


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
	var first := vertices.size()
	var rotation := _axes(b - a)
	var axes := frame.basis * rotation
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
	finish_stock(first, (a + b) * .5, Vector3.UP, mat, rotation)


## Revolve a radius/height section from the foot up, then back down the inside.
## A zero radius closes an end. A band overrides the finish of one segment.
func lathe(base: Vector3, profile: Array[Vector2], mat: StringName, sides := 16, bands := {}) -> void:
	var first := vertices.size()
	var directions := PackedVector3Array()
	for i in sides:
		var a := TAU * i / sides
		directions.append(Vector3(cos(a), 0, sin(a)))
	# Mirrored interiors reverse the entire mesh after furnishing.
	var transform := frame.basis.inverse().transposed() * signf(frame.basis.determinant())
	var lower := -1
	var previous: StringName
	for j in profile.size() - 1:
		var finish: StringName = bands.get(j, mat)
		var slope := profile[j].direction_to(profile[j + 1])
		var start := slope
		var end := slope
		if j > 0:
			var before := profile[j - 1].direction_to(profile[j])
			if before.dot(slope) > .18:
				start = (before + slope).normalized()
			else:
				lower = -1
		if j + 2 < profile.size():
			var after := profile[j + 1].direction_to(profile[j + 2])
			if slope.dot(after) > .18:
				end = (slope + after).normalized()
		var color := _swatches[finish]
		if lower < 0 or previous != finish:
			lower = _ring(base, profile[j], start, directions, transform, color)
		var upper := _ring(base, profile[j + 1], end, directions, transform, color)
		join_rings(lower, upper, sides, profile[j].x == 0, profile[j + 1].x == 0)
		lower = upper
		previous = finish
	finish_stock(first, base, Vector3.UP, mat)


func _ring(base: Vector3, p: Vector2, tangent: Vector2, directions: PackedVector3Array,
		transform: Basis, color: Color) -> int:
	var first := vertices.size()
	if p.x == 0.0:
		vertices.append(frame * (base + Vector3.UP * p.y))
		normals.append((transform * Vector3.DOWN * signf(tangent.x)).normalized())
		colors.append(color)
	else:
		for radial in directions:
			vertices.append(frame * (base + radial * p.x + Vector3.UP * p.y))
			normals.append((transform * (radial * tangent.y - Vector3.UP * tangent.x)).normalized())
			colors.append(color)
	return first


func join_rings(lower: int, upper: int, sides: int, start_cap := false, end_cap := false) -> void:
	for i in sides:
		var k := (i + 1) % sides
		if not start_cap:
			indices.append(lower + i)
			indices.append(lower + k)
			indices.append(upper if end_cap else upper + i)
		if not end_cap:
			indices.append(lower if start_cap else lower + k)
			indices.append(upper + k)
			indices.append(upper + i)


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


func to_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	if not uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uv
	if not stock.is_empty():
		stock.resize(vertices.size())
		arrays[Mesh.ARRAY_TEX_UV2] = stock
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return surface


func instantiate(parent: Node3D, label: String, material: Material, layer := 2) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = to_mesh()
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
