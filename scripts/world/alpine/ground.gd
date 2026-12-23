extends RefCounted
## A continuous grid. The survey area gets half-metre samples and the river
## retains two vertices exactly on the waterline even in the distant pass.

const SCANS := preload("res://assets/shaders/terrain_material.tres")
const Contact := preload("res://scripts/world/alpine/contact.gd")
const SHADER := preload("res://scripts/world/alpine/ground.gdshader")
const PATCH_CELLS := 96
const MAX_ERROR := .065
const MIN_SAVING := .10

# Held only by the generator until the scene finishes its initial build.
var _home := PackedVector3Array()
var _columns := 0
var home_material: ShaderMaterial


func build(parent: Node3D, land: RefCounted) -> void:
	var rows := PackedFloat32Array()
	_span(rows, -500, -150, 175)
	_span(rows, -150, 100, 500)
	_span(rows, 100, 240, 70)
	rows.append(240)
	var grid := _grid(land, rows, Rect2i(land.HOME), 0)
	_home = grid[Mesh.ARRAY_VERTEX]
	_columns = _home.size() / rows.size()
	var material := soil()
	home_material = material
	material.set_shader_parameter("contact_map", Contact.new().bake(land))
	material.set_shader_parameter("contact_region", Vector4(Contact.OFFSET.x, Contact.OFFSET.y, Contact.SIZE.x, Contact.SIZE.y))
	# Finish the lighting sweep and smooth normals across the entire grid
	# first. Neighbouring patches share identical samples along every edge.
	var indices: Dictionary[Vector2i, PackedInt32Array] = {}
	for z in range(0, rows.size() - 1, PATCH_CELLS):
		for x in range(0, _columns - 1, PATCH_CELLS):
			var size := Vector2i(mini(PATCH_CELLS + 1, _columns - x), mini(PATCH_CELLS + 1, rows.size() - z))
			if not indices.has(size):
				indices[size] = _patch_indices(size)
			var data := []
			data.resize(Mesh.ARRAY_MAX)
			data[Mesh.ARRAY_INDEX] = indices[size]
			for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
				var start := z * _columns + x
				var samples: Variant = grid[attr].slice(start, start + size.x)
				for row in range(1, size.y):
					start += _columns
					samples.append_array(grid[attr].slice(start, start + size.x))
				data[attr] = samples
			var surface := MeshInstance3D.new()
			var far := _distant(size, data)
			var lods := {}
			if far.size() < indices[size].size() * (1.0 - MIN_SAVING):
				lods[MAX_ERROR] = far
			surface.mesh = _mesh(data, lods)
			surface.mesh.surface_set_material(0, material)
			parent.add_child(surface)


static func _patch_indices(size: Vector2i) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for z in size.y - 1:
		for x in size.x - 1:
			var k := z * size.x + x
			indices.append_array([k, k + 1, k + size.x, k + 1, k + size.x + 1, k + size.x])
	return indices


## Retain sharp ridges, bends and the waterline. A 2x2 group can reuse
## just its corners when all five omitted samples follow the two faces.
static func _distant(size: Vector2i, data: Array) -> PackedInt32Array:
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var bank: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var w := size.x
	var full := PackedByteArray()
	full.resize(points.size())
	var shifts := [0, -w, w, -1, 1]
	var candidates := 0
	for z in range(1, size.y - 1, 2):
		for x in range(1, w - 1, 2):
			var mid := z * w + x
			if absf(bank[mid].x) < 4.0:
				full[mid] = 1
				continue
			for shift: int in shifts:
				var j := mid + shift
				var offset := w - 1 if shift == 0 else (w if absi(shift) == 1 else 1)
				var p := (points[j - offset] + points[j + offset]) * .5
				var n := (normals[j - offset] + normals[j + offset]) * .5
				if points[j].distance_squared_to(p) > MAX_ERROR * MAX_ERROR \
						or normals[j].distance_squared_to(n) > .0144:
					full[mid] = 1
					break
			candidates += 1 - full[mid]
	# A 2x2 group saves at most six triangles. On craggy slopes we
	# can rule out an extra index buffer before writing any indices.
	var original: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	if candidates * 6 * 3 <= original.size() * MIN_SAVING:
		return original
	var indices := PackedInt32Array()
	for z in range(0, size.y - 1, 2):
		for x in range(0, w - 1, 2):
			var k := z * w + x
			var mid := k + w + 1
			if z + 2 >= size.y or x + 2 >= w or full[mid]:
				for row in range(z, mini(z + 2, size.y - 1)):
					for col in range(x, mini(x + 2, w - 1)):
						var a := row * w + col
						indices.append_array([a, a + 1, a + w, a + 1, a + 1 + w, a + w])
				continue
			_half(indices, k, 1, w, z == 0 or full[mid - 2 * w], x == 0 or full[mid - 2])
			_half(indices, k + 2 * w + 2, -1, -w,
					z + 4 >= size.y or full[mid + 2 * w], x + 4 >= w or full[mid + 2])
	return indices


## Stitch to an unsimplified neighbour or patch edge without T-junctions.
static func _half(out: PackedInt32Array, a: int, u: int, v: int, split_u: bool, split_v: bool) -> void:
	var b := a + 2 * u
	var c := a + 2 * v
	if split_u and split_v:
		out.append_array([a, a + u, a + v, a + u, b, a + v, a + v, b, c])
	elif split_u:
		out.append_array([a, a + u, c, a + u, b, c])
	elif split_v:
		out.append_array([a, b, a + v, a + v, b, c])
	else:
		out.append_array([a, b, c])


## Keep one continuous collider with the original face order. The render
## boundaries must never introduce edges into the walking surface.
func walking_surface() -> ConcavePolygonShape3D:
	var rows := _home.size() / _columns
	# Match the 0.1 mm welding grid used by Godot's create_trimesh_shape().
	var points := _home.duplicate()
	for index in points.size():
		points[index] = points[index].snapped(Vector3.ONE * 0.0001)
	var faces := PackedVector3Array()
	faces.resize((rows - 1) * (_columns - 1) * 6)
	var i := 0
	for z in rows - 1:
		for x in _columns - 1:
			var k := z * _columns + x
			faces[i] = points[k]
			faces[i + 1] = points[k + 1]
			faces[i + 2] = points[k + _columns]
			faces[i + 3] = points[k + 1]
			faces[i + 4] = points[k + _columns + 1]
			faces[i + 5] = points[k + _columns]
			i += 6
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape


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
	return _mesh(_grid(land, rows, area, step))


func _grid(land: RefCounted, rows: PackedFloat32Array, area: Rect2i, step: int) -> Array:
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
			if step > 0 and i + 1 < cols and j + 1 < rows.size():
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
	return data


static func _mesh(data: Array, lods := {}) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], lods)
	return mesh


func _span(values: PackedFloat32Array, start: float, end: float, count: int) -> void:
	for i in count:
		values.append(lerpf(start, end, float(i) / count))
