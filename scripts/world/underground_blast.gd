extends Node3D
## Cave shells and crypt paving are the boundary of the playable world.
## Excavate into solid rock behind them instead of punching through to the void.
## The same compact displacement field moves render vertices and physics faces.

const Debris := preload("res://scripts/world/blast_debris.gd")
const PITCH := 0.38
var _view: MeshInstance3D
var _wall: StaticBody3D
var _shapes: Array[CollisionShape3D] = []
var _original := PackedVector3Array()
var _pristine_normals := PackedVector3Array()
var _pristine_colors := PackedColorArray()
var _floor_height := NAN
var _original_faces := {}
var _bounds := {}


static func install(view: MeshInstance3D, bodies: Array = [], floor_height := NAN) -> void:
	var stone := new()
	stone.name = "Bedrock"
	stone._view = view
	stone._floor_height = floor_height
	view.add_to_group(&"blast_managed")
	view.add_to_group(&"blast_ground_mesh")
	if bodies.is_empty():
		bodies = view.get_children()
	view.add_child(stone)
	for body in bodies:
		if not body is StaticBody3D:
			continue
		body.add_to_group(&"blast_managed")
		if body.collision_layer == 1:
			stone.add_to_group(&"blast_terrain")
		else:
			stone._wall = body
			stone.add_to_group(&"blast_structure")
		for shape in body.get_children():
			if shape is CollisionShape3D:
				stone._shapes.append(shape)


func blast_material(_point: Vector3) -> StringName:
	return &"stone"


func excavate(point: Vector3, radius: float) -> bool:
	var at := to_local(point)
	if is_finite(_floor_height) and absf(_floor_height - at.y) > 0.7:
		return false
	return _indent(at, radius, Vector3.DOWN, 1)


func blast(point: Vector3, radius: float, normal: Vector3) -> bool:
	if not _view.get_aabb().grow(radius).has_point(to_local(point)):
		return false
	var contact := point
	if normal.is_zero_approx() or normal.y > 0.72:
		# Scripted explosions can lack a contact normal. Also catch walls
		# close enough to the edge of a ground blast to throw chips.
		var best := radius
		var space := get_world_3d().direct_space_state
		for axis: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3.UP]:
			var ray := PhysicsRayQueryParameters3D.create(point - axis * .08, point + axis * best, 2)
			var hit := space.intersect_ray(ray)
			if hit and hit.collider == _wall:
				contact = hit.position
				best = point.distance_to(hit.position)
				normal = hit.normal
		if best >= radius:
			return false
	var inward := -(global_basis.inverse() * normal).normalized()
	if not _indent(to_local(point), radius, inward, 2):
		return false
	Debris.erupt(self, contact, normal, radius, &"stone", Color("80786c"))
	return true


func _indent(at: Vector3, radius: float, inward: Vector3, layer: int) -> bool:
	if radius <= 0 or not _view.get_aabb().grow(radius).has_point(at):
		return false
	var affected: Array[CollisionShape3D] = []
	for shape in _shapes:
		var box := _view.get_aabb()
		if shape.shape is BoxShape3D:
			var size: Vector3 = shape.shape.size
			box = shape.transform * AABB(-size * .5, size)
		elif _bounds.has(shape):
			box = _bounds[shape]
		if not box.grow(radius).has_point(at):
			continue
		affected.append(shape)
	if affected.is_empty():
		return false

	var arrays := _view.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	if _original.is_empty():
		_original = vertices.duplicate()
		_pristine_normals = normals.duplicate()
		_pristine_colors = colors.duplicate()
	var reach := radius * radius
	var depth := minf(0.18 * radius, 0.56)
	var changed := false
	for i in vertices.size():
		var offset := _original[i] - at
		var d := offset.length_squared()
		if d >= reach:
			continue
		var falloff := 1.0 - d / reach
		var amount := depth * falloff * falloff
		# In a continuous shell, taper wall cuts into the floor without
		# pushing the shared lower rim sideways.
		if layer == 2 and is_finite(_floor_height):
			amount *= smoothstep(0.0, 1.0, _original[i].y - _floor_height)
		if (vertices[i] - _original[i]).length_squared() >= amount * amount:
			continue
		vertices[i] = _original[i] + inward * amount
		# Inverse-transpose of the local displacement preserves authored
		# creases, even on the duplicate vertices at bedding seams.
		var gradient := offset * (-4.0 * depth * falloff / reach)
		var n := _pristine_normals[i]
		normals[i] = (n - gradient * n.dot(inward) / (1.0 + gradient.dot(inward))).normalized()
		var c := _pristine_colors[i]
		var shade := 1.0 - 0.42 * falloff
		if _view.material_override == null or _view.name == &"CaveRock":
			c.r *= shade # Cave shader reserves green for calcite.
		else:
			c = Color(c.r * shade, c.g * shade, c.b * shade, c.a)
		colors[i] = c
		changed = true
	if not changed:
		return false
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, _view.mesh.surface_get_material(0))
	_view.mesh = result
	for shape in affected:
		if layer == 2 and shape.get_parent().collision_layer == 1:
			continue
		_move_faces(shape, at, inward, reach, depth, layer)
	return true


func _move_faces(shape: CollisionShape3D, at: Vector3, inward: Vector3, reach: float, depth: float, layer: int) -> void:
	# Paving and stair collision starts as simple boxes. Only the struck
	# boxes need a grid. Cave meshes already use their visible triangles.
	if shape.shape is BoxShape3D:
		var box := BoxMesh.new()
		box.size = shape.shape.size
		_bounds[shape] = shape.transform * AABB(-box.size * .5, box.size)
		# Odd counts keep axial rays away from a shared grid edge.
		box.subdivide_width = floori(box.size.x / (2.0 * PITCH)) * 2
		box.subdivide_depth = floori(box.size.z / (2.0 * PITCH)) * 2
		box.subdivide_height = floori(box.size.y / (2.0 * PITCH)) * 2
		shape.shape = box.create_trimesh_shape()
	var faces: PackedVector3Array = shape.shape.get_faces()
	if not _original_faces.has(shape):
		_original_faces[shape] = faces.duplicate()
	var pristine: PackedVector3Array = _original_faces[shape]
	var center := shape.transform.affine_inverse() * at
	var axis := shape.basis.inverse() * inward
	for i in faces.size():
		var d := pristine[i].distance_squared_to(center)
		if d < reach:
			var falloff := 1.0 - d / reach
			var amount := depth * falloff * falloff
			if layer == 2 and is_finite(_floor_height):
				amount *= smoothstep(0.0, 1.0, pristine[i].y - _floor_height)
			if faces[i].distance_squared_to(pristine[i]) < amount * amount:
				faces[i] = pristine[i] + axis * amount
	shape.shape.set_faces(faces)
