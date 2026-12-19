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
	var mesh := _mesh(land, rows, Rect2i(land.HOME), 0)
	var material := soil()
	material.set_shader_parameter("contact_map", Contact.new().bake(land))
	material.set_shader_parameter("contact_region", Vector4(Contact.OFFSET.x, Contact.OFFSET.y, Contact.SIZE.x, Contact.SIZE.y))
	mesh.surface_set_material(0, material)
	var surface := MeshInstance3D.new()
	surface.mesh = mesh
	parent.add_child(surface)


static func soil() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for key in ["grass_albedo", "grass_normal", "rock_albedo", "rock_normal", "dirt_albedo", "dirt_normal",
			"grass_roughness", "rock_roughness", "dirt_roughness", "macro_noise"]:
		material.set_shader_parameter(key, SCANS.get_shader_parameter(key))
	material.set_shader_parameter("gravel", preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
	material.set_shader_parameter("gravel_normal", preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg"))
	material.set_shader_parameter("gravel_arm", preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg"))
	material.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	material.set_shader_parameter("contact_region", Vector4(0, 0, 1, 1))
	return material


## The dense mesh is also the walking surface. Coarser rings use the same
## river cross-section with fewer samples between the two bank vertices.
func tile(land: RefCounted, area: Rect2i, step: int) -> ArrayMesh:
	var rows := PackedFloat32Array()
	var pitch := float(step)
	if step == 1 and ((area.position.x + 60) % land.DIVIDE == 0 or (area.position.y < 100 and area.end.y > -150)):
		pitch = .5
	_span(rows, area.position.y, area.end.y, roundi(area.size.y / pitch))
	rows.append(area.end.y)
	return _mesh(land, rows, area, step)


func _mesh(land: RefCounted, rows: PackedFloat32Array, area: Rect2i, step: int) -> ArrayMesh:
	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	var channel := PackedVector2Array()
	var climate := PackedVector2Array()
	var cols := 0
	var lane: int = land.basin(area.get_center().x)
	var axis: int = lane * land.DIVIDE
	for z in rows:
		var mid: float = land.river_x(z, lane)
		var bank: float = land.width(z, lane)
		var xs := PackedFloat32Array()
		if area.has_point(Vector2i(axis, area.position.y)):
			if step == 0:
				_span(xs, -420, -60, 180)
			var flank := 130 if step <= 1 else maxi(5, 60 / step)
			var bed := 36 if step <= 1 else 6
			_span(xs, axis - 60, mid - bank, flank)
			_span(xs, mid - bank, mid + bank, bed)
			_span(xs, mid + bank, axis + 60, flank)
			if step == 0:
				_span(xs, 60, 420, 180)
		else:
			_span(xs, area.position.x, area.end.x, area.size.x / step)
		xs.append(area.end.x)
		cols = xs.size()
		for x in xs:
			var h: float = land.height(x, z)
			# At home the outer slopes have two-metre edges. Interpolate
			# the extra walking samples onto their original triangles.
			if step == 1:
				if absf(x) == 420 and z > -500 and z < 240 and (z < -150 or z > 100):
					var low := floorf(z * .5) * 2
					h = lerpf(land.height(x, low), land.height(x, low + 2), (z - low) * .5)
				elif (x == area.position.x or x == area.end.x) and (z < -150 or z > 100) and z != floorf(z):
					# The riparian grid uses half-metre rows beside one-metre hills.
					h = .5 * (land.height(x, floorf(z)) + land.height(x, ceilf(z)))
				if (z == -500 or z == 240) and absf(x) < 420 and absf(x) > 60 and int(x) % 2:
					h = .5 * (land.height(x - 1, z) + land.height(x + 1, z))
			positions.append(Vector3(x, h, z))
			colors.append(Color(land.tree_cover(x, z), 0.5, 0))
			channel.append(Vector2(absf(x - mid) - bank, 0))
			climate.append(Vector2(land.datum(z), 0))

	var shadow := PackedFloat32Array()
	shadow.resize(rows.size())
	for j in rows.size():
		shadow[j] = positions[j * cols].y
	# Sweep east along the light vector, starting beyond the dynamic cascades.
	for i in cols:
		for j in rows.size():
			var k := j * cols + i
			var p := positions[k]
			var spacing := p.x - positions[maxi(k - 1, j * cols)].x
			var next := mini(rows.size() - 1, j + 1)
			var drift := minf(1.0, spacing * 0.4125 / maxf(0.1, rows[next] - p.z))
			shadow[j] = maxf(p.y, lerpf(shadow[j], shadow[next], drift) - spacing * 0.7)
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
	# Only distant, non-physical meshes need skirts. Hide the gap between
	# adjacent levels until their higher resolution replacements arrive.
	if step > 1:
		var rim := PackedInt32Array()
		for i in cols - 1:
			rim.append(i)
		for j in rows.size() - 1:
			rim.append(j * cols + cols - 1)
		for i in cols - 1:
			rim.append(positions.size() - 1 - i)
		for j in rows.size() - 1:
			rim.append((rows.size() - 1 - j) * cols)
		var first := positions.size()
		for i in rim.size():
			var a := rim[i]
			var next := (i + 1) % rim.size()
			positions.append(positions[a] - Vector3.UP * (step * 3.5))
			normals.append(normals[a])
			colors.append(colors[a])
			channel.append(channel[a])
			climate.append(climate[a])
			indices.append_array([a, first + i, rim[next], rim[next], first + i, first + next])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = positions
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = channel
	data[Mesh.ARRAY_TEX_UV2] = climate
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


func _span(values: PackedFloat32Array, start: float, end: float, count: int) -> void:
	for i in count:
		values.append(lerpf(start, end, float(i) / count))
