extends RefCounted
## Subtract the same faceted volume used for physics from static triangle meshes.
## Keep original vertex streams and replace only the index runs that intersect
## the cut. Interpolated vertices keep the original swatches and timber UVs.
const Collision := preload("res://scripts/world/blast_collision.gd")
const LIMIT := 90
const CUSTOM_FORMAT := ((1 << (Mesh.ARRAY_FORMAT_CUSTOM_BITS * 4)) - 1) << Mesh.ARRAY_FORMAT_CUSTOM_BASE

var _planes: Array[Plane]
var _overlaps := PackedVector4Array()
var _cells := {}
var _seen := 0
var _rng := RandomNumberGenerator.new()
var _last := Plane(Vector3.UP, INF)
var _pose: Transform3D
var _inverse: Transform3D
var _point: Vector3
var _radius: float
var _positions: PackedVector3Array
var _verts: PackedVector3Array
var _normals: PackedVector3Array
var _uv: PackedVector2Array
var _uv2: PackedVector2Array
var _color: PackedColorArray
var _tangent: PackedFloat32Array
var _custom: Array
var _stride := PackedInt32Array()
var _tri: PackedInt32Array
var _samples: Array
var _edges: Array
var _surface: int
var _a: int
var _b: int
var _c: int


## Samples and fracture edges use world coordinates and preserve swatch colors
## so callers can attach material-specific debris and chipped edges.
static func cut(node: MeshInstance3D, point: Vector3, radius: float, samples: Array = [], edges: Array = []) -> bool:
	if not node.mesh or radius <= 0.0:
		return false
	var pose := node.global_transform
	var box := pose * node.mesh.get_aabb()
	if point.distance_squared_to(point.clamp(box.position, box.end)) > radius * radius * 1.1:
		return false
	if absf(pose.basis.determinant()) < 1e-12:
		return false
	var cutter := new()
	cutter._point = point
	cutter._radius = radius
	cutter._pose = pose.translated(-point)
	cutter._inverse = cutter._pose.affine_inverse()
	cutter._planes = Collision.planes(point, radius, true)
	cutter._samples = samples
	cutter._edges = edges
	cutter._seen = samples.size()
	cutter._rng.seed = hash(point)
	return cutter._replace(node)


func _replace(node: MeshInstance3D) -> bool:
	var source := node.mesh
	# Save bounding spheres in mesh space. A later blast may intersect the
	# exposed rim, but must never grow new strips back across an old hole.
	var cuts: Array = source.get_meta(&"blast_cuts", [])
	for prior: Transform3D in cuts:
		var local := _pose * prior
		var scale := local.basis.get_scale().abs()
		var reach := scale[scale.max_axis_index()] * 1.05 + .18
		if local.origin.length() < reach + _radius * 1.05:
			_overlaps.append(Vector4(local.origin.x, local.origin.y, local.origin.z, reach))
	var edited := {}
	var overrides: Array[Material] = []
	for i in source.get_surface_count():
		overrides.append(node.get_surface_override_material(i))
		if source is ArrayMesh and source.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := source.surface_get_arrays(i)
		if arrays[Mesh.ARRAY_BONES] != null or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			continue
		_surface = i
		if _carve(arrays):
			edited[i] = arrays
	if edited.is_empty():
		return false
	var result := ArrayMesh.new()
	cuts = cuts.duplicate()
	cuts.append(_inverse.scaled_local(Vector3.ONE * _radius))
	result.set_meta(&"blast_cuts", cuts)
	var keep: Array[Material] = []
	for i in source.get_surface_count():
		var data: Array = edited[i] if edited.has(i) else source.surface_get_arrays(i)
		if edited.has(i) and data[Mesh.ARRAY_INDEX].is_empty():
			continue
		var mode := Mesh.PRIMITIVE_TRIANGLES
		var flags := 0
		if source is ArrayMesh:
			mode = source.surface_get_primitive_type(i)
			flags = source.surface_get_format(i) & CUSTOM_FORMAT
		result.add_surface_from_arrays(mode, data, [], {}, flags)
		result.surface_set_material(keep.size(), source.surface_get_material(i))
		if source is ArrayMesh:
			result.surface_set_name(keep.size(), source.surface_get_name(i))
		keep.append(overrides[i])
	node.mesh = null if keep.is_empty() else result
	for i in keep.size():
		node.set_surface_override_material(i, keep[i])
	return true


func _carve(arrays: Array) -> bool:
	_verts = arrays[Mesh.ARRAY_VERTEX]
	_positions = _pose * _verts
	_normals = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	_color = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	_uv = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	_uv2 = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
	_tangent = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	_custom = arrays
	_stride.clear()
	for channel in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM3 + 1):
		if arrays[channel] != null:
			_stride.append(channel)
			_stride.append(arrays[channel].size() / _verts.size())
	var index: PackedInt32Array
	if arrays[Mesh.ARRAY_INDEX] == null:
		index.resize(_verts.size())
		for i in index.size():
			index[i] = i
	else:
		index = arrays[Mesh.ARRAY_INDEX]
	# A ball inside the convex fracture contains only deleted faces.
	# Its circumsphere rejects distant facets with one tangent-plane test.
	var inner := _radius * _radius * Collision.CORE * Collision.CORE
	var outer := _radius * 1.05
	_tri = PackedInt32Array()
	var start := 0
	for i in range(0, index.size(), 3):
		var p := _positions[index[i]]
		var q := _positions[index[i + 1]]
		var r := _positions[index[i + 2]]
		var d := p.length_squared()
		if d > outer * outer:
			var tangent := (d + outer * outer) * .5
			if p.dot(q) > tangent and p.dot(r) > tangent:
				continue
		_a = index[i]
		_b = index[i + 1]
		_c = index[i + 2]
		if d > inner or q.length_squared() > inner or r.length_squared() > inner:
			if _last.distance_to(p) >= -.00001 and _last.distance_to(q) >= -.00001 and _last.distance_to(r) >= -.00001:
				continue
			if not _clip(p, q, r):
				continue
		else:
			_sample((p + q + r) / 3.0)
		if i > start:
			_tri.append_array(index.slice(start, i))
		start = i + 3
	if start == 0:
		return false
	if start < index.size():
		_tri.append_array(index.slice(start))
	arrays[Mesh.ARRAY_INDEX] = _tri
	arrays[Mesh.ARRAY_VERTEX] = _verts
	if not _normals.is_empty(): arrays[Mesh.ARRAY_NORMAL] = _normals
	if not _color.is_empty(): arrays[Mesh.ARRAY_COLOR] = _color
	if not _uv.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = _uv
	if not _uv2.is_empty(): arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	if not _tangent.is_empty(): arrays[Mesh.ARRAY_TANGENT] = _tangent
	return true


## Reservoir sampling avoids taking all debris from the first few batches.
func _sample(center: Vector3) -> void:
	_seen += 1
	var slot := _samples.size() if _samples.size() < LIMIT else _rng.randi_range(0, _seen - 1)
	if slot >= LIMIT:
		return
	var outward := (_positions[_c] - _positions[_a]).cross(_positions[_b] - _positions[_a]).normalized()
	var tint := Color.WHITE if _color.is_empty() else _color[_a]
	var sample := {"point": center + _point, "normal": outward, "color": tint, "surface": _surface}
	if slot == _samples.size():
		_samples.append(sample)
	else:
		_samples[slot] = sample


## Fine architectural details cluster in a few cells. Skip planes that
## cannot intersect the local cell, rounded out to the longest allowed edge.
func _relevant(a: Vector3, b: Vector3, c: Vector3) -> Array[Plane]:
	var step := _radius * .25
	var key := Vector3i((a / step).round())
	var center := Vector3(key) * step
	var reach := .34 * _radius
	if b.distance_squared_to(center) > reach * reach or c.distance_squared_to(center) > reach * reach:
		return _planes
	if _cells.has(key):
		return _cells[key]
	var planes: Array[Plane] = []
	for face in _planes:
		if face.distance_to(center) >= -reach:
			planes.append(face)
	_cells[key] = planes
	return planes


## Peel off the outside of each half-space. Only emit the kept pieces if
## some material was actually removed, avoiding cracks on grazing misses.
func _clip(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var inside := PackedVector3Array([a, b, c])
	var kept: Array[PackedVector3Array] = []
	var planes := _relevant(a, b, c)
	for plane in planes:
		var x := plane.distance_to(a)
		var y := plane.distance_to(b)
		var z := plane.distance_to(c)
		if minf(x, minf(y, z)) >= -.00001:
			_last = plane
			return false
		if maxf(x, maxf(y, z)) <= 0.0:
			continue
		var outside := Geometry3D.clip_polygon(inside, -plane)
		inside = Geometry3D.clip_polygon(inside, plane)
		if inside.size() < 3:
			return false
		if outside.size() >= 3:
			kept.append(outside)
	_sample((inside[0] + inside[1] + inside[2]) / 3.0)
	if not kept.is_empty() and not _normals.is_empty():
		_rim(inside, planes, (c - a).cross(b - a).normalized())
	for poly in kept:
		var first := _vertex(poly[0])
		var last := _vertex(poly[1])
		for j in range(2, poly.size()):
			var next := _vertex(poly[j])
			_tri.append(first)
			_tri.append(last)
			_tri.append(next)
			last = next
	return true


## A broken edge reveals a dark return of the original material. Keep the
## return outside the collision volume, even for a grazing strike. Leave
## paper-thin cutouts and fine filigree unskirted.
func _rim(poly: PackedVector3Array, planes: Array[Plane], normal: Vector3) -> void:
	if normal.is_zero_approx() or (not _uv.is_empty() and _uv2.is_empty() and _tangent.is_empty()):
		return
	var a := poly[-1]
	for b in poly:
		var edge := b - a
		if edge.length_squared() > .012 and not _near_cut(a, b):
			for plane in planes:
				if absf(plane.distance_to(a)) > .00004 or absf(plane.distance_to(b)) > .00004:
					continue
				var deep := -normal
				deep += plane.normal * maxf(0, .04 - deep.dot(plane.normal))
				var face := deep.cross(edge).normalized()
				if face.dot(plane.normal) > 0.0:
					face = -face
				var n := (_pose.basis.transposed() * face).normalized()
				var depth := minf(_radius * .1, .18)
				var d0 := deep * depth * (.68 + .32 * sin(a.dot(Vector3(9, 21, 17))))
				var d1 := deep * depth * (.68 + .32 * sin(b.dot(Vector3(9, 21, 17))))
				var first := _vertex(a, n, Vector3.ZERO, .84)
				_edges.append({"a": a + _point, "b": b + _point, "color": _color[first] if not _color.is_empty() else Color.WHITE})
				_vertex(b, n, Vector3.ZERO, .84)
				_vertex(b, n, d1, .46)
				_vertex(a, n, d0, .46)
				var turn := 1 if deep.cross(edge).dot(face) > 0.0 else 3
				_tri.append_array(PackedInt32Array([first, first + turn, first + 2,
						first, first + 2, first + 4 - turn]))
				break
		a = b


func _near_cut(a: Vector3, b: Vector3) -> bool:
	for old in _overlaps:
		var center := Vector3(old.x, old.y, old.z)
		if Geometry3D.get_closest_point_to_segment(center, a, b).distance_squared_to(center) < old.w * old.w:
			return true
	return false


func _vertex(p: Vector3, normal := Vector3.ZERO, offset := Vector3.ZERO, shade := 1.0) -> int:
	if normal == Vector3.ZERO:
		if p == _positions[_a]: return _a
		if p == _positions[_b]: return _b
		if p == _positions[_c]: return _c
	var w := Geometry3D.get_triangle_barycentric_coords(p, _positions[_a], _positions[_b], _positions[_c])
	var i := _verts.size()
	_verts.append(_inverse * (p + offset))
	if normal != Vector3.ZERO:
		_normals.append(normal)
	elif not _normals.is_empty():
		_normals.append((_normals[_a] * w.x + _normals[_b] * w.y + _normals[_c] * w.z).normalized())
	if not _color.is_empty():
		# Blending differences preserves constant palette IDs exactly. Godot
		# truncates alpha on upload, so a tiny undershoot changes materials.
		var tint := _color[_a] + (_color[_b] - _color[_a]) * w.y + (_color[_c] - _color[_a]) * w.z
		_color.append(tint * Color(shade, shade, shade))
	if not _uv.is_empty():
		_uv.append(_uv[_a] * w.x + _uv[_b] * w.y + _uv[_c] * w.z)
	if not _uv2.is_empty():
		_uv2.append(_uv2[_a] + (_uv2[_b] - _uv2[_a]) * w.y + (_uv2[_c] - _uv2[_a]) * w.z)
	if not _tangent.is_empty():
		for k in 4:
			_tangent.append(_tangent[_a * 4 + k] * w.x + _tangent[_b * 4 + k] * w.y + _tangent[_c * 4 + k] * w.z)
	# Interpolate float channels. Byte-packed and half-float attributes
	# have to retain their complete bit pattern from the nearest corner.
	for slot in range(0, _stride.size(), 2):
		var channel := _stride[slot]
		var stride := _stride[slot + 1]
		if _custom[channel] is PackedFloat32Array:
			for k in stride:
				_custom[channel].append(_custom[channel][_a * stride + k] * w.x
						+ _custom[channel][_b * stride + k] * w.y + _custom[channel][_c * stride + k] * w.z)
		else:
			var nearest := _a if w.x >= maxf(w.y, w.z) else (_b if w.y >= w.z else _c)
			for k in stride:
				_custom[channel].append(_custom[channel][nearest * stride + k])
	return i
