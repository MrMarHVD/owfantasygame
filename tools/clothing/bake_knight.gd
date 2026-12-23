extends SceneTree
## Bakes the Sunward harness. Use godot --headless -s res://tools/clothing/bake_knight.gd
## Profiles are in millimetres in player rest space. Each piece uses a single
## skinned surface with a finish index, local occlusion and UV in millimetres.

enum { STEEL, GOLD, LINING, CRIMSON, MAIL, HIDE, GUNMETAL, ETCHED }
const SHADER := preload("res://assets/shaders/knight.gdshader")
const OUT := "res://assets/models/clothing/knight/"
const FORWARD := Vector3.BACK # Rig faces +Z
var positions := PackedVector3Array()
var normals := PackedVector3Array()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var colors := PackedColorArray()
var coords := PackedVector2Array()
var indices := PackedInt32Array()
var frame := Transform3D.IDENTITY
var binding := 0
var secondary := 0
var blend := Callable()
var failed := false


func _initialize() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT)) != OK:
		push_error("Failed to create " + OUT)
		quit(1)
		return
	_helm()
	_save("sallet")
	_cuirass()
	for side in ["Left", "Right"]:
		_arm(side)
	_save("harness")
	_fauld()
	for side in ["Left", "Right"]:
		_leg(side)
	_save("cuisses")
	for side in ["Left", "Right"]:
		_boot(side)
	_save("sabatons")
	quit(1 if failed else 0)


func _save(id: String) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_INDEX] = indices
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material, id)
	importer.generate_lods(25.0, 60.0, [])
	print(id, " ", indices.size() / 3, " triangles, ", importer.get_surface_lod_count(0), " LODs")
	if ResourceSaver.save(importer.get_mesh(), OUT + id + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Unable to write " + id)
		failed = true
	for a in [positions, normals, bones, weights, colors, coords, indices]:
		a.clear()


func _bind(primary: String, other := "", mix := Callable()) -> void:
	binding = PlayerRig.BONE_ORDER.find(primary)
	secondary = PlayerRig.BONE_ORDER.find(other) if other else binding
	assert(binding >= 0 and secondary >= 0)
	blend = mix
	frame = Transform3D.IDENTITY


## Each plate uses a local frame whose Y axis follows the limb towards
## the body. Turning around +Y from +Z traces the section clockwise.
## A swept plate with elliptical sections. Each row is [height, half width,
## half depth, depth offset, shade, relief]. Open arcs cut the face and joints.
func _shell(finish: int, rows: Array, count := 24, flutes := 0, start := -PI, end := PI,
		shape := Callable()) -> void:
	var closed := is_equal_approx(end - start, TAU)
	var base := positions.size()
	var stride := count + 1
	var arc := float(rows[rows.size() / 2][1]) * (end - start)
	for i in rows.size():
		var r: Array = rows[i]
		for j in stride:
			var u := float(j) / count
			var t := lerpf(start, end, u)
			var relief := 0.0
			if flutes > 0 and r.size() > 5:
				relief = r[5] * (0.5 + 0.5 * cos(t * flutes))
			var point := Vector3((r[1] + relief) * sin(t), r[0], (r[2] + relief) * cos(t) + r[3])
			if shape.is_valid():
				point = shape.call(point, t, i)
			var p := frame * point
			var factor: float = clampf(blend.call(p), 0, 1) if blend.is_valid() else 0.0
			bones.append_array(PackedInt32Array([binding, secondary, 0, 0]))
			weights.append_array(PackedFloat32Array([1.0 - factor, factor, 0.0, 0.0]))
			positions.append(p * 0.001)
			coords.append(Vector2(arc * u, point.y))
			var band := float(i) / (rows.size() - 1) if finish == ETCHED else 0.0
			colors.append(Color(finish / 10.0, r[4] if r.size() > 4 else 1.0, band))
	for i in rows.size():
		for j in stride:
			var k := base + i * stride + j
			var prev := k - 1 if j > 0 else (k + count - 1 if closed else k)
			var next := k + 1 if j < count else (k - count + 1 if closed else k)
			var across := positions[next] - positions[prev]
			var up := positions[k + (stride if i < rows.size() - 1 else 0)] - positions[k - (stride if i else 0)]
			var normal := across.cross(up).normalized()
			assert(normal.is_normalized())
			normals.append(normal)
			if i > 0 and j > 0:
				indices.append_array(PackedInt32Array([k - stride - 1, k - 1, k, k - stride - 1, k, k - stride]))


## Rolled edge with a shadow underneath.
func _roll(y: float, x: float, z: float, center: float, w := 3.0, finish := GOLD,
		start := -PI, end := PI, shape := Callable()) -> void:
	_shell(finish, [[y - w, x - w, z - w, center, 0.34], [y - w * 0.75, x + w, z + w, center, 0.88],
			[y + w * 0.6, x + w, z + w, center], [y + w, x - w, z - w, center, 0.57]],
			32, 0, start, end, shape)


func _stud(center: Vector3, size := 5.0, finish := GOLD) -> void:
	var old := frame
	frame = frame.translated_local(center)
	_shell(finish, [[-size, 0.2, 0.2, 0, 0.4], [-size * 0.6, size * 0.9, size * 0.9, 0, 0.83],
			[size * 0.6, size * 0.9, size * 0.9, 0], [size, 0.2, 0.2, 0]], 7)
	frame = old


## A chased sun in a round bronze bezel, shared by the belt and cloak clasp.
func _badge(origin: Vector3, radius: float, outward: Vector3) -> void:
	var old := frame
	var right := Vector3.UP.cross(outward).normalized()
	frame = frame * Transform3D(Basis(right, outward, right.cross(outward)), origin)
	var s := radius
	_shell(GOLD, [[-s*.42, s*.7, s*.7, 0, .5], [-s*.14, s, s, 0, .6],
			[0, s, s, 0], [s*.06, s*.88, s*.88, 0, .62], [s*.06, .1, .1, 0, .47]], 24)
	_roll(s*.06, s*.92, s*.92, 0, s*.054)
	_shell(GOLD, [[s*.055, s*.83, s*.83, 0, .68], [s*.2, s*.41, s*.41, 0],
			[s*.22, .1, .1, 0]], 48, 0, -PI, PI,
			func(p: Vector3, a: float, i: int) -> Vector3:
				var ray := pow(maxf(0, cos(a * 12)), 2.0)
				if i == 0:
					p.x *= .48 + .52 * ray
					p.z *= .48 + .52 * ray
				p.y += s * .08 * ray
				return p)
	_stud(Vector3(0, s*.21, 0), s*.24)
	frame = old


func _helm() -> void:
	_bind("Head")
	# The skull continues down the back into the sliding nape guard. The
	# ring below the jaw tucks inside the gorget when the head turns.
	_shell(STEEL, [[1543, 77, 83, 31, 0.5], [1550, 89, 101, 37], [1566, 84, 107, 42],
			[1586, 86, 113, 43], [1620, 95, 114, 44], [1676, 101, 115, 44, 0.6],
			[1710, 102, 116, 45], [1744, 96, 110, 45], [1773, 81, 97, 43],
			[1794, 60, 75, 40], [1808, 36, 46, 40], [1814, 16, 21, 40], [1816, 0.5, 1, 40]], 48)
	_roll(1551, 89, 101, 37, 2.2, GUNMETAL)
	_shell(STEEL, [[1554, 83, 113, 42, 0.4], [1566, 83, 130, 43],
			[1576, 84, 131, 44], [1593, 89, 121, 45, 0.55]], 24, 0, -1.37, 1.37)
	for side in [-1, 1]:
		_stud(Vector3(80*side, 1573, 85), 3.2)
	for i in 3:
		var y := 1553 + 23*i
		var x := 95 + i*3
		var z := 140 - i*6
		var back := func(p: Vector3, t: float, _i: int) -> Vector3:
			p.y += 8 * cos(t)
			return p
		_shell(STEEL, [[y, x-3, z-4, 43, 0.45], [y+3, x, z, 43],
				[y+22, x-1, z-7, 43], [y+34, x-3, z-15, 43, 0.55]], 22, 0, 1.63, TAU-1.63, back)
		_roll(y+3, x, z, 43, 1.4, GOLD if i == 0 else GUNMETAL, 1.63, TAU-1.63, back)
		for s in [-1, 1]:
			_stud(Vector3(s*(x-3), y+11, 19), 3.2)

	# Raised comb. The rolled, brass-edged section travels from the
	# nape over the crown, sweeping down into the visor's centre rib.
	frame = Transform3D(Basis(Vector3.RIGHT, FORWARD, Vector3.DOWN), Vector3.ZERO)
	var comb := [[-71, 2, 2, -1704], [-70, 4, 19, -1722], [-64, 6, 20, -1745],
			[-48, 8, 19, -1775], [-18, 10, 22, -1796], [16, 10, 19, -1814], [46, 9, 17, -1816],
			[79, 8, 14, -1809], [107, 7, 12, -1794], [137, 4, 5, -1762]]
	_shell(STEEL, comb, 12)
	_shell(GOLD, comb, 4, 0, PI-0.19, PI+0.19,
			func(p: Vector3, _t: float, _i: int) -> Vector3: return p + Vector3.FORWARD * 1.1)
	frame = Transform3D.IDENTITY

	# Deep black baffle behind the eye slit and punched cheek openings.
	_shell(LINING, [[1656, 102, 1, 0, 0.11], [1683, 102, 1, 0, 0.09],
			[1694, 102, 1, 0, 0.12], [1701, 102, 1, 0, 0.18]], 48, 0, -1.29, 1.29,
			func(p: Vector3, t: float, _i: int) -> Vector3:
				var point := _visor_point(t, 0, -12)
				point.y = 1681 + (p.y-1681) * (1.0 - 0.74 * pow(absf(sin(t)), 3.0))
				return point)
	var brow := func(p: Vector3, t: float, _i: int) -> Vector3:
		var side := absf(sin(t))
		p.y = 1680 + (p.y-1680) * (1.0 - 0.92 * pow(side, 3.0))
		p.z -= 13 * side * cos(t)
		return p
	_shell(STEEL, [[1695, 101, 135, 45, 0.3], [1697, 110, 156, 45],
			[1701, 110, 159, 45], [1725, 108, 131, 45], [1752, 108, 119, 45],
			[1777, 108, 104, 45], [1779, 87, 74, 45, 0.52]], 40, 0, -PI/2, PI/2, brow)
	_roll(1699, 110, 159, 45, 1.6, GOLD, -PI/2, PI/2, brow)
	_shell(ETCHED, [[1754, 109, 120, 45], [1769, 109, 111, 45]], 38, 0, -PI/2, PI/2, brow)
	_roll(1770, 109, 111, 45, 1.4, GOLD, -PI/2, PI/2, brow)
	for side in [-1, 1]:
		_visor_cheek(side)
		# Flush, stepped pivot washers and a brass pin.
		frame = Transform3D(Basis(Vector3.FORWARD * side, Vector3.RIGHT * side, Vector3.DOWN),
				Vector3(side*103, 1679, 50))
		_shell(GUNMETAL, [[-7, 18, 18, 0, 0.35], [6, 21, 21, 0], [10, 18, 18, 0],
				[11, 8, 8, 0, 0.5]], 20)
		_shell(GOLD, [[9, 10, 10, 0, 0.4], [12, 10, 10, 0], [14, 8, 8, 0],
				[15, 1, 1, 0]], 16)
		frame = Transform3D.IDENTITY


## Drop is measured in mm from the lower lip of the vision slit. The cheek
## tapers to the pivot. Separate halves keep a sharp normal on the prow.
func _visor_point(t: float, drop: float, offset: float) -> Vector3:
	var side := absf(sin(t))
	var v := drop / _visor_depth(t)
	var x := (109.0 - 6.0*v + offset) * sin(t)
	var y := 1681.0 + 4.0*side - drop
	var z := 45.0 + (169.0 - 33.0*side - 30.0*v + offset)*cos(t)
	return Vector3(x, y, z)


func _visor_depth(t: float) -> float:
	return 111.0 - 94.0 * pow(t / (PI/2), 2.0)


func _visor_cheek(side: int) -> void:
	# Build the perforated band from rectangular cells. Each swept annulus
	# runs from its neighbours' shared edges into the bevel and down the bore.
	const STEP := 0.17
	const LIMIT := STEP*6
	for i in 6:
		var center := side * STEP * (i + 0.5)
		for row in 2:
			var r := 5.1 if row == 0 else 2.45
			var d := 29.0 if row == 0 else 45.0
			var metric := _visor_point(center, d, 0).distance_to(_visor_point(center+0.001, d, 0)) * 1000
			_shell(STEEL, [[0, 12, 1, 0], [0, 10, 1, 0], [0, 9, 1, 0, 0.65],
					[0, 8, 1, 0, 0.08]], 12, 0, -PI*0.25, PI*1.75,
					func(_p: Vector3, angle: float, k: int) -> Vector3:
						var u := cos(angle)
						var v := -sin(angle)
						if k == 0:
							var scale := maxf(absf(u), absf(v))
							return _visor_point(center + STEP*0.5*u/scale, d + 8*v/scale, 0)
						var radius: float = [0.0, r+1.2, r, r-0.2][k]
						return _visor_point(center + u*radius/metric, d + v*radius, [0, 0, -0.8, -7][k]))
	_shell(LINING, [[0, 102, 1, 0, 0.11], [0, 102, 1, 0, 0.11]], 24, 0,
			-LIMIT if side < 0 else 0.0, 0.0 if side < 0 else LIMIT,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				return _visor_point(t, 51 if i == 0 else 18, -6))
	# Fill above and below the band. The corners at the hinge lie outside it.
	var start := -LIMIT if side < 0 else 0.0
	var end := 0.0 if side < 0 else LIMIT
	_shell(STEEL, [[0, 102, 1, 0], [0, 102, 1, 0], [0, 102, 1, 0, 0.42]], 18, 0, start, end,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				return _visor_point(t, [21, 0, 0][i], [0, 0, -17][i]))
	_shell(STEEL, [[0, 102, 1, 0, 0.46], [0, 102, 1, 0], [0, 102, 1, 0]], 18, 0, start, end,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				var depth := _visor_depth(t)
				return _visor_point(t, depth if i < 2 else 53.0, -32 if i == 0 else 0))
	_shell(STEEL, [[0, 97, 1, 0], [0, 97, 1, 0], [0, 97, 1, 0]], 9, 0,
			-PI/2 if side < 0 else LIMIT, -LIMIT if side < 0 else PI/2,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				return _visor_point(t, _visor_depth(t) * (1.0 - 0.5*i), 0))
	_shell(GUNMETAL, [[0, 101, 1, 0, 0.42], [0, 101, 1, 0], [0, 101, 1, 0]], 28, 0,
			-PI/2 if side < 0 else 0.0, 0.0 if side < 0 else PI/2,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				var depth := _visor_depth(t)
				return _visor_point(t, depth - i*1.5, 1.7 if i == 1 else 0.4))
	_shell(GOLD, [[0, 109, 1, 0, 0.6], [0, 109, 1, 0], [0, 109, 1, 0]], 24, 0,
			-PI/2 if side < 0 else 0.0, 0.0 if side < 0 else PI/2,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				return _visor_point(t, 3.0-1.5*i, 1.7 if i == 1 else 0.4))


func _cuirass() -> void:
	_bind("Hips", "Spine", func(p: Vector3) -> float: return smoothstep(1015, 1170, p.y))
	_shell(MAIL, [[952, 181, 133, 21, .48], [985, 190, 140, 21, .72],
			[1058, 158, 117, 20, .65], [1160, 151, 114, 21, .4]], 36)
	# Three sliding fauld plates dip below the belt at the centre.
	for i in 3:
		var y := 985 + i * 33
		var x := 210 - i * 12
		var z := 160 - i * 9
		var dip := func(p: Vector3, a: float, _j: int) -> Vector3:
			p.y -= 10 * pow(maxf(cos(a), 0), 6)
			p.z += 6 * pow(maxf(cos(a), 0), 32)
			return p
		_shell(STEEL, [[y, x - 4, z - 5, 22, .42], [y + 3, x, z, 22, .9],
				[y + 25, x - 6, z - 4, 22], [y + 48, x - 19, z - 14, 22, .38]], 48, 0, -PI, PI, dip)
		_roll(y + 3, x, z, 22, 1.8, GUNMETAL, -PI, PI, dip)
		for a in [-.89, -.15, .15, .89]:
			_stud(dip.call(Vector3((x - 1) * sin(a), y + 12, 22 + (z - 1) * cos(a)), a, 0), 3.3)
	_shell(HIDE, [[1078, 172, 136, 21, .45], [1082, 180, 143, 21, .85],
			[1116, 176, 141, 21], [1119, 169, 134, 21, .6]], 40)
	_roll(1084, 180, 143, 21, 1.8, HIDE)
	_roll(1115, 176, 141, 21, 1.8, HIDE)
	for a in [-.72, -.57, -.42, -.27, .27, .42]:
		_stud(Vector3(178 * sin(a), 1100, 21 + 142 * cos(a)), 3.3, LINING)
	# Buckle and belt-end boss, separate from the bare breastplate.
	frame = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 1100, 167))
	_shell(GOLD, [[-3, 27, 21, 0, .6], [0, 29, 23, 0], [5, 27, 22, 0],
			[5, 22, 17, 0, .8], [-3, 22, 17, 0, .55]], 24, 0, -PI, PI,
			func(p: Vector3, a: float, _i: int) -> Vector3:
				var corner := pow(pow(absf(sin(a)), 6) + pow(absf(cos(a)), 6), -1.0/6)
				return Vector3(p.x * corner, p.y, p.z * corner))
	frame = Transform3D.IDENTITY
	_badge(Vector3(0, 1063, 179), 27, FORWARD)

	# Sweep a single breastplate. The raised ribs fan out from the narrow
	# waist, then flatten where the gorget overlaps the rolled neck edge.
	_bind("Spine", "Chest", func(p: Vector3) -> float: return smoothstep(1120, 1270, p.y))
	var start := positions.size()
	var rows := [[1095, 158, 121, 20, .42], [1119, 171, 136, 20, .7],
			[1142, 170, 134, 20], [1185, 176, 139, 21], [1244, 190, 151, 23],
			[1308, 204, 158, 26], [1364, 211, 150, 27], [1419, 216, 132, 25],
			[1464, 204, 110, 21], [1498, 164, 90, 17], [1516, 96, 80, 18, .45]]
	_shell(STEEL, rows, 144, 0, -PI, PI, func(p: Vector3, a: float, i: int) -> Vector3:
		var spread := smoothstep(1110, 1455, p.y)
		var t := a - (1.0 - spread) * .68 * sin(a)
		var rib := pow(maxf(cos(24 * a), 0), 3) * (1.0 - smoothstep(1.07, 1.37, absf(a)))
		var relief := smoothstep(1110, 1190, p.y) * (1.0 - smoothstep(1420, 1500, p.y))
		var ridge := relief * (rib * 5.5 + 18 * pow(maxf(cos(t), 0), 42))
		return Vector3((rows[i][1] + ridge) * sin(t), p.y, (rows[i][2] + ridge) * cos(t) + rows[i][3]))
	# Continue the same sheet onto the upper chest without a horizontal split.
	for i in range(start, positions.size()):
		var y := positions[i].y * 1000.0
		if y >= 1270:
			var amount := smoothstep(1270, 1440, y)
			bones[4*i] = secondary
			bones[4*i+1] = PlayerRig.BONE_ORDER.find("UpperChest")
			weights[4*i] = 1.0 - amount
			weights[4*i+1] = amount
	_shell(ETCHED, [[1118, 174, 139, 20, .68], [1121, 176, 141, 20],
			[1134, 175, 140, 20], [1136, 171, 137, 20, .62]], 48)
	_roll(1120, 175, 140, 20, 1.6)
	_roll(1134, 174, 139, 20, 1.4)

	_bind("UpperChest")
	_badge(Vector3(146, 1482, 133), 30, Vector3(.28, .34, .898).normalized())
	_bind("UpperChest", "Neck", func(p: Vector3) -> float: return smoothstep(1500, 1630, p.y))
	_shell(MAIL, [[1460, 124, 97, 21, .45], [1510, 100, 91, 21], [1568, 82, 77, 25, .7],
			[1610, 66, 63, 35, .4]], 32)
	var collar := func(p: Vector3, a: float, _i: int) -> Vector3:
		p.y -= (31 - .19 * (p.y - 1460)) * pow(maxf(cos(a), 0.0), 4.0)
		return p
	for i in 3:
		var y := 1461 + 33 * i
		# The upper lame spans the flared base of the neck even as the
		# shoulder blades lift in idle and the helmet turns over it.
		var x := 178 - 19 * i
		var z := 144 - 14 * i
		_shell(STEEL, [[y, x-5, z-5, 25, .38], [y+6, x, z, 25, .96],
				[y+25, x-21, z-14, 25], [y+46, x-32, z-23, 25, .5]], 48, 0, -PI, PI, collar)
		_shell(ETCHED, [[y+3, x+1, z+1, 25, .85], [y+14, x-6, z-3, 25]], 48, 0, -PI, PI, collar)
		_roll(y+4, x+1, z+1, 25, 1.8, GOLD, -PI, PI, collar)
		for a in [-2.3, -1.1, -.45, .45, 1.1, 2.3]:
			_stud(collar.call(Vector3((x-3)*sin(a), y+10, 25 + (z-1)*cos(a)), a, 0), 3.5)


## Local Y points up the limb and zero is at the proximal joint.
func _limb(bone: String) -> Transform3D:
	var axis := PlayerRig.bone_head(bone) - PlayerRig.bone_tail(bone)
	var y := axis.normalized()
	var x := y.cross(FORWARD).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), PlayerRig.bone_head(bone) * 1000)


func _arm(side: String) -> void:
	var upper := side + "UpperArm"
	var lower := side + "LowerArm"
	var outward := PI * 0.5 if side == "Left" else -PI * 0.5
	var base := _limb(upper)
	# The mail closes the inside of the elbow at full extension.
	_bind(upper, lower, func(p: Vector3) -> float:
		return smoothstep(214, 313, -(base.affine_inverse() * p).y))
	frame = base
	_shell(MAIL, [[-343, 42, 44, 0, 0.38], [-303, 50, 53, 0, 0.7], [-269, 56, 57, 0],
			[-241, 56, 59, 0], [-218, 55, 59, 0, 0.6], [-135, 56, 61, 0], [-60, 67, 72, 0],
			[-17, 74, 78, 0], [29, 64, 66, 0, 0.55]], 20)
	_bind(upper)
	frame = base
	_shell(STEEL, [[-225, 55, 59, 0, 0.42], [-220, 61, 65, 0], [-201, 61, 67, 0, 1, 1],
			[-165, 65, 73, 0, 1, 2], [-116, 67, 75, 0, 0.78, 1], [-75, 60, 68, 0, 0.4]], 24, 8)
	_arm_border(-220, 61, 66)
	_arm_cap(base, upper, side + "Shoulder", outward)
	_couter(base, upper, lower, outward)

	_bind(lower)
	frame = _limb(lower)
	# Taper the vambrace into the cuff, rounding the inner edge clear of the joint.
	_shell(STEEL, [[-253, 34, 38, 0, 0.45], [-231, 38, 42, 0], [-190, 42, 47, 0, 1, 1],
			[-132, 50, 56, 0, 1, 2], [-92, 57, 61, 0, 1, 2], [-66, 58, 62, 0],
			[-48, 56, 61, 0], [-32, 49, 51, 0, 0.43]], 24, 8)
	_arm_border(-71, 58, 62)
	_arm_border(-200, 43, 48)
	for t in [outward - 1.17, outward + 1.17]:
		_stud(Vector3(60 * sin(t), -65, 64 * cos(t)), 3.7)
		_stud(Vector3(45 * sin(t), -194, 50 * cos(t)), 3.3)
	_gauntlet(side, outward)


## Shadow under a turned lip, then a narrow engraved band.
func _arm_border(y: float, x: float, z: float, sweep := Callable(),
		start := -PI, end := PI, segments := 22) -> void:
	_shell(ETCHED, [[y - 2, x - 2, z - 2, 0, 0.33], [y, x + 2.6, z + 2.6, 0, 0.89],
			[y + 2, x + 3, z + 3, 0], [y + 11, x + 2.4, z + 2.4, 0, 0.98],
			[y + 13, x - 2, z - 2, 0, 0.52]], segments, 0, start, end, sweep)


func _arm_cap(base: Transform3D, upper: String, shoulder: String, outward: float) -> void:
	# The three lames slide underneath a dished cap. Its crown stays close to
	# the clavicle, while the scalloped edge follows the raising arm.
	_bind(upper, shoulder, func(p: Vector3) -> float:
		return smoothstep(-161, 54, (base.affine_inverse() * p).y) * 0.68)
	frame = base
	var scallop := func(p: Vector3, t: float, _i: int) -> Vector3:
		p.y += 11.0 * cos(2.0 * (t - outward))
		return p
	for i in 3:
		var y := -168 + i * 32
		var x := 74 + i * 8
		var z := 81 + i * 9
		var start := outward - 1.88
		var end := outward + 1.88
		_shell(STEEL, [[y - 1, x - 6, z - 6, 0, 0.35], [y + 5, x, z, 0],
				[y + 22, x + 1, z + 2, 0], [y + 34, x, z, 0, 0.78],
				[y + 52, x - 6, z - 8, 0, 0.35]], 20, 0, start, end, scallop)
		_arm_border(y, x, z, scallop, start, end, 20)
		for t in [outward - 1.61, outward + 1.61]:
			_stud(scallop.call(Vector3((x + 3) * sin(t), y + 6, (z + 3) * cos(t)), t, 0), 4.3)
	var sweep := func(p: Vector3, t: float, _i: int) -> Vector3:
		var edge := 1.0 - smoothstep(-54, 76, p.y)
		p.y += edge * (20.0 * cos(2.0 * (t - outward)) - 9.0 * pow(absf(cos(t)), 22))
		return p
	_shell(STEEL, [[-73, 94, 98, 0, 0.36], [-68, 102, 111, 0, 0.91], [-52, 104, 113, 0],
			[-30, 105, 115, 0], [-4, 101, 113, 0], [23, 93, 106, 0],
			[50, 77, 90, 0], [71, 57, 67, 0], [86, 34, 43, 0], [94, 1, 1, 0]],
			40, 0, -PI, PI, sweep)
	_arm_border(-68, 103, 112, sweep, -PI, PI, 40)
	for t in [outward - 1.56, outward - 0.65, outward + 0.65, outward + 1.56]:
		_stud(sweep.call(Vector3(106 * sin(t), -62, 115 * cos(t)), t, 0), 4.8)


func _couter(base: Transform3D, upper: String, lower: String, outward: float) -> void:
	# The fan projects over the outer elbow. Pinch it into a median ridge
	# and cut away both ends of the arc so the mail can fold on the inside.
	_bind(upper, lower, func(_p: Vector3) -> float: return 0.5)
	frame = base
	var wing := func(p: Vector3, t: float, _i: int) -> Vector3:
		var extent := maxf(cos((t - outward) * 0.82), 0.0)
		p.y = -269 + (p.y + 269) * (0.29 + 0.86 * extent)
		p.x += sin(outward) * pow(extent, 3.0) * (9 + 22 * exp(-absf(p.y + 269) / 13.0))
		return p
	var start := outward - 1.88
	var end := outward + 1.88
	_shell(STEEL, [[-334, 62, 62, 0, 0.4], [-330, 71, 67, 0], [-313, 66, 65, 0],
			[-281, 72, 70, 0], [-272, 76, 72, 0], [-269, 78, 73, 0],
			[-266, 76, 72, 0], [-251, 70, 68, 0], [-227, 67, 65, 0],
			[-209, 73, 70, 0], [-206, 66, 64, 0, 0.4]], 26, 0, start, end, wing)
	_arm_border(-331, 71, 67, wing, start, end)
	_arm_border(-220, 73, 70, wing, start, end)
	for t in [outward - 1.64, outward + 1.64]:
		_stud(wing.call(Vector3(78 * sin(t), -269, 73 * cos(t)), t, 0), 5.5)


func _gauntlet(side: String, outward: float) -> void:
	# The bell overlaps the sliding hand plates at the wrist. Leave the
	# thumb, palm and fingertips free to close around the weapon grip.
	_shell(HIDE, [[-286, 22, 32, 0, 0.45], [-280, 39, 44, 0, 0.75], [-235, 36, 38, 0, 0.55]], 20)
	_shell(STEEL, [[-281, 32, 38, 0, 0.45], [-276, 40, 45, 0], [-258, 38, 44, 0],
			[-243, 40, 46, 0], [-226, 46, 52, 0], [-217, 48, 54, 0],
			[-214, 40, 45, 0, 0.5]], 24)
	_arm_border(-277, 40, 45)
	_arm_border(-228, 48, 54)
	_bind(side + "Hand")
	frame = _limb(side + "LowerArm")
	frame.origin = PlayerRig.bone_head(side + "Hand") * 1000
	var curve := func(p: Vector3, t: float, _i: int) -> Vector3:
		p.x += sin(outward) * 0.25 * p.y
		p.y += 11.0 * pow(sin(t - outward), 2.0)
		return p
	for i in 3:
		var y := -41 - i * 29
		var x := 35 - 2 * i
		var z := 44 + i * 4
		_shell(STEEL, [[y - 3, x - 6, z - 5, 0, 0.35], [y, x, z, 0],
				[y + 6, x, z, 0], [y + 24, x, z - 3, 0], [y + 37, x - 3, z - 8, 0, 0.52]],
				16, 0, outward - 1.36, outward + 1.36, curve)
		for t in [outward - 1.07, outward + 1.07]:
			_stud(curve.call(Vector3(x * sin(t), y + 5, z * cos(t)), t, 0), 3.1)


func _fauld() -> void:
	_bind("Hips")
	_shell(MAIL, [[831, 84, 78, 23, 0.3], [848, 122, 106, 22], [918, 166, 121, 19],
			[967, 183, 133, 19, 0.78], [1002, 184, 134, 18], [1036, 161, 116, 18, 0.4]], 32)
	_shell(HIDE, [[1015, 170, 125, 18, 0.54], [1021, 175, 129, 18], [1047, 171, 127, 18],
			[1052, 176, 137, 18, 0.54]], 32)


## A narrow engraved border with a turned brass lip. The same sweep that
## cuts the lower edge of the plate shapes the inlay above it.
func _leg_trim(y: float, x: float, z: float, center: float, start: float, end: float,
		shape: Callable, count := 18) -> void:
	_shell(ETCHED, [[y, x, z, center, 0.57], [y+2, x+2, z+2, center],
			[y+11, x+1, z+1, center], [y+13, x-2, z-2, center, 0.54]],
			count, 0, start, end, shape)
	_shell(GOLD, [[y-1, x-2, z-2, center, 0.44], [y+1, x+3, z+3, center],
			[y+3, x+1, z+1, center, 0.73]], count, 0, start, end, shape)


func _leg(side: String) -> void:
	var sign_x := 1.0 if side == "Left" else -1.0
	var upper := side + "UpperLeg"
	var lower := side + "LowerLeg"
	var base := _limb(upper)
	_bind(upper, "Hips", func(p: Vector3) -> float: return smoothstep(840, 985, p.y))
	frame = base
	# Split mail skirt, scalloped where the two legs part under the tassets.
	var scallop := func(p: Vector3, t: float, _i: int) -> Vector3:
		p.y += (1.0 - smoothstep(-180, -68, p.y)) * (21 * cos(t*2) + 4 * cos(t*9))
		return p
	_shell(MAIL, [[-263, 69, 78, 8, 0.23], [-210, 84, 99, 16, 0.55], [-161, 96, 120, 18],
			[-74, 93, 122, 19], [-14, 92, 118, 20], [59, 75, 93, 20, 0.38]],
			32, 0, -PI, PI, scallop)
	# The lames overlap downwards. Their centre ridge moves outward as the
	# thigh widens, finishing with an angular point on the last plate.
	var axis := sign_x * 0.71
	var span := 0.79
	for i in 5:
		var y := -197 + i * 46
		var x := 122 - i * 3
		var z := 142 - i
		var drop := 28.0 if i == 0 else 9.0
		var lap := func(p: Vector3, t: float, _row: int) -> Vector3:
			var u := (t - axis) / span
			var ridge := 1.0 - absf(u)
			p.y -= drop * ridge * (1.0 - smoothstep(y+15, y+61, p.y)) + 9 * sign_x * u
			p.z += 4 * ridge + 2 * pow(ridge, 12)
			return p
		_shell(STEEL, [[y-3, x-5, z-5, 17, 0.36], [y, x, z, 17], [y+16, x, z, 17],
				[y+46, x-6, z-6, 17, 0.81], [y+62, x-12, z-12, 17, 0.4]],
				16, 0, axis-span, axis+span, lap)
		_leg_trim(y, x, z, 17, axis-span, axis+span, lap, 16)
		for a in [axis-span+0.09, axis+span-0.09]:
			_stud(lap.call(Vector3((x+1)*sin(a), y+8, 17+(z+1)*cos(a)), a, 0), 3.9)
	_bind(upper)
	frame = base
	# Peaked cuisse. The securing strap runs behind the plate at the thigh.
	var thigh := func(p: Vector3, t: float, _i: int) -> Vector3:
		p.y += smoothstep(-262, -198, p.y) * (29 * sign_x * sin(t) + 8 * cos(t))
		p.z += 4 * pow(maxf(0, cos(t)), 42)
		return p
	_shell(STEEL, [[-389, 64, 74, 0, 0.42], [-342, 72, 83, 4], [-269, 85, 96, 11],
			[-208, 94, 110, 17], [-195, 95, 112, 17], [-190, 90, 106, 17, 0.42]],
			32, 0, -PI, PI, thigh)
	_leg_trim(-207, 95, 112, 17, -PI, PI, thigh, 32)
	_shell(HIDE, [[-324, 75, 86, 6, 0.4], [-321, 81, 91, 6], [-302, 84, 94, 8],
			[-299, 79, 90, 8, 0.45]], 18, 0, 1.24, TAU-1.24)
	_stud(Vector3(sign_x*81, -312, 24), 4)
	_bind(upper, lower, func(p: Vector3) -> float: return 1.0 - smoothstep(465, 610, p.y))
	frame = base
	_shell(MAIL, [[-530, 56, 58, 0, 0.48], [-468, 66, 71, 0], [-425, 70, 75, 0],
			[-383, 67, 76, 0], [-341, 61, 69, 0, 0.55]], 20)
	# The two chevron lames articulate above and below the domed poleyn.
	for direction in [-1, 1]:
		var y: int = -423 + direction * 62
		var chevron := func(p: Vector3, t: float, _i: int) -> Vector3:
			p.y += direction * 32 * maxf(0, 1.0 - absf(t)*0.87)
			return p
		_shell(STEEL, [[y-21, 75, 84, 2, 0.42], [y-16, 80, 91, 4],
				[y+16, 80, 91, 4], [y+21, 75, 84, 2, 0.46]], 24, 0, -1.95, 1.95, chevron)
		_leg_trim(y-6+direction*10, 80, 91, 4, -1.95, 1.95, chevron, 24)
		for a in [-1.28, 1.28]:
			_stud(Vector3(81*sin(a), y+direction*10, 4+92*cos(a)), 4)
	# Radiating ridges on the knee fan converge at the central boss.
	var fan := func(p: Vector3, t: float, _i: int) -> Vector3:
		var h := (p.y + 423.0) / 48.0
		var wing := pow(maxf(0.0, sign_x * sin(t)), 5)
		p.x += sign_x * wing * (22 - 14 * h*h)
		p.y += h * (28 * maxf(0.0, 1.0 - absf(t)) + 9 * wing)
		var angle := t / (0.6 + 0.4 * absf(h))
		var spoke := pow(0.5 + 0.5 * cos(16.4 * angle), 3) * sin(absf(h) * PI)
		p.z += (spoke * 10 + 6 * pow(maxf(0, cos(t)), 32)) * maxf(0, cos(t))
		return p
	_shell(STEEL, [[-471, 75, 86, 3, 0.36], [-467, 81, 94, 5], [-454, 85, 99, 6], [-445, 86, 101, 7],
			[-436, 88, 104, 8], [-423, 88, 106, 9], [-410, 88, 104, 8],
			[-401, 86, 101, 7], [-392, 85, 99, 6], [-379, 81, 94, 5], [-375, 75, 86, 3, 0.36]],
			60, 0, -1.92, 1.92, fan)
	for a in [-1.25, 1.25]:
		_stud(fan.call(Vector3(88*sin(a), -423, 9+106*cos(a)), a, 0), 5)
	_bind(lower)
	frame = _limb(lower)
	_shell(STEEL, [[-282, 46, 56, -10, 0.47], [-227, 56, 66, -11],
			[-169, 65, 76, -10], [-122, 68, 79, -6], [-81, 68, 76, -1],
			[-49, 59, 66, 1, 0.36]], 32, 0, -PI, PI, _shin_ridge)
	_shell(HIDE, [[-148, 67, 78, -9, 0.4], [-145, 71, 82, -9],
			[-127, 72, 83, -7], [-124, 68, 79, -7, 0.4]], 16, 0, 1.31, TAU-1.31)
	_stud(Vector3(69*sign_x, -136, 5), 4)


func _shin_ridge(p: Vector3, t: float, _i: int) -> Vector3:
	p.z += 7.0 * pow(maxf(0.0, cos(t)), 34)
	return p


func _boot(side: String) -> void:
	_bind(side + "LowerLeg")
	frame = _limb(side + "LowerLeg")
	_shell(HIDE, [[-473, 44, 59, 0, 0.48], [-421, 46, 57, 0], [-356, 40, 53, -7],
			[-283, 49, 58, -10], [-235, 57, 67, -14], [-183, 59, 69, -11, 0.52]], 20)
	var arch := func(p: Vector3, t: float, i: int) -> Vector3:
		p = _shin_ridge(p, t, i)
		p.y += 24 * maxf(0, 1.0 - absf(t)) * (1.0 - smoothstep(-396, -330, p.y))
		return p
	_shell(STEEL, [[-421, 44, 60, -2, 0.45], [-417, 52, 67, -2],
			[-386, 48, 63, -4], [-342, 44, 57, -9], [-289, 52, 64, -11],
			[-225, 62, 74, -11], [-183, 62, 71, -10], [-177, 59, 68, -10, 0.61]],
			32, 0, -PI, PI, arch)
	_leg_trim(-417, 52, 67, -2, -PI, PI, arch, 32)
	_bind(side + "Foot")
	var x := PlayerRig.bone_head(side + "Foot").x * 1000
	frame.origin = Vector3(x, 0, 0)
	_shell(GUNMETAL, [[16, 55, 78, 6, 0.48], [59, 58, 84, 10], [103, 54, 70, 6],
			[134, 48, 60, -1, 0.48], [138, 41, 49, -1, 0.38]], 24)
	_shell(HIDE, [[65, 58, 84, 9, 0.58], [68, 62, 87, 9], [85, 60, 82, 9],
			[88, 56, 80, 9, 0.67]], 20, 0, 0.86, TAU-0.86)
	_stud(Vector3(61*signf(x), 77, 11), 4.8)
	# Welt narrows towards the tip and is inset below the overlapping toe.
	var taper := func(p: Vector3, t: float, _i: int) -> Vector3:
		p.x *= 0.91 + 0.16 * cos(t) - 0.46 * pow(maxf(0, cos(t)), 5)
		return p
	_shell(LINING, [[0, 1, 2, 94], [2, 65, 168, 94], [13, 66, 169, 94],
			[19, 62, 165, 94, 0.7]], 28, 0, -PI, PI, taper)
	_shell(HIDE, [[13, 64, 166, 94], [23, 59, 161, 94], [48, 51, 116, 49],
			[80, 44, 84, 28], [100, 38, 68, 16, 0.5]], 24, 0, -PI, PI, taper)
	# Sweep transverse lames from the pointed toe back up the instep.
	frame = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(x, 0, 0))
	var widths := [4, 30, 47, 58, 63, 64, 62, 60, 54]
	var heights := [10, 31, 42, 49, 57, 66, 80, 104, 127]
	for i in 8:
		var y := -266 + i * 27
		var w: float = widths[i]
		var h: float = heights[i]
		var next_w: float = widths[i+1]
		var next_h: float = heights[i+1]
		_shell(STEEL, [[y-3, maxf(w-4, 1), h-6, 16, 0.37], [y, w, h, 16],
				[y+7, lerpf(w, next_w, 0.35), lerpf(h, next_h, 0.37), 16],
				[y+31, next_w-2, next_h-3, 16, 0.44]], 16, 0, -1.64, 1.64,
				func(p: Vector3, t: float, _row: int) -> Vector3:
					p.z += 3 * pow(maxf(0, cos(t)), 20)
					return p)
		if i > 0:
			_shell(GOLD if i in [1, 6] else ETCHED, [[y-1, w-1, h-1, 16, 0.5],
					[y+1, w+2, h+2, 16], [y+4, w, h, 16, 0.61]], 16, 0, -1.6, 1.6)
		if i in [2, 4, 6]:
			for s in [-1, 1]:
				_stud(Vector3(s*w, y+7, 28), 3.1)
