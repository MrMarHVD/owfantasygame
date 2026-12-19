extends RefCounted
## The escarpment breaks at two sets of joints. Large blocks follow the
## mapped faults. Thinner splinters peel off the exposed, downhill sides.

# Each survey mark gives the X, Z, crown elevation and half-width in metres.
# Working down the face in overlapping rows gives real undercuts and gaps
# through which one sees the more distant skyline.
const EAST := [
	# Summit and long, descending north spur
	Vector4(106, 97, 94, 10), Vector4(106, 111, 113, 11), Vector4(104, 118, 121, 6),
	Vector4(93, 123, 108, 11), Vector4(88, 139, 125, 10), Vector4(85, 146, 143, 7),
	Vector4(82, 154, 124, 6), Vector4(89, 160, 114, 8), Vector4(93, 179, 106, 12),
	Vector4(88, 190, 109, 6), Vector4(95, 201, 86, 11), Vector4(93, 216, 76, 8),
	# Two broken shelves, interrupted by the central ravine
	Vector4(74, 81, 63, 9), Vector4(79, 98, 82, 15), Vector4(78, 107, 90, 8),
	Vector4(73, 125, 78, 11), Vector4(69, 134, 111, 7), Vector4(72, 138, 115, 5),
	Vector4(69, 146, 94, 8), Vector4(67, 165, 90, 10), Vector4(73, 171, 109, 7),
	Vector4(71, 177, 102, 6), Vector4(67, 186, 76, 9), Vector4(69, 199, 59, 7),
	Vector4(54, 91, 57, 7), Vector4(55, 103, 72, 8), Vector4(59, 114, 80, 6),
	Vector4(56, 129, 70, 11), Vector4(54, 137, 69, 9), Vector4(56, 142, 76, 6),
	Vector4(53, 158, 68, 6), Vector4(58, 168, 70, 11), Vector4(55, 177, 74, 6),
	Vector4(57, 186, 62, 9), Vector4(55, 194, 52, 8), Vector4(53, 210, 46, 11),
	# Foot of cliff
	Vector4(45, 98, 43, 6), Vector4(41, 108, 42, 8), Vector4(44, 122, 36, 5),
	Vector4(43, 132, 49, 7), Vector4(42, 137, 56, 5), Vector4(41, 145, 31, 7),
	Vector4(44, 151, 39, 5), Vector4(43, 169, 50, 7), Vector4(45, 180, 46, 6),
	Vector4(46, 195, 42, 6),
	Vector4(32, 104, 21, 5), Vector4(34, 128, 31, 7), Vector4(31, 141, 28, 5),
	Vector4(32, 148, 25, 4), Vector4(34, 155, 33, 6), Vector4(38, 162, 39, 4),
	Vector4(36, 171, 32, 6), Vector4(39, 180, 28, 5), Vector4(38, 194, 24, 4)
]
# Horseshoe of harder, broad ledges left below the steepest couloirs.
const LEDGES := [
	Vector4(34, 97, 28, 9), Vector4(34, 119, 20, 8), Vector4(34, 132, 26, 6),
	Vector4(36, 139, 20, 13), Vector4(34, 140, 16, 7), Vector4(26, 142, 14, 5),
	Vector4(26, 151, 13, 9), Vector4(30, 150, 19, 6), Vector4(38, 154, 29, 8),
	Vector4(42, 163, 34, 14), Vector4(39, 171, 27, 8), Vector4(40, 184, 25, 12),
	Vector4(51, 145, 49, 10), Vector4(62, 152, 58, 16), Vector4(57, 173, 61, 9)
]
const NORTH := [
	Vector4(-93, -149, 113, 15), Vector4(-79, -157, 129, 10), Vector4(-66, -144, 133, 10),
	Vector4(-55, -135, 110, 14), Vector4(-39, -132, 94, 10), Vector4(-25, -119, 74, 14),
	Vector4(-19, -149, 85, 8), Vector4(-8, -158, 87, 13), Vector4(14, -171, 104, 17),
	Vector4(25, -165, 111, 8), Vector4(32, -151, 103, 7), Vector4(51, -144, 74, 15),
	Vector4(71, -147, 83, 10), Vector4(85, -128, 79, 13), Vector4(93, -139, 106, 10),
	Vector4(109, -145, 118, 11), Vector4(125, -149, 95, 9),
	Vector4(-68, -119, 83, 11), Vector4(-43, -103, 63, 14), Vector4(15, -123, 65, 11),
	Vector4(34, -115, 56, 7), Vector4(103, -109, 84, 14)
]
# Narrow pinnacles backlit across the saddle beyond the left shoulder.
const NEEDLES := [
	Vector4(94, 82, 116, 5.5), Vector4(94, 89, 133, 4.6), Vector4(90, 95, 144, 4.1),
	Vector4(91, 100, 139, 3.2), Vector4(92, 105, 129, 3.1), Vector4(86, 110, 132, 2.9)
]
const DIP := Vector2(.15, -.243)
const BED := 1.0 / .14

var _ledges := PackedVector3Array()
var _rng := RandomNumberGenerator.new()
var _stone := FastNoiseLite.new()
var _points := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _normals := PackedVector3Array()


func build(parent: Node3D, material: Material) -> void:
	_rng.seed = HighroadPlan.SEED ^ 0x6d62
	_stone.seed = 57806
	_stone.frequency = .18
	_stone.fractal_octaves = 2
	for marks: Array in [EAST, NORTH]:
		var near := is_same(marks, EAST)
		for i in marks.size():
			var mark: Vector4 = marks[i]
			var site := Vector2(mark.x, mark.y)
			var downhill := Vector2.LEFT if near else Vector2.DOWN
			var rake := _rng.randf_range(-.44, .52)
			var axis := downhill.rotated(rake)
			var depth := mark.w * _rng.randf_range(.70, 1.22)
			_tor(site, axis, mark.z, depth, mark.w, near)
			# Shear chips away from the joint face in progressively smaller blocks.
			for j in (3 if near else 1):
				var r := mark.w * _rng.randf_range(.22, .52)
				var foot := site + axis * depth * _rng.randf_range(.64, 1.14)
				foot += axis.orthogonal() * mark.w * _rng.randf_range(-1.0, 1.0)
				var top := mark.z - _rng.randf_range(.37, 2.3) * mark.w
				if top > HighroadTerrain.visual_height(foot.x, foot.y) + 3:
					_tor(foot, axis.rotated(_rng.randf_range(-.4, .4)), top, r, r * _rng.randf_range(.65, 1.7), near)
			if i % 8 == 7 or i + 1 == marks.size():
				_flush(parent, material)

	for mark: Vector4 in NEEDLES:
		_tor(Vector2(mark.x, mark.y), Vector2.LEFT.rotated(.45), mark.z, mark.w * 1.5, mark.w, true)
	for mark: Vector4 in LEDGES:
		var bearing := Vector2.LEFT.rotated(_rng.randf_range(-.37, .12))
		_tor(Vector2(mark.x, mark.y), bearing, mark.z, mark.w * .52, mark.w, true, true)
	_flush(parent, material)


## Carve the same dipping beds through adjacent masses. A recessed seam
## flanked by two projecting lips is readable even against the sky.
func _tor(site: Vector2, axis: Vector2, top: float, depth: float, span: float, near: bool, ledge := false) -> void:
	var base := HighroadTerrain.visual_height(site.x, site.y)
	var toe := site + axis * depth
	base = minf(base, HighroadTerrain.visual_height(toe.x, toe.y)) - 1.2 * depth - 2.0
	var height := top - base
	if height < 4.0:
		return
	var sides := clampi(roundi((depth + span) * (1.53 if near else .75)), 10, 32)
	var roughness := clampf(minf(depth, span) * .19, .46, 1.57)
	var tilt := _rng.randf_range(-.49, .49)
	var lean := Vector2(_rng.randf_range(-.36, .36), _rng.randf_range(-.38, .38)) * depth
	var crown := _rng.randf_range(.52, 1.07)
	var across := axis.orthogonal()
	var start := _points.size()
	var profile := PackedVector2Array()
	var cuts := PackedFloat32Array()
	var shape := _rng.randf_range(2.9, 8.0)
	var seam := _rng.randf_range(.075, .24)
	var phase := _rng.randf_range(0, TAU)
	if ledge:
		tilt *= .20
		shape = 6.8
		crown = .94
		seam = .19
		lean *= .36
		sides = clampi(ceili(span * 3.1), 19, 42)
	# Concentrate samples on the downhill side. Changing the exponent
	# alternates broad block faces with softer, more eroded sections.
	for j in sides:
		var angle := TAU * j / sides
		angle -= .34 * sin(angle)
		var dir := Vector2.from_angle(angle)
		var radius := pow(pow(absf(dir.x), shape) + pow(absf(dir.y), shape), -1.0 / shape)
		var split := smoothstep(.29, .0, absf(sin(angle * 3.0 + phase)))
		radius *= 1.0 - .245 * split + .076 * sin(3 * angle + phase) + _rng.randf_range(-.074, .074)
		profile.append((axis * dir.x * depth + across * dir.y * span) * radius)
		cuts.append(split)

	# Omit the buried parts of the uphill side. The lowest ring still
	# continues below the soil even on ledges overhanging a steep bank.
	var buried := PackedFloat32Array()
	for j in sides:
		var foot := site + profile[j] - .5 * lean
		var back := site + profile[j] * 1.33
		var soil := minf(HighroadTerrain.visual_height(foot.x, foot.y), HighroadTerrain.visual_height(back.x, back.y))
		buried.append(soil - 5.0 - depth * 1.28)
	var rows := PackedFloat32Array([base])
	var offset := DIP.dot(site)
	var shoulder := clampf(sin(phase) * .29, -.24, .065)
	var offsets := [-.59, 0., .57, 2.65, 4.87] if near else [-.7, 0., .85, 3.6]
	var joint := ceilf((base - offset) / BED) * BED + offset
	while joint < top + BED:
		for delta in offsets:
			var level: float = joint + delta
			if level > base + .4 and level < top - .42:
				rows.append(level)
		joint += BED
	rows.append(top)
	rows.append(top + .3)
	rows.append(top + .5)
	for i in rows.size():
		var level := rows[i]
		var t := (level - base) / height
		var shear := _stone.get_noise_2d(level * .32, phase * 36)
		var dist := absf(snappedf(level - offset, BED) - (level - offset))
		var recess := maxf(0, 1.0 - dist / .6) * smoothstep(base, base + BED, level)
		var taper := lerpf(1.19, 1., t) * lerpf(1., crown, smoothstep(top - 1.18 * span, top, level))
		if i == rows.size() - 2:
			taper *= .79
		if i == rows.size() - 1:
			taper *= .38
		# A fork in the fault lets one block overhang its smaller neighbour.
		var step := smoothstep(top - span * 1.5 - .65, top - span * 1.5 + .65, level)
		var center := site + (t - .5) * lean + axis * depth * step * shoulder
		var rib := 1.0 + .034 * sin(phase + level * .53)
		var cap := smoothstep(top - span, top, level)
		for j in sides:
			var p := profile[j]
			var at := center + p * taper
			var warp := _stone.get_noise_3d(at.x * .58, level * .24, at.y * .58)
			var chip := _stone.get_noise_3d(at.x * 2.1, level * 1.28, at.y * 2.1)
			var bite := recess * seam * clampf(.75 + warp + .45 * chip, .03, 1.1)
			var broken := .21 * warp + .135 * chip + .073 * shear
			if ledge:
				broken *= .64
			var r := taper * (rib + broken - bite + step * shoulder)
			var q := center + p * r
			var y := level + DIP.dot(q - site) + .25 * chip + .51 * warp
			y += cap * (tilt * p.dot(across) * r + roughness * warp)
			if i == 0:
				y = minf(y, HighroadTerrain.visual_height(q.x, q.y) - 11.)
			_points.append(Vector3(q.x, y, q.y))
			var shade := .42 * cuts[j] + .76 * bite / seam + .22 * (1.0 - t) - .23 * chip
			_colors.append(Color(0., .5 + .25 * recess, clampf(shade, 0., 1.), 0.))
	var tip := _points.size()
	var apex := site + .5 * lean + axis * depth * shoulder
	_points.append(Vector3(apex.x, top + .72, apex.y))
	_colors.append(Color(0., .5, 0., 0.))
	if near and top < 78 and (ledge or phase > 3.1) and site.y > 98.0 and site.y < 199.:
		# Anchor wind-swept brush to actual vertices along the broken lip.
		var ring := tip - (2 if ledge else 3) * sides
		for k in ([-1, 0, 1] if ledge else [0, 1]):
			var anchor := _points[ring + posmod(k + roundi(phase - PI), sides)]
			if anchor.x > 20. and anchor.y > HighroadTerrain.visual_height(anchor.x, anchor.z):
				_ledges.append(anchor)
	_connect_rows(start, tip, sides, rows, buried)


func _connect_rows(start: int, tip: int, sides: int, rows: PackedFloat32Array, buried: PackedFloat32Array) -> void:
	for i in rows.size():
		for j in sides:
			var a := start + i * sides + j
			var b := a + 1 if j + 1 < sides else a - sides + 1
			var prev := a - 1 if j > 0 else a + sides - 1
			var high := a + sides if i + 1 < rows.size() else tip
			var low := a - sides if i > 0 else a
			var normal := (_points[b] - _points[prev]).cross(_points[high] - _points[low]).normalized()
			_normals.append(normal)
			if high != tip and rows[i+1] < minf(buried[j], buried[(j+1) % sides]):
				continue
			_indices.append(a)
			_indices.append(high)
			_indices.append(b)
			if high != tip:
				_indices.append(b)
				_indices.append(high)
				_indices.append(b + sides)
	_normals.append(Vector3.UP)


func plant(parent: Node3D, library: VegetationLibrary) -> void:
	var mesh: ArrayMesh = library.bushes.shrub_a.far.duplicate()
	var leaves: ShaderMaterial = mesh.surface_get_material(1).duplicate()
	leaves.set_shader_parameter("tint", Color(.47, .62, .36))
	mesh.surface_set_material(1, leaves)
	var brush := MultiMesh.new()
	brush.mesh = mesh
	brush.transform_format = MultiMesh.TRANSFORM_3D
	brush.instance_count = _ledges.size()
	for i in _ledges.size():
		var size := _rng.randf_range(.42, 1.15)
		var axes := Basis(Vector3.UP, TAU * _rng.randf()).scaled(Vector3(1., .65, 1.) * size)
		axes = Basis(Vector3.BACK, .19) * axes
		var pose := Transform3D(axes, _ledges[i] + Vector3.DOWN * (.21 * size))
		brush.set_instance_transform(i, pose)
	var thickets := MultiMeshInstance3D.new()
	thickets.name = "CliffThickets"
	thickets.multimesh = brush
	thickets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	thickets.visibility_range_end = 158
	parent.add_child(thickets)


## Deep undercuts and folded lips must keep a distinct face normal.
## Split only their corners, retaining smooth normals on worn faces.
func _split_creases() -> void:
	for j in range(0, _indices.size(), 3):
		var a := _indices[j]
		var b := _indices[j+1]
		var c := _indices[j+2]
		var face := (_points[c] - _points[a]).cross(_points[b] - _points[a])
		if face.dot(_normals[a] + _normals[b] + _normals[c]) > .45 * face.length():
			continue
		var normal := face.normalized()
		for i in range(j, j+3):
			var index := _indices[i]
			_indices[i] = _points.size()
			_points.append(_points[index])
			_normals.append(normal)
			_colors.append(_colors[index])


func _flush(parent: Node3D, material: Material) -> void:
	_split_creases()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var tor := MeshInstance3D.new()
	tor.name = "Buttress"
	tor.mesh = mesh
	tor.material_override = material
	parent.add_child(tor, true)
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	tor.add_child(body)
	_points.clear()
	_colors.clear()
	_indices.clear()
	_normals.clear()
