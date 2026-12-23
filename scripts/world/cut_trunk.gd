class_name CutTrunk
extends RefCounted
## Replace the low trunk rings only. Retain the original branches, canopy,
## materials, wind weights, UV seam, root flare and trunk lean.

const BARK_FORMAT := Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
var crown: ArrayMesh
var _rings: Array
var _roots: Vector4i
var _stride: int
var _top: int
var _join := 3.6
var _radius: float
var _wood := StandardMaterial3D.new()


func _init(tree: Dictionary, split_height := 0.0) -> void:
	var source: ArrayMesh = tree.near
	_rings = source.surface_get_arrays(0)
	_radius = tree.trunk_radius
	_stride = tree.trunk_stride
	var vertices: PackedVector3Array = _rings[Mesh.ARRAY_VERTEX]
	_top = _stride
	while vertices[_top].y < maxf(2.45, split_height + .42):
		_top += _stride
	_join = maxf(_join, vertices[_top].y + .12)
	var arrays := _rings.duplicate()
	_roots = source.get_meta("root_span", Vector4i.ZERO)
	var start := 6 * (_stride - 1) * (_top / _stride)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if _roots != Vector4i.ZERO:
		# The log and ivy fall together. Keep the buttresses with the stump.
		arrays[Mesh.ARRAY_INDEX] = indices.slice(start, _roots.y) + indices.slice(_roots.w)
	else:
		arrays[Mesh.ARRAY_INDEX] = indices.slice(start)
	crown = ArrayMesh.new()
	crown.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, BARK_FORMAT)
	crown.surface_set_material(0, source.surface_get_material(0))
	crown.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(1))
	crown.surface_set_material(1, source.surface_get_material(1))
	_wood.vertex_color_use_as_albedo = true
	_wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wood.roughness = .89


func _sample(bark: TreeGenerator.SurfaceArrays, i: int, y: float) -> Vector3:
	var p: PackedVector3Array = _rings[Mesh.ARRAY_VERTEX]
	var a := i
	while a < _top - _stride and p[a + _stride].y < y:
		a += _stride
	var b := a + _stride
	var t := clampf(inverse_lerp(p[a].y, p[b].y, y), 0, 1)
	var point := p[a].lerp(p[b], t)
	var n: PackedVector3Array = _rings[Mesh.ARRAY_NORMAL]
	var tan: PackedFloat32Array = _rings[Mesh.ARRAY_TANGENT]
	var uv: PackedVector2Array = _rings[Mesh.ARRAY_TEX_UV]
	var color: PackedColorArray = _rings[Mesh.ARRAY_COLOR]
	bark.add_vertex(point, n[a].lerp(n[b], t).normalized(), Vector3(tan[4*a], tan[4*a+1], tan[4*a+2]),
		uv[a].lerp(uv[b], t), Vector2.ZERO, color[a].lerp(color[b], t))
	bark.custom0.append_array([uv[_stride-1].x, TAU * _radius / uv[_stride-1].x])
	return point


## The two lips share a jagged split plane until the last fibres part.
## Radius-dependent cuts open a V into the centre as successive bites land.
func section(height: float, cuts: Array, upper: bool) -> ArrayMesh:
	var side := 1.0 if upper else -1.0
	var bark := TreeGenerator.SurfaceArrays.new()
	var rim := PackedVector3Array()
	var center := Vector3.ZERO
	for i in _stride - 1:
		center += _sample(bark, i, height)
	center /= _stride - 1
	bark = TreeGenerator.SurfaceArrays.new()
	for row in 6:
		for i in _stride:
			var y := lerpf(height if upper else -.9, _join if upper else height, row / 5.0)
			if row == (0 if upper else 5):
				var probe := _sample(TreeGenerator.SurfaceArrays.new(), i, height)
				y += _split(probe - center, cuts, side)
				rim.append(_sample(bark, i, y))
			else:
				_sample(bark, i, y)
			if i > 0 and row > 0:
				var a := (row - 1) * _stride + i - 1
				bark.indices.append_array([a, a+_stride+1, a+1, a, a+_stride, a+_stride+1])
	if not upper and _roots != Vector4i.ZERO:
		var shift := bark.vertices.size() - _roots.x
		bark.vertices.append_array(_rings[Mesh.ARRAY_VERTEX].slice(_roots.x, _roots.z))
		bark.normals.append_array(_rings[Mesh.ARRAY_NORMAL].slice(_roots.x, _roots.z))
		bark.tangents.append_array(_rings[Mesh.ARRAY_TANGENT].slice(_roots.x * 4, _roots.z * 4))
		bark.uvs.append_array(_rings[Mesh.ARRAY_TEX_UV].slice(_roots.x, _roots.z))
		bark.uv2s.append_array(_rings[Mesh.ARRAY_TEX_UV2].slice(_roots.x, _roots.z))
		bark.colors.append_array(_rings[Mesh.ARRAY_COLOR].slice(_roots.x, _roots.z))
		bark.custom0.append_array(_rings[Mesh.ARRAY_CUSTOM0].slice(_roots.x * 2, _roots.z * 2))
		for i in range(_roots.y, _roots.w):
			bark.indices.append(_rings[Mesh.ARRAY_INDEX][i] + shift)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bark.to_mesh_arrays(), [], {}, BARK_FORMAT)
	mesh.surface_set_material(0, crown.surface_get_material(0))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(_wood)
	for i in _stride - 1:
		var a := center + Vector3.UP * _split(Vector3.ZERO, cuts, side)
		var b := a
		for j in range(1, 21):
			var c := center.lerp(rim[i], j * .05)
			var d := center.lerp(rim[i+1], j * .05)
			if j < 20:
				c.y = center.y + _split(c - center, cuts, side)
				d.y = center.y + _split(d - center, cuts, side)
			var color := Color("bd8249").lerp(Color("f0c482"), .47 + .33*sin(j*2.7 + .13*i))
			tool.set_color(color)
			for vertex in [a,c,d,a,d,b]:
				tool.set_normal(Vector3.DOWN * side)
				tool.add_vertex(vertex)
			a = c
			b = d
	tool.commit(mesh)
	return mesh


func _split(p: Vector3, cuts: Array, side: float) -> float:
	var flat := p.slide(Vector3.UP) / _radius
	var opening := 0.0
	for cut: Vector3 in cuts:
		var depth := cut.length()
		var bite := flat.dot(cut / depth) - .98 + depth * 1.71
		opening = maxf(opening, bite * minf(.14, _radius * .52))
	var tear := .013*sin(flat.x*34.0 + flat.z*13.0) + .008*cos(flat.z*47.0)
	return tear + side * opening
