extends RefCounted
## A continuous grid. The survey area gets half-metre samples and the river
## retains two vertices exactly on the waterline even in the distant pass.

const SCANS := preload("res://assets/shaders/terrain_material.tres")
const SHADER := preload("res://scripts/world/alpine/ground.gdshader")


func build(parent: Node3D, land: RefCounted) -> void:
	var rows := PackedFloat32Array()
	_span(rows, -500, -150, 175)
	_span(rows, -150, 100, 500)
	_span(rows, 100, 240, 70)
	rows.append(240)
	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	var cols := 0
	for z in rows:
		var mid: float = land.river_x(z)
		var bank: float = land.width(z)
		var xs := PackedFloat32Array()
		_span(xs, -420, -80, 100)
		_span(xs, -80, mid - bank, 150)
		_span(xs, mid - bank, mid + bank, 36)
		_span(xs, mid + bank, 80, 150)
		_span(xs, 80, 420, 100)
		xs.append(420)
		cols = xs.size()
		for x in xs:
			positions.append(Vector3(x, land.height(x, z), z))
			colors.append(Color(land.tree_cover(x, z), clampf((absf(x - mid) - bank + 3) / 8, 0, 1), 0))

	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in rows.size():
		for i in cols:
			var k := j * cols + i
			var east := positions[k + mini(cols - i - 1, 1)] - positions[k - mini(i, 1)]
			var south := positions[k + (cols if j + 1 < rows.size() else 0)] - positions[k - mini(j, 1) * cols]
			normals.append(south.cross(east).normalized())
			if i + 1 < cols and j + 1 < rows.size():
				indices.append_array([k, k + 1, k + cols, k + 1, k + cols + 1, k + cols])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = positions
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for key in ["grass_albedo", "grass_normal", "rock_albedo", "rock_normal", "dirt_albedo", "macro_noise"]:
		material.set_shader_parameter(key, SCANS.get_shader_parameter(key))
	material.set_shader_parameter("gravel", preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
	mesh.surface_set_material(0, material)
	var surface := MeshInstance3D.new()
	surface.mesh = mesh
	parent.add_child(surface)


func _span(values: PackedFloat32Array, start: float, end: float, count: int) -> void:
	for i in count:
		values.append(lerpf(start, end, float(i) / count))
