extends RefCounted
## A shared, faceted world-space blast volume for rendering and static collision.
## Bisecting the edges of the icosahedron gives 42 evenly distributed normals.

## Keep the entire irregular hull close to the nominal blast sphere. Both
## mesh and collision can fast-path triangles inside the inscribed sphere.
const CORE := .86
static var _directions := PackedVector3Array()


static func planes(point: Vector3, radius: float, relative := false) -> Array[Plane]:
	if _directions.is_empty():
		var phi := (1.0 + sqrt(5.0)) * .5
		for a: float in [-1.0, 1.0]:
			for b: float in [-phi, phi]:
				_directions.append(Vector3(0, a, b).normalized())
				_directions.append(Vector3(a, b, 0).normalized())
				_directions.append(Vector3(b, 0, a).normalized())
		for i in 12:
			for j in i:
				var p := _directions[i]
				var q := _directions[j]
				if p.dot(q) > .4:
					_directions.append((p + q).normalized())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(point)
	var faces: Array[Plane] = []
	var origin := Vector3.ZERO if relative else point
	for direction in _directions:
		faces.append(Plane(direction, direction.dot(origin) + radius * rng.randf_range(CORE, .949)))
	return faces


## Rim polygons in the same order as planes(), clockwise as seen from inside
## the crater. Intersect near the origin so distant sites keep their precision.
static func cavity(point: Vector3, radius: float, relative := false) -> Array[PackedVector3Array]:
	var faces := planes(point, radius, true)
	var corners := Geometry3D.compute_convex_mesh_points(faces)
	var polygons: Array[PackedVector3Array] = []
	for face in faces:
		var ring: Array[Vector3] = []
		for corner in corners:
			if absf(face.distance_to(corner)) < .0002:
				ring.append(corner)
		var center := face.get_center()
		var x := face.normal.cross(Vector3.RIGHT if absf(face.normal.x) < .8 else Vector3.UP)
		var y := face.normal.cross(x)
		ring.sort_custom(func(a: Vector3, b: Vector3) -> bool:
			return atan2(y.dot(a - center), x.dot(a - center)) < atan2(y.dot(b - center), x.dot(b - center)))
		if not relative:
			for i in ring.size():
				ring[i] += point
		polygons.append(PackedVector3Array(ring))
	return polygons


## Shape resources are often shared by the two sides of an arena or many
## instances of a prop. Replace only the affected owner's resource. Keep
## the node itself because doors and other moving fixtures hold references.
static func cut(body: StaticBody3D, point: Vector3, radius: float) -> bool:
	if radius <= 0.0:
		return false
	var blast := planes(point, radius, true)
	var rings: Array[PackedVector3Array] = []
	var changed := false
	for child in body.get_children():
		var part := child as CollisionShape3D
		if not part or not part.shape:
			continue
		var shape := part.shape
		# Transform blast-relative positions directly into the collider's
		# frame. Rounding world corners first can reopen a cut far from spawn.
		var inverse := part.global_transform.translated(-point).affine_inverse()
		var center := inverse.origin
		var margin := inverse.basis.transposed()
		var extent := Vector3(margin.x.length(), margin.y.length(), margin.z.length()) * radius * 1.04
		var solid := not shape is ConcavePolygonShape3D
		if solid:
			var bounds := _bounds(shape)
			if not bounds.has_volume() or not bounds.intersects(AABB(center - extent, extent * 2)):
				continue
			if _enclosed(part.global_transform * bounds, point, radius):
				part.disabled = true
				part.shape = null
				changed = true
				continue
		var source := _faces(shape)
		var local: Array[Plane] = []
		for face in blast:
			local.append(inverse * face)
		var result := PackedVector3Array()
		var clipped := _trim(source, local, center - extent, center + extent, result)
		var hull: Array[Plane] = []
		var holes: Array = []
		if solid:
			hull = _hull(shape, source)
		elif shape.has_meta(&"blast_hull"):
			hull = shape.get_meta(&"blast_hull")
			holes = shape.get_meta(&"blast_holes").duplicate()
		if not hull.is_empty() and (clipped or solid):
			if rings.is_empty():
				rings = cavity(point, radius, true)
			var inner := PackedVector3Array()
			_cap(inner, inverse, rings, hull, holes)
			if not inner.is_empty():
				if not clipped:
					result = source.duplicate()
				result.append_array(inner)
				clipped = true
		if not clipped:
			continue
		changed = true
		if result.is_empty():
			part.disabled = true
			part.shape = null
			continue
		var broken := ConcavePolygonShape3D.new()
		broken.backface_collision = solid or (shape as ConcavePolygonShape3D).backface_collision
		broken.set_faces(result)
		if not hull.is_empty():
			holes.append(local)
			broken.set_meta(&"blast_hull", hull)
			broken.set_meta(&"blast_holes", holes)
		part.shape = broken
	return changed


## Avoid generating debug geometry for every trunk or wall in a batch.
static func _bounds(shape: Shape3D) -> AABB:
	var size: Vector3
	if shape is BoxShape3D:
		size = shape.size
	elif shape is CylinderShape3D or shape is CapsuleShape3D:
		size = Vector3(shape.radius * 2, shape.height, shape.radius * 2)
	elif shape is SphereShape3D:
		size = Vector3.ONE * shape.radius * 2
	elif shape is ConvexPolygonShape3D:
		return shape.get_debug_mesh().get_aabb()
	else:
		# Heightfields belong to their own deformation providers.
		return AABB()
	return AABB(-size * .5, size)


static func _enclosed(bounds: AABB, center: Vector3, radius: float) -> bool:
	var edge := (center - bounds.get_center()).abs() + bounds.size * .5
	return edge.length_squared() < radius * radius * CORE * CORE


## Retain the original curved silhouette at game scale without using the
## thousands of wireframe samples in the engine's round debug primitives.
static func _faces(shape: Shape3D) -> PackedVector3Array:
	if shape is ConcavePolygonShape3D:
		return shape.get_faces()
	if shape is BoxShape3D:
		var box := BoxMesh.new()
		box.size = shape.size
		return box.get_faces()
	if shape is CylinderShape3D:
		var cylinder := CylinderMesh.new()
		cylinder.radial_segments = 16
		cylinder.rings = 0
		cylinder.top_radius = shape.radius
		cylinder.bottom_radius = shape.radius
		cylinder.height = shape.height
		return cylinder.get_faces()
	if shape is CapsuleShape3D:
		var capsule := CapsuleMesh.new()
		capsule.radial_segments = 12
		capsule.rings = 2
		capsule.radius = shape.radius
		capsule.height = shape.height
		return capsule.get_faces()
	if shape is SphereShape3D:
		var sphere := SphereMesh.new()
		sphere.radial_segments = 12
		sphere.rings = 7
		sphere.radius = shape.radius
		sphere.height = shape.radius * 2
		return sphere.get_faces()
	return shape.get_debug_mesh().get_faces()


static func _hull(shape: Shape3D, faces: PackedVector3Array) -> Array[Plane]:
	if shape is BoxShape3D:
		return Geometry3D.build_box_planes(shape.size * .5)
	var center := Vector3.ZERO
	for p in faces:
		center += p
	center /= faces.size()
	var hull: Array[Plane] = []
	for i in range(0, faces.size(), 3):
		var plane := Plane(faces[i], faces[i + 1], faces[i + 2])
		if plane.normal.is_zero_approx():
			continue
		if plane.is_point_over(center):
			plane = -plane
		if hull.is_empty() or not plane.is_equal_approx(hull.back()):
			hull.append(plane)
	return hull


## Preserve uninterrupted runs of unaffected faces in bulk. Bounds tests
## avoid polygon work on distant parts of a single large seating section.
static func _trim(source: PackedVector3Array, blast: Array[Plane], low: Vector3, high: Vector3,
		result: PackedVector3Array) -> bool:
	var first := 0
	for i in range(0, source.size(), 3):
		var a := source[i]
		var b := source[i + 1]
		var c := source[i + 2]
		var near := a.min(b).min(c)
		if near.x > high.x or near.y > high.y or near.z > high.z:
			continue
		var far := a.max(b).max(c)
		if far.x < low.x or far.y < low.y or far.z < low.z:
			continue
		var pieces := PackedVector3Array()
		if not _subtract(a, b, c, blast, pieces):
			continue
		if first < i:
			result.append_array(source.slice(first, i))
		result.append_array(pieces)
		first = i + 3
	if first == 0:
		return false
	if first < source.size():
		result.append_array(source.slice(first))
	return true


## Peel off the exterior of each half space. The final enclosed polygon is
## discarded, even when all three original vertices were outside the cut.
static func _subtract(a: Vector3, b: Vector3, c: Vector3, blast: Array[Plane],
		pieces: PackedVector3Array) -> bool:
	var crossing: Array[Plane] = []
	for face in blast:
		var da := face.distance_to(a)
		var db := face.distance_to(b)
		var dc := face.distance_to(c)
		if minf(da, minf(db, dc)) >= -.0001:
			return false
		if maxf(da, maxf(db, dc)) > 0:
			crossing.append(face)
	var polygon := PackedVector3Array([a, b, c])
	for face in crossing:
		var inside := PackedVector3Array()
		var outside := PackedVector3Array()
		var previous := polygon[polygon.size() - 1]
		var d := face.distance_to(previous)
		for p in polygon:
			var next := face.distance_to(p)
			if (d > 0.0) != (next > 0.0):
				var cut_point := previous.lerp(p, d / (d - next))
				inside.append(cut_point)
				outside.append(cut_point)
			if next > 0:
				outside.append(p)
			else:
				inside.append(p)
			d = next
			previous = p
		if inside.size() < 3:
			return false
		_fan(outside, pieces)
		polygon = inside
	return true


static func _fan(poly: PackedVector3Array, out: PackedVector3Array) -> void:
	for i in range(2, poly.size()):
		if (poly[i - 1] - poly[0]).cross(poly[i] - poly[0]).length_squared() > 1e-12:
			out.append(poly[0])
			out.append(poly[i - 1])
			out.append(poly[i])


## Close solids along the broken edge. Restrict new cavity walls to the
## original hull and subtract earlier holes so intersecting blasts join.
static func _cap(output: PackedVector3Array, inverse: Transform3D, rings: Array[PackedVector3Array],
		hull: Array[Plane], holes: Array) -> void:
	for ring in rings:
		var polygon := inverse * ring
		for plane in hull:
			polygon = Geometry3D.clip_polygon(polygon, plane)
			if polygon.size() < 3:
				break
		_fan(polygon, output)
	for old: Array[Plane] in holes:
		var keep := PackedVector3Array()
		for i in range(0, output.size(), 3):
			var parts := PackedVector3Array()
			if _subtract(output[i], output[i + 1], output[i + 2], old, parts):
				keep.append_array(parts)
			else:
				keep.append_array(output.slice(i, i + 3))
		output.clear()
		output.append_array(keep)
