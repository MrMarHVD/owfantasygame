extends RefCounted
## A continuous grid. The survey area gets half-metre samples and the river
## retains two vertices exactly on the waterline even in the distant pass.

const SCANS := preload("res://assets/shaders/terrain_material.tres")
const Contact := preload("res://scripts/world/alpine/contact.gd")
const SHADER := preload("res://scripts/world/alpine/ground.gdshader")


func build(parent: Node3D, land: RefCounted) -> void:
	var rows := PackedFloat32Array()
	_span(rows, -500, -150, 175)
	_span(rows, -150, 100, 500)
	_span(rows, 100, 240, 70)
	rows.append(240)
	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	var channel := PackedVector2Array()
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
			colors.append(Color(land.tree_cover(x, z), 0.5, 0))
			channel.append(Vector2(absf(x - mid) - bank, 0))

	var shadow := PackedFloat32Array()
	shadow.resize(rows.size())
	# Sweep east along the light vector, starting beyond the dynamic cascades.
	for i in cols:
		for j in rows.size():
			var k := j * cols + i
			var p := positions[k]
			var step := p.x - positions[maxi(k - 1, j * cols)].x
			var next := mini(rows.size() - 1, j + 1)
			var drift := minf(1.0, step * 0.4125 / maxf(0.1, rows[next] - p.z))
			shadow[j] = maxf(p.y, lerpf(shadow[j], shadow[next], drift) - step * 0.7)
			channel[k].y = smoothstep(1, 9, shadow[j] - p.y)
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in rows.size():
		for i in cols:
			var k := j * cols + i
			var east := positions[k + mini(cols - i - 1, 1)] - positions[k - mini(i, 1)]
			var south := positions[k + (cols if j + 1 < rows.size() else 0)] - positions[k - mini(j, 1) * cols]
			normals.append(south.cross(east).normalized())
			if i > 0 and j > 0 and i + 1 < cols and j + 1 < rows.size():
				var hollow := (positions[k - 1].y + positions[k + 1].y - 2.0 * positions[k].y) / east.x
				hollow += (positions[k - cols].y + positions[k + cols].y - 2.0 * positions[k].y) / south.z
				colors[k].g = clampf(0.5 + hollow * .53, 0, 1)
				colors[k].b = clampf(hollow * .24, 0, .45)
			if i + 1 < cols and j + 1 < rows.size():
				indices.append_array([k, k + 1, k + cols, k + 1, k + cols + 1, k + cols])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = positions
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = channel
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for key in ["grass_albedo", "grass_normal", "rock_albedo", "rock_normal", "dirt_albedo", "dirt_normal",
			"grass_roughness", "rock_roughness", "dirt_roughness", "macro_noise"]:
		material.set_shader_parameter(key, SCANS.get_shader_parameter(key))
	material.set_shader_parameter("gravel", preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
	material.set_shader_parameter("gravel_normal", preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg"))
	material.set_shader_parameter("gravel_arm", preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg"))
	material.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	material.set_shader_parameter("contact_map", Contact.new().bake(land))
	material.set_shader_parameter("contact_region", Vector4(Contact.OFFSET.x, Contact.OFFSET.y, Contact.SIZE.x, Contact.SIZE.y))
	mesh.surface_set_material(0, material)
	var surface := MeshInstance3D.new()
	surface.mesh = mesh
	parent.add_child(surface)


func _span(values: PackedFloat32Array, start: float, end: float, count: int) -> void:
	for i in count:
		values.append(lerpf(start, end, float(i) / count))
