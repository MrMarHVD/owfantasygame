extends SceneTree
## Lamellar harness fitted to the baked player, in metre-scale rest coordinates.
## godot --headless -s tools/clothing/bake_rust_armor.gd
##
## Rigid iron pieces follow one bone each. Soft materials bridge hinges.
## All four pieces share one shader and each takes one draw per pass.

enum { IRON, BRASS, HIDE, RED, BLACK }
const DIR := "res://assets/models/clothing/rust/"
const FINISH := preload(DIR + "patina.tres")
var rng := RandomNumberGenerator.new()
var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var frame := Transform3D.IDENTITY
var bone := 0
var secondary := -1
var blend := Vector2.ZERO
var blend_axis := Vector3.UP


func _initialize() -> void:
	rng.seed = 9297
	_helm()
	_write("Helm")
	_harness()
	_write("Harness")
	_waist()
	for s in [-1, 1]:
		_leg(s)
	_write("Tassets")
	for s in [-1, 1]:
		_boot(s)
	_write("Boots")
	quit()


func _write(label: String, directory := DIR, finish := FINISH) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var projection := PackedFloat32Array()
	for i in verts.size():
		var p := verts[i]
		var n := normals[i]
		assert(n.is_normalized())
		uv.append(Vector2(p.x, p.y))
		uv2.append(Vector2(p.z, 0))
		projection.append_array([n.x, n.y, n.z])
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_CUSTOM0] = projection
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, finish, label,
			Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	importer.generate_lods(26, 65, [])
	var mesh := importer.get_mesh()
	mesh.resource_name = label
	var error := ResourceSaver.save(mesh, directory + label.to_lower() + ".res", ResourceSaver.FLAG_COMPRESS)
	assert(error == OK)
	print(label, " triangles ", indices.size()/3, " LODs ", importer.get_surface_lod_count(0))
	verts.clear()
	normals.clear()
	colors.clear()
	indices.clear()
	bones.clear()
	weights.clear()


func _bind(joint: String, centre := Vector3.ZERO, basis := Basis.IDENTITY) -> void:
	bone = PlayerRig.BONE_ORDER.find(joint)
	assert(bone >= 0)
	secondary = -1
	frame = Transform3D(basis, centre)


func _bridge(joint: String, start: float, end: float, axis := Vector3.UP) -> void:
	secondary = PlayerRig.BONE_ORDER.find(joint)
	assert(secondary >= 0)
	blend = Vector2(start, end)
	blend_axis = axis


## Profile points are [height, half width, half depth, edge wear, occlusion, forward offset].
## Profiles wind up from the bottom edge. Give cut-outs a hand-shaped outline with warp.
func _shell(kind: int, rows: Array, sides := 20, start := -PI, arc := TAU,
		warp := Callable()) -> void:
	var span := sides + 1
	var start_index := verts.size()
	var tint := rng.randf_range(0.15, 0.85)
	var full := is_equal_approx(arc, TAU)
	for j in rows.size():
		var row: Array = rows[j]
		for i in span:
			var u := float(i) / sides
			var a := start + arc * u
			var p := Vector3(row[1]*sin(a), row[0], row[2]*cos(a))
			if row.size() > 5:
				p.z += row[5]
			if warp.is_valid():
				p = warp.call(p, a, u, j)
			var wear: float = row[3] if row.size() > 3 else 0.0
			if not full and (i == 0 or i == sides):
				wear = maxf(wear, 0.42)
			var world := frame * p
			var w := 0.0
			if secondary >= 0:
				w = smoothstep(0.0, 1.0, inverse_lerp(blend.x, blend.y, world.dot(blend_axis)))
			verts.append(world)
			colors.append(Color(kind / 4.0, wear, row[4] if row.size() > 4 else 1.0, tint))
			bones.append_array([bone, maxi(0, secondary), 0, 0])
			weights.append_array([1.0-w, w, 0.0, 0.0])
	for j in rows.size():
		for i in span:
			var k := start_index + j * span + i
			var left := k - 1 if i > 0 else (k + sides - 1 if full else k)
			var right := k + 1 if i < sides else (k - sides + 1 if full else k)
			var across := verts[right] - verts[left]
			var along := verts[k + span if j+1 < rows.size() else k] - verts[k - span if j > 0 else k]
			var n := across.cross(along).normalized()
			normals.append(n if n.length_squared() > 0.9 else Vector3.UP)
			if j > 0 and i > 0:
				indices.append_array([k-span-1, k-1, k, k-span-1, k, k-span])


func _band(kind: int, y: float, x: float, z: float, height: float, sides := 20,
		start := -PI, arc := TAU, warp := Callable()) -> void:
	var d := minf(0.003, height * 0.23)
	_shell(kind, [[y, x-d, z-d, 0.0, 0.43], [y+d, x, z, 0.83],
			[y+height-d, x, z, 0.18], [y+height, x-d, z-d, 0.68]], sides, start, arc, warp)


## A circular fitting with an embossed rim and a raised centre.
func _boss(pos: Vector3, axis: Vector3, r: float, kind := BRASS, stud := false) -> void:
	var original := frame
	var y := axis.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.BACK).normalized()
	frame *= Transform3D(Basis(x, y, x.cross(y)), pos)
	frame.basis = frame.basis.scaled(Vector3.ONE*r)
	if stud or r < 0.012:
		_shell(kind, [[-0.33, 1, 1, 0, 0.4], [0.26, 0.9, 0.9, 0.95], [0.55, 0.035, 0.035, 0.4]], 7)
	else:
		_shell(kind, [[-0.20, 1, 1, 0, 0.5], [0.06, 1, 1, 0.74], [0.16, 0.88, 0.88, 0.92],
				[0.08, 0.76, 0.76, 0, 0.5], [0.10, 0.6, 0.6], [0.34, 0.45, 0.45, 0.6],
				[0.43, 0.02, 0.02, 0.78]], 20)
		for i in 12:
			var a := i * TAU / 12
			_boss(Vector3(0.725*sin(a), 0.085, 0.725*cos(a)), Vector3.UP, 0.078, BRASS, true)
	frame = original


func _stud_line(y: float, x: float, z: float, start: float, span: float, count: int, r := 0.005) -> void:
	for i in count:
		var a := start + span * (i+0.5) / count
		_boss(Vector3(sin(a)*x, y, cos(a)*z), Vector3(sin(a), 0, cos(a)), r)


func _helm() -> void:
	_bind("Head", Vector3(0, 0, 0.046))
	# A high, backward-swept cap, reinforced down eight forged seams.
	var dome := [[1.699, 0.107, 0.124], [1.732, 0.104, 0.122],
			[1.773, 0.093, 0.108], [1.802, 0.071, 0.086, 0, 1, -0.005],
			[1.842, 0.036, 0.042, 0.14, 1, -0.023], [1.865, 0.0004, 0.0004, 0.68, 1, -0.044]]
	_shell(IRON, dome, 40)
	for i in 8:
		_shell(BRASS if i % 2 == 0 else IRON, dome, 4, i*PI/4-0.044, 0.088, func(p: Vector3, a: float, u: float, j: int):
			return p + Vector3(sin(a), 0, cos(a)) * (0.002 + 0.004*sin(PI*u)) * (1-j*0.17))
	_band(HIDE, 1.699, 0.110, 0.129, 0.025, 40)
	_band(IRON, 1.702, 0.114, 0.133, 0.026, 40)
	_band(BRASS, 1.705, 0.115, 0.134, 0.006, 40)
	_stud_line(1.718, 0.114, 0.133, 0, TAU, 20, 0.005)
	_boss(Vector3(0, 1.729, 0.133), Vector3.BACK, 0.025)
	# Broken, splayed neck lames and long tapered cheek guards.
	for i in 4:
		var w := 0.12 - 0.004*i
		var h := 1.564 + i*0.035
		_shell(IRON, [[h, w, w+0.022, 0.82], [h+0.007, w, w+0.02],
				[h+0.047, w-0.007, w+0.01, 0.0, 0.48]], 24, 1.46, TAU-2.92,
				func(p, a, _u, _j): return p + Vector3.UP*(0.017*cos(a) + 0.004*sin(7*a)))
	for s in [-1, 1]:
		var a: float = s * 1.15
		_shell(IRON, [[1.580, 0.101, 0.115, 0.95], [1.604, 0.106, 0.123],
				[1.652, 0.111, 0.128], [1.704, 0.111, 0.131, 0, 0.56]], 8, a-0.344, 0.688,
				func(p, _angle, u, j): return p+Vector3.UP*absf(u-0.35)*0.02*(3-j))
		_boss(Vector3(s*0.104, 1.676, 0.048), Vector3(s, 0, 0.4), 0.017)
		_shell(BRASS, [[1.605, 0.106, 0.125, 0.76], [1.641, 0.113, 0.130],
				[1.702, 0.113, 0.134]], 3, a-0.322*s-0.019, 0.038)
		for j in 3:
			_boss(Vector3(s*0.102, 1.624 + j*0.013, 0.045), Vector3(s, 0, 0.43), 0.0035)
	_crest()


## The iron crest socket still holds a ragged bundle of oxblood horsehair.
func _crest() -> void:
	_bind("Head", Vector3(0, 1.844, 0.012))
	_shell(IRON, [[-0.021, 0.054, 0.064], [0.0, 0.036, 0.046, 0.43],
			[0.025, 0.021, 0.031], [0.043, 0.021, 0.030, 0.74]], 16)
	_band(BRASS, 0.026, 0.023, 0.033, 0.009, 16)
	for i in 13:
		var spread := (i-6.0)/6.0
		var length := rng.randf_range(0.71, 1.03)
		var bend := rng.randf_range(-0.012, 0.012)
		var twist := rng.randf_range(-0.03, 0.03)
		var tufts := [[0.030, 0.006, 0.012, 0, 0.4], [0.062, 0.011, 0.021, 0, 1, -0.012],
				[0.086, 0.012, 0.026, 0.03, 1, -0.081], [0.082, 0.008, 0.021, 0.07, 1, -0.155],
				[0.042, 0.006, 0.006, 0.10, 1, -0.204], [-0.055, 0.0003, 0.0003, 0.57, 1, -0.236]]
		_shell(RED if i % 3 else BLACK, tufts, 7, -PI, TAU,
				func(p: Vector3, a: float, _u, j):
					var t: float = j/5.0
					var drop := 1.15 if i % 3 == 0 else 0.93
					p.x += spread*(0.012+0.014*t) + bend*sin(t*PI) + t*t*twist
					p.y += (length-0.93)*t*0.22 + 0.014*cos(a)*sin(t*PI)
					p.y *= drop
					p.z *= length
					return p)


## Staggered rows of overlapping scales. A few lost plates and sheared corners
## break up the otherwise regular layout. Keep the crown of each plate polished.
func _scales(y: float, x: float, z: float, start: float, arc: float, count: int,
		height: float, missing := 0.0) -> void:
	var step := arc / count
	for i in count:
		if rng.randf() < missing:
			continue
		var mid := start + (i+0.5)*step
		var damage := rng.randf_range(0, height*0.24) if rng.randf() < 0.24 else 0.0
		var bottom := y + rng.randf_range(-0.003, 0.002)
		var file := [[bottom, x+0.008, z+0.008, 0.89, 0.8], [bottom+0.004, x+0.009, z+0.009, 0.37],
				[y+height*0.72, x+0.002, z+0.002], [y+height, x, z, 0, 0.45]]
		_shell(IRON, file, 4, mid-step*0.49, step*0.98, func(p, a, u, j):
			var fluting := 0.003 * sin(PI*u)
			var scallop := height*0.32*pow(absf(2*u-1), 2) + damage*maxf(0, u*3-2)
			return p + Vector3(sin(a)*fluting, scallop*maxf(0, 1-j*0.36), cos(a)*fluting))
		if i % 2 == 0:
			_boss(Vector3((x+0.007)*sin(mid), y+height*0.56, (z+0.007)*cos(mid)),
					Vector3(sin(mid), 0, cos(mid)), 0.0035)


func _harness() -> void:
	_bind("UpperChest", Vector3(0, 0, 0.033))
	_shell(HIDE, [[1.394, 0.213, 0.141, 0.79], [1.436, 0.214, 0.137],
			[1.501, 0.190, 0.105], [1.544, 0.078, 0.079]], 36)
	_scales(1.373, 0.22, 0.147, -PI, TAU, 28, 0.088, 0.09)
	_scales(1.420, 0.221, 0.148, -PI+0.112, TAU, 28, 0.068)
	_band(IRON, 1.456, 0.221, 0.143, 0.021, 36)
	_stud_line(1.466, 0.221, 0.143, 0, TAU, 24, 0.0045)
	# Wind several turns of cloth around the neck, with alternating bias.
	for i in 4:
		var h := 1.474 + 0.019*i
		var r := 0.212 - i*0.036
		var d := 0.169 - i*0.021
		_shell(RED, [[h, r-0.01, d-0.012, 0, 0.36], [h+0.008, r, d, 0.21],
				[h+0.018, r, d], [h+0.037, r-0.04, d-0.02, 0, 0.46]], 40,
				-PI, TAU, func(p, a, _u, _j):
					return p + Vector3.UP * (0.007*sin(a+i*0.88) + 0.002*sin(7*a+i) - 0.011*maxf(0, cos(a))))
	_boss(Vector3(-0.102, 1.484, 0.154), Vector3(-0.3, 0.24, 1), 0.027)
	# Split harness leaves gaps for the rib cage. The central plate carries the
	# same beaten sun emblem as the helmet and belt.
	_bind("Chest", Vector3(0, 0, 0.034))
	for offset in [0.0, PI]:
		# Tuck the ends of the straps under the girth as the chest twists.
		_bridge("Spine", 1.249, 1.155)
		for s in [-1, 1]:
			_shell(HIDE, [[1.136, 0.158, 0.100, 0, 0.37], [1.175, 0.192, 0.135], [1.262, 0.208, 0.144],
					[1.355, 0.221, 0.15], [1.445, 0.214, 0.136]], 6, offset-0.10, 0.20,
					func(p: Vector3, _a, _u, j): return p.rotated(Vector3.UP, s*[0.50, 0.44, 0.14, 0.25, 0.61][j]))
		_bridge("UpperChest", 1.29, 1.419)
		_shell(IRON, [[1.266, 0.174, 0.154, 0.8], [1.3, 0.2, 0.166, 0.21],
				[1.364, 0.205, 0.155], [1.412, 0.215, 0.145, 0, 0.64]], 12, offset-0.315, 0.63,
				func(p, _a, u, j): return p + Vector3.UP * absf(u-0.5) * 0.044*(3-j))
	_boss(Vector3(0, 1.337, 0.163), Vector3.BACK, 0.052)
	_boss(Vector3(0, 1.337, -0.163), Vector3.FORWARD, 0.039, IRON)
	_bind("Spine", Vector3(0, 0, 0.035))
	_bridge("Hips", 1.144, 1.04)
	_band(HIDE, 1.04, 0.177, 0.127, 0.124, 32)
	_scales(1.053, 0.176, 0.126, 0, TAU, 22, 0.074)
	_scales(1.101, 0.178, 0.127, 0.14, TAU, 22, 0.074, 0.07)
	_band(BRASS, 1.159, 0.183, 0.131, 0.008, 32)
	for s in [-1, 1]:
		_arm(s)


func _arm(s: int) -> void:
	var side := "Left" if s > 0 else "Right"
	var shoulder := side + "UpperArm"
	var elbow := side + "LowerArm"
	# Padded leather yoke under the articulated plates. Carry the outer edge
	# with the clavicle while the inner seam stays at the base of the neck.
	_bind(side + "Shoulder", Vector3(0.155*s, 1.450, 0.013))
	_bridge("UpperChest", 0.216, 0.08, Vector3.RIGHT*s)
	_shell(HIDE, [[-0.068, 0.072, 0.078, 0, 0.41], [-0.024, 0.122, 0.105],
			[0.028, 0.122, 0.114], [0.064, 0.113, 0.103, 0.2],
			[0.093, 0.089, 0.062], [0.107, 0.022, 0.018], [0.108, 0.001, 0.001]],
			24, -PI, TAU, func(p, _a, _u, _j):
				return p + Vector3.UP * (-s*p.x*0.22))
	# Y down the arm toward the shoulder, +Z forward. The left pauldron
	# carries a second, wider row of iron and a large copper boss.
	var y := -PlayerRig.rest_global(shoulder).basis.y
	var x := y.cross(Vector3.BACK).normalized()
	var basis := Basis(x, y, x.cross(y))
	_bind(shoulder, PlayerRig.bone_head(shoulder), basis)
	_shell(HIDE, [[-0.163, 0.074, 0.075, 0.5], [-0.12, 0.084, 0.094],
			[-0.021, 0.102, 0.114], [0.052, 0.041, 0.038]], 24)
	_band(RED, -0.18, 0.074, 0.076, 0.035, 18)
	_scales(-0.158, 0.087, 0.096, s*1.57-1.92, 3.84, 9, 0.094, 0.09)
	_scales(-0.092, 0.097, 0.106, s*1.57-1.78, 3.56, 8, 0.085)
	var r := 0.129 if s > 0 else 0.114
	_shell(IRON, [[-0.056, r, r, 0.0, 0.4], [-0.053, r+0.004, r+0.004, 0.95],
			[-0.044, r+0.004, r+0.004, 0.24], [-0.018, r, r], [0.020, r-0.011, r-0.011],
			[0.058, r-0.044, r-0.035], [0.078, 0.039, 0.041, 0.1], [0.084, 0.0005, 0.0005, 0.26]], 28)
	_stud_line(-0.032, r+0.002, r+0.002, s*1.57-2.0, 4.0, 9)
	if s > 0:
		_boss(Vector3(r, 0.0, 0), Vector3(1, 0.17, 0), 0.035)
		_band(BRASS, -0.052, r+0.005, r+0.005, 0.008, 28)
	_bind(elbow, PlayerRig.bone_head(elbow), basis)
	_shell(HIDE, [[-0.263, 0.037, 0.045, 0.54], [-0.205, 0.044, 0.05],
			[-0.097, 0.064, 0.068], [-0.049, 0.061, 0.064, 0.41]])
	_shell(IRON, [[-0.245, 0.041, 0.05, 0.94], [-0.202, 0.049, 0.055],
			[-0.102, 0.068, 0.074], [-0.04, 0.070, 0.079, 0.48]], 14, s*1.57-1.86, 3.72,
			func(p, a, _u, j): return p + Vector3.UP * sin(a)*s*0.024 * (j-1.0))
	_band(RED, -0.241, 0.05, 0.056, 0.027)
	_band(HIDE, -0.105, 0.071, 0.077, 0.028)
	_stud_line(-0.089, 0.071, 0.077, 0, TAU, 10, 0.004)


func _waist() -> void:
	_bind("Hips", Vector3(0, 0, 0.021))
	_shell(BLACK, [[0.848, 0.176, 0.113], [0.899, 0.201, 0.129],
			[0.993, 0.190, 0.136], [1.059, 0.166, 0.126]])
	_shell(RED, [[0.939, 0.221, 0.151, 0.28], [0.965, 0.212, 0.151],
			[1.023, 0.192, 0.148], [1.068, 0.188, 0.143, 0.35]], 48, -PI, TAU,
			func(p, a, _u, j): return p + Vector3.UP * (0.019*sin(a)+0.008*cos(6*a+j)))
	_band(HIDE, 0.978, 0.21, 0.157, 0.067, 36)
	_band(IRON, 0.983, 0.214, 0.161, 0.057, 36)
	_stud_line(1.009, 0.214, 0.161, 0, TAU, 22, 0.007)
	_boss(Vector3(0, 1.009, 0.162), Vector3.BACK, 0.046)
	_boss(Vector3(0, 1.009, -0.162), Vector3.FORWARD, 0.032, IRON)


func _leg(s: int) -> void:
	var side := "Left" if s > 0 else "Right"
	var joint := side + "UpperLeg"
	_bind(joint, Vector3(s*0.123, 0, 0.030))
	_bridge("Hips", 0.814, 0.986)
	_shell(BLACK, [[0.507, 0.061, 0.075], [0.575, 0.074, 0.079],
			[0.671, 0.088, 0.089], [0.757, 0.102, 0.102], [0.901, 0.107, 0.106],
			[0.978, 0.085, 0.099]], 24, -PI, TAU, func(p, a, _u, _j):
				return p+Vector3(s*(0.704-p.y)*0.124, 0.004*sin(9*a), 0.003*cos(8*a)))
	# Individual tabs of folded red wool with missing and unravelled ends.
	_bind(joint, Vector3(0, 0, 0.021))
	_bridge("Hips", 0.775, 0.973)
	for i in 6:
		var h := rng.randf_range(0.555, 0.717)
		var angle := s * PI/6 * (i+0.5)
		var torn := PackedFloat32Array()
		for k in 11:
			torn.append(rng.randf_range(-0.035, 0.068))
		_shell(RED, [[h, 0.266, 0.137, 0.86], [h+0.084, 0.256, 0.147],
				[0.82, 0.249, 0.162], [0.912, 0.229, 0.16], [0.991, 0.194, 0.134, 0, 0.43]],
				10, angle-0.256, 0.512, func(p, a, u, j):
					var fold := 0.012*sin(4*PI*u+i*2)
					var tear := torn[roundi(10*u)] if j == 0 else 0.0
					return p+Vector3(sin(a)*fold, tear, cos(a)*fold))
	for i in 3:
		_scales(0.767+i*0.065, 0.248-i*0.011, 0.165-i*0.003, s*PI/2-1.53, 3.06, 10,
				0.094, 0.22 if i == 0 else 0.05)
	_bind(joint, Vector3(s*0.137, 0, 0.020))
	_band(HIDE, 0.606, 0.080, 0.088, 0.029)
	_bind(side+"LowerLeg", Vector3(0.168*s, 0, 0))
	_bridge(joint, 0.474, 0.595)
	_shell(HIDE, [[0.235, 0.059, 0.062], [0.367, 0.074, 0.081],
			[0.481, 0.062, 0.074, 0, 0.86, 0.011], [0.539, 0.069, 0.079, 0, 1, 0.023],
			[0.577, 0.071, 0.082, 0, 1, 0.028]], 20, -PI, TAU,
			func(p, _a, _u, _j): return p + Vector3(s*(0.346-p.y)*0.12,0,0))
	_shell(IRON, [[0.263, 0.069, 0.076, 0.6], [0.36, 0.081, 0.088],
			[0.461, 0.08, 0.091], [0.536, 0.09, 0.116, 0.5]], 14, -1.56, 3.12,
			func(p, a, _u, _j): return p + Vector3(s*(0.346-p.y)*0.12,0,0.009*pow(cos(a),16)))
	_band(HIDE, 0.405, 0.084, 0.089, 0.026, 24, -PI, TAU, func(p, a, _u, _j):
		return p + Vector3(-0.008*s, 0, 0.008*cos(a)+0.014))
	for k in [-1, 1]:
		_boss(Vector3(-0.008*s+0.011*k, 0.418, 0.110), Vector3.BACK, 0.004)
	_bind(side+"LowerLeg", Vector3(s*0.146, 0, 0.026))
	_bridge(joint, 0.499, 0.563)
	_shell(IRON, [[0.469, 0.079, 0.101, 0.82], [0.518, 0.093, 0.112],
			[0.559, 0.092, 0.109], [0.597, 0.087, 0.097, 0.7]], 18, -1.77, 3.54,
			func(p, a, _u, j): return p - Vector3.UP * (j-1.5)*0.025*absf(sin(a)))
	_boss(Vector3(0, 0.534, 0.111), Vector3.BACK, 0.029, IRON)


func _boot(s: int) -> void:
	var side := "Left" if s > 0 else "Right"
	_bind(side+"LowerLeg", Vector3(s*0.191, 0, 0.008))
	_bridge(side+"Foot", 0.152, 0.047)
	_shell(HIDE, [[0.047, 0.049, 0.065], [0.093, 0.048, 0.067],
			[0.133, 0.043, 0.061], [0.169, 0.050, 0.059],
			[0.228, 0.056, 0.066], [0.307, 0.072, 0.082, 0.65]])
	for i in 3:
		_band(IRON, 0.13+i*0.043, 0.052+i*0.006, 0.067+i*0.004, 0.046, 16, -1.83, 3.66)
	_band(RED, 0.114, 0.056, 0.072, 0.032)
	_band(HIDE, 0.249, 0.077, 0.09, 0.035)
	_stud_line(0.267, 0.077, 0.09, 0, TAU, 10)
	_bind(side+"Foot", Vector3(s*0.197, 0, 0.088))
	_shell(HIDE, [[0.001, 0.005, 0.01], [0.001, 0.061, 0.151],
			[0.019, 0.066, 0.154], [0.054, 0.061, 0.149], [0.080, 0.055, 0.117, 0.2, 1, -0.022],
			[0.119, 0.048, 0.072, 0, 1, -0.071], [0.151, 0.036, 0.038, 0, 1, -0.073]], 28)
	_band(BLACK, 0.003, 0.068, 0.159, 0.021, 28)
	_shell(IRON, [[0.018, 0.067, 0.158, 0.9], [0.048, 0.066, 0.156],
			[0.068, 0.063, 0.148], [0.078, 0.058, 0.122, 0.4], [0.084, 0.058, 0.093, 0.82]], 16, -1.39, 2.78)
	_stud_line(0.041, 0.066, 0.156, -1.35, 2.70, 6, 0.004)
	# A crossed pair of cracked straps fastens the instep behind the toe cap.
	_bind(side+"Foot", Vector3(s*0.197, 0.044, 0.098), Basis(Vector3.RIGHT, PI/2))
	for k in [-1, 1]:
		_band(HIDE, -0.011, 0.070, 0.075, 0.025, 18, PI/2, PI,
				func(p, _a, _u, _j):
					return p + Vector3(0, p.x*k*0.68, p.x*k*0.33))
	_boss(Vector3(0, 0, -0.075), Vector3.FORWARD, 0.007)
