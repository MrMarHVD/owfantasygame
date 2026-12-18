extends SceneTree
## Bakes the Sunward harness. Use godot --headless -s res://tools/clothing/bake_knight.gd
## Profiles are in millimetres in player rest space. Each piece uses a single
## skinned surface with a finish index, local occlusion and UV in millimetres.

enum { STEEL, GOLD, LINING, BLUE, MAIL, HIDE, GUNMETAL, ENAMEL }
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
			colors.append(Color(finish / 10.0, r[4] if r.size() > 4 else 1.0, 0))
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


func _rivets(y: float, x: float, z: float, center: float, count: int, size := 4.0) -> void:
	for i in count:
		var t := (i + 0.5) * TAU / count
		_stud(Vector3(x * sin(t), y, center + z * cos(t)), size)


## A twelve-ray, copper-gilt sunburst over a blue enamel boss.
func _badge(origin: Vector3, radius: float, outward: Vector3, tilt := 0.0) -> void:
	var old := frame
	var right := Vector3.UP.cross(outward).normalized()
	frame = frame * Transform3D(Basis(right, outward, right.cross(outward)), origin)
	frame = frame.rotated_local(Vector3.RIGHT, tilt)
	var s := radius
	_shell(GOLD, [[-s * 0.16, s, s, 0, 0.57], [s * 0.01, s, s, 0], [s * 0.13, s * 0.6, s * 0.6, 0],
			[s * 0.16, s * 0.005, s * 0.005, 0]], 48, 0, -PI, PI,
			func(p: Vector3, t: float, _i: int) -> Vector3:
				var width := 0.57 + 0.43 * pow(maxf(0, cos(t * 12)), 2.0)
				return Vector3(p.x * width, p.y, p.z * width))
	_roll(s * 0.15, s * 0.39, s * 0.39, 0, s * 0.063)
	_shell(ENAMEL, [[s * 0.12, s * 0.37, s * 0.37, 0, 0.48], [s * 0.23, s * 0.25, s * 0.25, 0],
			[s * 0.26, 0.1, 0.1, 0]], 12)
	frame = old


func _helm() -> void:
	_bind("Head")
	# The brow flares above the eyes. The keel peaks just behind the forehead.
	var comb := func(p: Vector3, t: float, i: int) -> Vector3:
		p.y += pow(absf(cos(t)), 48) * [0, 1, 6, 11, 13, 14, 14, 14][i]
		return p
	var crown := [[1714, 104, 119, 55, 0.45], [1722, 107, 126, 55, 0.9, 1],
			[1735, 106, 121, 54, 1, 2], [1758, 95, 108, 50, 1, 2], [1782, 79, 92, 46, 1, 3],
			[1801, 56, 65, 44, 1, 2], [1812, 29, 38, 44], [1816, 0.5, 1, 44]]
	_shell(STEEL, crown, 64, 12, -PI, PI, comb)
	# A narrow ridge of brass climbs the comb from both ends.
	for arc in [0.0, PI]:
		_shell(GOLD, crown, 4, 12, arc - 0.038, arc + 0.038,
				func(p: Vector3, t: float, i: int) -> Vector3:
					p = comb.call(p, t, i)
					var ridge := cos((t - arc) * PI / 0.076)
					p.y += ridge * 2.1 + 0.4
					p.z += cos(t) * (ridge * 1.8 + 0.5)
					return p)
	_roll(1719, 106, 125, 55, 4.0)
	_roll(1730, 107, 124, 55, 1.7)
	_rivets(1725, 107, 125, 55, 18, 3.3)
	_badge(Vector3(0, 1739, 177), 23, FORWARD, 0.35)
	# Avoid the eyes while covering temple, ear and jaw. The back of the
	# sallet extends into a tail above the articulated neck lames.
	var edge := 0.83
	var flare := func(p: Vector3, t: float, i: int) -> Vector3:
		if i < 4:
			p.y += maxf(0.0, -cos(t)) * [32, 32, 29, 10][i]
			p.z -= maxf(0.0, -cos(t)) * [42, 39, 20, 0][i]
		return p
	var cheeks := [[1560, 80, 105, 46, 0.45], [1565, 87, 114, 46], [1598, 93, 119, 49, 1, 2],
			[1647, 106, 122, 49, 1, 2], [1688, 107, 121, 51, 1, 1], [1724, 103, 115, 53, 0.6]]
	_shell(STEEL, cheeks, 48, 12, edge, TAU - edge, flare)
	for border in [edge, TAU - edge]:
		_shell(GOLD, cheeks, 4, 12, border - 0.012, border + 0.012,
				func(p: Vector3, t: float, i: int) -> Vector3:
					var lip := 1.7 + cos((t - border) * PI / 0.024)
					return p + Vector3(sin(t), 0, cos(t)) * lip)
	_roll(1566, 87, 115, 46, 3, GOLD, edge, TAU - edge,
			func(p: Vector3, t: float, _i: int) -> Vector3:
				return p + Vector3(0, 32, -39) * maxf(0, -cos(t)))
	for sign_x in [-1, 1]:
		var side: Vector3 = Vector3.RIGHT * sign_x
		_badge(side * 105 + Vector3(0, 1681, 55), 20, side)
		for y in [1602, 1618, 1634]:
			_stud(Vector3(sign_x * (78 + (y - 1602) * 0.26), y, 116), 4.3, LINING)
	# Narrow, telescoping nape guard sits beneath the helmet tail.
	_shell(GUNMETAL, [[1570, 85, 110, 17, 0.58], [1574, 85, 114, 17],
			[1610, 84, 99, 31, 0.63], [1635, 80, 95, 38, 0.4]], 28, 0, 1.83, TAU - 1.83)
	_roll(1574, 85, 114, 17, 2.7, GOLD, 1.83, TAU - 1.83)


func _cuirass() -> void:
	# Belly lames overlap the fauld, ending under a wide belt.
	_bind("Hips", "Spine", func(p: Vector3) -> float: return smoothstep(1000, 1160, p.y))
	_shell(BLUE, [[967, 184, 131, 23, 0.35], [984, 188, 137, 23, 0.65, 4],
			[1042, 162, 117, 21, 0.6, 5], [1125, 155, 119, 20, 0.7, 3], [1180, 148, 120, 20, 0.4]], 48, 16)
	for i in 3:
		var y := 984 + i * 34
		var x := 213 - i * 12
		var z := 164 - i * 9
		_shell(STEEL, [[y, x - 4, z - 4, 22, 0.35], [y + 4, x, z, 22, 1, 2],
				[y + 18, x - 4, z - 4, 22, 0.9, 3], [y + 46, x - 20, z - 15, 22, 0.4]], 48, 16)
		_roll(y + 5, x, z, 22, 2.4, GOLD if not i else GUNMETAL)
	_roll(1073, 185, 143, 20, 4, GUNMETAL)
	_shell(HIDE, [[1078, 174, 137, 20, 0.38], [1083, 181, 143, 20],
			[1128, 174, 139, 20], [1132, 167, 135, 20, 0.72]], 40)
	_roll(1085, 181, 143, 20, 1.6)
	_roll(1125, 175, 139, 20, 1.6)
	_rivets(1105, 178, 141, 20, 20, 5)
	_badge(Vector3(0, 1106, 161), 35, FORWARD)
	_bind("Spine", "Chest", func(p: Vector3) -> float: return smoothstep(1120, 1250, p.y))
	# Pointed belly reinforcement, the fluting fans upwards from the waist.
	# Close the hollow under the sliding plates when the chest twists.
	_shell(LINING, [[1085, 142, 108, 19], [1162, 147, 110, 19], [1230, 151, 116, 17],
			[1290, 143, 107, 18]])
	var peak := func(p: Vector3, t: float, i: int) -> Vector3:
		var keel := pow(maxf(0, cos(t)), 28)
		p.y += (keel * 44 + 28 * cos(2 * t)) * [0, 0, 0.5, 1.0, 1.0][i]
		p.z += keel * [0, 5, 12, 14, 13][i]
		return p
	_shell(STEEL, [[1112, 163, 127, 20, 0.55], [1145, 169, 138, 21, 0.75, 3],
			[1194, 178, 149, 25, 1, 5], [1229, 187, 152, 29, 1, 5], [1235, 164, 136, 25, 0.55, 3]],
			80, 20, -PI, PI, peak)
	_roll(1230, 187, 155, 29, 3.1, GOLD, -PI, PI,
			func(p: Vector3, t: float, _i: int) -> Vector3: return peak.call(p, t, 3))
	_bind("Chest", "UpperChest", func(p: Vector3) -> float: return smoothstep(1250, 1430, p.y))
	_shell(STEEL, [[1125, 142, 110, 19, 0.4], [1200, 164, 133, 19, 0.55],
			[1260, 190, 148, 25, 0.87, 4], [1320, 205, 157, 29, 1, 6], [1362, 211, 149, 28, 1, 6],
			[1419, 217, 132, 25, 1, 4], [1461, 207, 109, 20, 1, 3], [1496, 164, 89, 16],
			[1516, 94, 82, 18, 0.52]], 80, 20, -PI, PI,
			func(p: Vector3, t: float, i: int) -> Vector3:
				p.z += pow(maxf(0, cos(t)), 36) * [0, 0, 4, 11, 15, 11, 8, 5, 0][i]
				return p)
	_badge(Vector3(0, 1380, 193), 50, FORWARD, 0.32)
	_badge(Vector3(0, 1370, -125), 39, -FORWARD, -0.26)
	# Bluing under the collar and a twisted silk roll.
	_bind("UpperChest", "Neck", func(p: Vector3) -> float: return smoothstep(1500, 1630, p.y))
	_shell(MAIL, [[1460, 123, 96, 21, 0.5], [1510, 99, 90, 21], [1568, 80, 76, 25, 0.7],
			[1610, 66, 63, 35, 0.4]], 32)
	var collar := func(p: Vector3, t: float, _i: int) -> Vector3:
		p.y -= 31 * pow(maxf(cos(t), 0.0), 6.0)
		return p
	_shell(GUNMETAL, [[1459, 178, 139, 25, 0.36], [1465, 182, 143, 25],
			[1506, 145, 122, 25, 1, 3], [1542, 117, 105, 26, 0.65]], 48, 16, -PI, PI, collar)
	_roll(1467, 182, 143, 25, 3.6, GOLD, -PI, PI, collar)
	_roll(1483, 159, 130, 25, 1.5, GOLD, -PI, PI, collar)
	_shell(BLUE, [[1525, 103, 103, 26, 0.4], [1530, 126, 112, 26, 0.63, 3],
			[1549, 128, 113, 26, 1, 5], [1562, 99, 94, 28, 0.88, 2], [1566, 80, 81, 28, 0.6]], 48, 15, -PI, PI,
			func(p: Vector3, t: float, i: int) -> Vector3:
				p = collar.call(p, t, i)
				p.y += 6 * sin(t * 3.0)
				return p)


## Local Y points up the limb and zero is at the proximal joint.
func _limb(bone: String) -> Transform3D:
	var axis := PlayerRig.bone_head(bone) - PlayerRig.bone_tail(bone)
	var y := axis.normalized()
	var x := y.cross(FORWARD).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), PlayerRig.bone_head(bone) * 1000)


func _arm(side: String) -> void:
	var sign_x := 1.0 if side == "Left" else -1.0
	var upper := side + "UpperArm"
	var lower := side + "LowerArm"
	var shoulder := side + "Shoulder"
	var base := _limb(upper)
	_bind(upper, lower, func(p: Vector3) -> float:
		return smoothstep(218, 317, -(base.affine_inverse() * p).y))
	frame = base
	_shell(MAIL, [[-347, 42, 43, 0, 0.35], [-298, 53, 52, 0, 0.6], [-267, 57, 59, 0],
			[-227, 58, 61, 0], [-135, 57, 61, 0], [-60, 69, 74, 0], [-20, 75, 80, 0], [30, 64, 64, 0, 0.5]])
	# Rerebrace and winged couter.
	_bind(upper)
	frame = base
	_shell(STEEL, [[-232, 53, 56, 0, 0.55], [-225, 60, 65, 0, 1, 2], [-171, 63, 73, 0, 1, 4],
			[-114, 64, 77, 0, 1, 3], [-75, 61, 71, 0, 0.4]], 32, 8)
	_roll(-221, 61, 66, 0, 2.7)
	_bind(upper, lower, func(_p: Vector3) -> float: return 0.51)
	frame = base
	var angle := PI * 0.5 * sign_x
	_shell(GUNMETAL, [[-335, 53, 55, 0, 0.45], [-308, 68, 63, 0, 1, 4], [-270, 84, 68, 0, 1, 6],
			[-224, 72, 67, 0, 1, 3], [-200, 57, 59, 0, 0.55]], 24, 8, angle - 1.76, angle + 1.76,
			func(p: Vector3, t: float, i: int) -> Vector3:
				p.y += (1.0 - cos(t - angle)) * [29, 21, 0, -20, -29][i]
				return p)
	_badge(Vector3(86 * sign_x, -270, 0), 24, Vector3.RIGHT * sign_x)
	# Polished vambrace. Cuff curls out over the wrist.
	_bind(lower)
	frame = _limb(lower)
	_shell(STEEL, [[-270, 38, 45, 0, 0.53], [-254, 44, 47, 0], [-198, 42, 46, 0, 1, 2],
			[-128, 51, 56, 0, 1, 4], [-79, 57, 62, 0, 1, 4], [-42, 57, 61, 0, 1, 2], [-22, 49, 48, 0, 0.4]], 40, 10)
	_roll(-53, 58, 62, 0, 3)
	_rivets(-68, 59, 64, 0, 8, 3.5)
	_shell(GUNMETAL, [[-288, 50, 52, 0, 0.5], [-283, 53, 55, 0], [-236, 49, 54, 0, 1, 2],
			[-209, 43, 48, 0, 0.6]], 32, 8)
	_roll(-281, 53, 55, 0, 3.2)
	_shell(HIDE, [[-288, 22, 28, 0, 0.4], [-284, 37, 39, 0, 0.78], [-282, 51, 53, 0, 0.55],
			[-245, 45, 51, 0, 0.64]])
	_roll(-222, 47, 52, 0, 2.1)
	_rivets(-241, 50, 55, 0, 8)
	# Three sliding lames under the forged shoulder cap. Blend the crown
	# into the clavicle so it stays upright as the arm crosses the body.
	_bind(upper, shoulder, func(p: Vector3) -> float:
		return smoothstep(-153, 60, (base.affine_inverse() * p).y) * 0.69)
	frame = base
	for i in 3:
		var y := -164 + i * 33
		var x := 77 + i * 9
		var z := 84 + i * 9
		_shell(STEEL, [[y, x - 4, z - 4, 0, 0.46], [y + 4, x, z, 0, 1, 3], [y + 21, x, z, 0, 1, 3],
				[y + 49, x - 4, z - 3, 0, 0.52]], 32, 10, angle - 2.0, angle + 2.0)
		_roll(y + 6, x + 1, z + 1, 0, 2.8, GOLD if i==0 else GUNMETAL, angle - 2.0, angle + 2.0)
		for a in [-1.32, 1.32]:
			_stud(Vector3((x + 2) * sin(angle + a), y + 16, (z + 2) * cos(angle + a)))
	_shell(STEEL, [[-76, 85, 91, 0, 0.35], [-66, 103, 111, 0, 0.85, 4], [-24, 107, 118, 0, 1, 6],
			[19, 105, 114, 0, 1, 6], [55, 91, 103, 0, 1, 5], [79, 67, 81, 0, 1, 4],
			[96, 36, 43, 0, 1, 2], [103, 1, 1, 0]], 48, 12)
	_roll(-61, 106, 114, 0, 4)
	_roll(-47, 109, 118, 0, 1.8)
	_rivets(-37, 111, 120, 0, 14)
	_badge(Vector3(111 * sign_x, 7, 0), 40, Vector3.RIGHT * sign_x)


func _fauld() -> void:
	_bind("Hips")
	_shell(MAIL, [[866, 27, 58, 22, 0.46], [884, 126, 96, 22], [918, 159, 115, 19],
			[967, 183, 133, 19, 0.78], [1002, 184, 134, 18], [1036, 161, 116, 18, 0.4]], 36)
	_shell(HIDE, [[1015, 170, 125, 18, 0.54], [1021, 175, 129, 18], [1047, 171, 127, 18],
			[1052, 176, 137, 18, 0.54]], 36)
	_roll(1042, 171, 127, 18, 2.3)


func _leg(side: String) -> void:
	var sign_x := 1.0 if side == "Left" else -1.0
	var upper := side + "UpperLeg"
	var lower := side + "LowerLeg"
	var base := _limb(upper)
	_bind(upper, "Hips", func(p: Vector3) -> float: return smoothstep(875, 1000, p.y))
	frame = base
	# Padded cuisses and short split waist skirt.
	_shell(MAIL, [[-252, 75, 88, 16, 0.37], [-168, 87, 97, 22], [-74, 94, 117, 20],
			[-14, 90, 118, 20], [42, 78, 107, 20, 0.5], [64, 59, 70, 20, 0.45]], 32)
	var edge := -0.87 * sign_x
	var tail := 3.8 * sign_x
	var drape := func(p: Vector3, t: float, i: int) -> Vector3:
		p.y += (20.0 * sin(t * 2.0) * sign_x + 6.0 * cos(t * 6)) * [1.0, 1.0, 1.0, 0.5, 0.0, 0.0][i]
		return p
	_shell(BLUE, [[-233, 104, 124, 19, 0.33], [-224, 109, 128, 19, 1, 7], [-205, 108, 128, 19, 1, 7],
			[-111, 111, 141, 19, 1, 6], [-34, 113, 149, 19, 0.68, 4], [45, 83, 115, 19, 0.44, 3]],
			32, 12, minf(edge, tail), maxf(edge, tail), drape)
	_roll(-218, 116, 135, 19, 3.5, GOLD, minf(edge, tail), maxf(edge, tail), drape)
	for i in 3:
		var y := -153 + 47 * i
		var x := 125 - 2 * i
		var z := 157 + i
		var span := 0.90
		var axis := sign_x * 0.46
		_shell(STEEL, [[y - 4, x - 3, z - 3, 18, 0.45], [y, x, z, 18, 1, 3], [y + 20, x, z + 3, 18, 1, 5],
				[y + 62, x - 4 - 5 * i, z + 3 - 4 * i, 18, 0.5, 3]], 20, 16, axis - span, axis + span)
		_roll(y + 4, x + 3, z + 4, 18, 2.8, GOLD, axis - span, axis + span)
		for a in [axis - 0.66, axis + 0.66]:
			_stud(Vector3((x + 3) * sin(a), y + 17, 18 + (z + 4) * cos(a)), 4.8)
	# Cuisse shell, hoop and leather tie.
	_bind(upper)
	frame = base
	_shell(STEEL, [[-374, 66, 73, 0, 0.52], [-344, 71, 84, 3, 1, 3], [-266, 87, 101, 13, 1, 5],
			[-199, 96, 111, 19, 1, 5], [-124, 95, 112, 21, 0.7, 3], [-98, 87, 105, 21, 0.43]], 48, 12)
	_roll(-347, 74, 86, 3, 3.2)
	_shell(HIDE, [[-316, 84, 96, 8, 0.43], [-311, 89, 100, 8], [-287, 94, 107, 11], [-283, 90, 103, 11, 0.5]], 32)
	_rivets(-302, 92, 104, 9, 10)
	_bind(upper, lower, func(p: Vector3) -> float: return 1.0 - smoothstep(465, 610, p.y))
	frame = base
	_shell(MAIL, [[-505, 56, 58, 0, 0.48], [-468, 66, 71, 0], [-425, 70, 75, 0],
			[-383, 67, 76, 0], [-348, 61, 69, 0, 0.55]])
	# The poleyn flares into a wing over the outer knee.
	var wing := func(p: Vector3, t: float, i: int) -> Vector3:
		var stretch := pow(maxf(0.0, sign_x * sin(t)), 4)
		p.x += sign_x * stretch * [5, 12, 19, 23, 16, 10, 4][i]
		p.y += stretch * [-13, -12, -10, 0, 15, 19, 20][i]
		return p
	_shell(GUNMETAL, [[-495, 59, 83, 2, 0.49], [-481, 73, 88, 5], [-449, 81, 92, 8, 1, 5],
			[-423, 82, 97, 9, 1, 5], [-402, 81, 95, 7, 1, 5], [-371, 74, 90, 3], [-360, 66, 82, 0, 0.53]],
			32, 10, -1.95, 1.95, wing)
	_roll(-481, 73, 88, 5, 3, GOLD, -1.94, 1.94, func(p: Vector3, t: float, _i: int) -> Vector3:
		return wing.call(p, t, 1))
	_roll(-371, 74, 90, 3, 3, GOLD, -1.94, 1.94, func(p: Vector3, t: float, _i: int) -> Vector3:
		return wing.call(p, t, 5))
	_badge(Vector3(105 * sign_x, -423, 7), 28, Vector3.RIGHT * sign_x)
	# Raised fan on the face of the knee, separate from the outer wing.
	var fan := func(p: Vector3, t: float, i: int) -> Vector3:
		p.y += 16 * pow(cos(t), 8.0) * [-1.0, -1.0, 0.0, 1.0, 1.0][i]
		return p
	_shell(STEEL, [[-461, 84, 99, 11, 0.5], [-457, 88, 103, 11, 1, 4], [-425, 95, 110, 10, 1, 6],
			[-393, 91, 103, 9, 1, 5], [-390, 85, 100, 8, 0.6]], 24, 14, -0.94, 0.94, fan)
	for a in [-0.81, 0.81]:
		_stud(Vector3(99 * sin(a), -423, 10 + 114 * cos(a)), 5.6)
	# Upper greave overlaps the stock boot slot at calf height.
	_bind(lower)
	frame = _limb(lower)
	_shell(STEEL, [[-274, 43, 51, -8, 0.48], [-235, 53, 63, -10, 0.7, 2], [-174, 66, 78, -11, 1, 4],
			[-114, 70, 80, -6, 1, 5], [-78, 68, 74, 0, 1, 4], [-35, 57, 64, 0, 0.5]], 40, 10)
	_roll(-105, 72, 83, -6, 3)
	_rivets(-129, 72, 82, -8, 10)


func _boot(side: String) -> void:
	var lower := side + "LowerLeg"
	_bind(lower)
	frame = _limb(lower)
	_shell(HIDE, [[-473, 44, 59, 0, 0.48], [-421, 49, 60, 0], [-356, 44, 58, -7],
			[-283, 54, 63, -10], [-235, 63, 75, -14], [-183, 73, 84, -11, 0.59]], 32)
	_shell(STEEL, [[-429, 45, 59, 0, 0.5], [-388, 48, 65, -3, 1, 3], [-343, 48, 62, -9, 1, 3],
			[-286, 56, 70, -11, 1, 4], [-221, 69, 81, -11, 1, 5], [-178, 75, 88, -10, 1, 5],
			[-171, 70, 83, -10, 0.63]], 40, 10)
	_roll(-182, 77, 91, -10, 3.8)
	_roll(-202, 74, 88, -11, 1.8, GUNMETAL)
	_rivets(-217, 73, 85, -11, 10)
	_roll(-395, 51, 67, -3, 3)
	_bind(side + "Foot")
	var x := PlayerRig.bone_head(side + "Foot").x * 1000
	frame.origin = Vector3(x, 0, 0)
	_shell(GUNMETAL, [[17, 61, 86, 11, 0.48], [65, 64, 93, 16], [111, 58, 75, 10],
			[138, 52, 66, -1, 0.48], [142, 43, 51, -1, 0.38]], 28)
	_roll(136, 53, 67, 1, 3)
	_badge(Vector3(63 * signf(x), 78, 13), 19, Vector3.RIGHT * signf(x))
	# Welt and sole, broader across the ball than at the heel.
	var taper := func(p: Vector3, t: float, _i: int) -> Vector3:
		p.x *= 0.92 + 0.23 * cos(t)
		return p
	_shell(LINING, [[0, 1, 2, 82], [2, 71, 159, 83], [14, 72, 160, 83],
			[19, 68, 155, 83, 0.7]], 32, 0, -PI, PI, taper)
	_shell(HIDE, [[13, 70, 155, 83], [25, 64, 148, 83], [53, 53, 119, 55],
			[84, 48, 89, 29], [101, 40, 71, 16, 0.5]], 32, 0, -PI, PI, taper)
	# Overlapping articulated sabaton plates swept from toe to ankle.
	frame = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(x, 0, 0))
	var widths := [16, 50, 67, 72, 71, 69, 65, 58]
	var heights := [23, 44, 56, 65, 77, 90, 104, 115]
	for i in 7:
		var y := -243 + i * 29
		var w: float = widths[i]
		var h: float = heights[i]
		var end_w: float = widths[i + 1]
		var end_h: float = heights[i + 1]
		_shell(STEEL, [[y - 4, 1 if i==0 else w - 4, 1 if i==0 else h - 5, 17, 0.48],
				[y, w, h, 17], [y + 14, lerpf(w, end_w, 0.65), lerpf(h, end_h, 0.68), 17, 1, 2],
				[y + 33, end_w - 2, end_h - 3, 17, 0.4]], 20, 8, -1.64, 1.64)
		_roll(y + 2, w + 1, h + 1, 17, 2.5, GOLD if i in [1, 5] else GUNMETAL, -1.58, 1.58)
		if i > 0:
			for sign_x in [-1, 1]:
				_stud(Vector3(sign_x * (w + 0.5), y + 12, 29), 3.4)
