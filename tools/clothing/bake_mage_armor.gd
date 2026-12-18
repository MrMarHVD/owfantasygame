extends SceneTree
## Sew the mage's vestments in PlayerRig rest space, with dimensions in mm.
## godot --headless -s res://tools/clothing/bake_mage_armor.gd

enum { INDIGO, VIOLET, BRASS, LEATHER, LINING, GOLD, AMETHYST, VELVET }
enum { PLAIN, BOTTOM, BORDER }

const DIR := "res://assets/models/clothing/mage/"
const MATERIAL := preload(DIR + "brocade.tres")
var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uv := PackedVector2Array()
var stitch := PackedVector2Array()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var indices := PackedInt32Array()
var frame := Transform3D.IDENTITY
var joint: String
var side := ""


func _initialize() -> void:
	_hood()
	_write("Hood")
	_robe()
	for s in [-1, 1]:
		_sleeve(s)
	_write("Robe")
	_skirt()
	_write("Skirt")
	for s in [-1, 1]:
		_boot(s)
	_write("Boots")
	quit()


func _write(label: String) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = stitch
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, MATERIAL, label)
	importer.generate_lods(26, 65, [])
	var mesh := importer.get_mesh()
	mesh.resource_name = label
	var error := ResourceSaver.save(mesh, DIR + label.to_lower() + ".res", ResourceSaver.FLAG_COMPRESS)
	assert(error == OK)
	print(label, " triangles ", indices.size()/3, " LODs ", importer.get_surface_lod_count(0))
	verts.clear()
	normals.clear()
	uv.clear()
	stitch.clear()
	colors.clear()
	indices.clear()
	bones.clear()
	weights.clear()


func _bind(name: String, center: Vector3, basis := Basis.IDENTITY) -> void:
	joint = name
	frame = Transform3D(basis, center)


func _blend(a: String, b: String, t: float) -> void:
	var i := PlayerRig.BONE_ORDER.find(a)
	var j := PlayerRig.BONE_ORDER.find(b)
	assert(i >= 0 and j >= 0)
	bones.append_array([i, j, 0, 0])
	weights.append_array([1.0-t, t, 0.0, 0.0])


func _skin(p: Vector3) -> void:
	match joint:
		"Robe":
			if p.y < 1140:
				_blend("Hips", "Spine", smoothstep(1030, 1135, p.y))
			elif p.y < 1275:
				_blend("Spine", "Chest", smoothstep(1150, 1270, p.y))
			elif p.y < 1390:
				_blend("Chest", "UpperChest", smoothstep(1280, 1390, p.y))
			else:
				var shoulder := "LeftShoulder" if p.x > 0 else "RightShoulder"
				_blend("UpperChest", shoulder, smoothstep(135, 240, absf(p.x)))
		"Sleeve":
			var arm := side+"UpperArm"
			var d := (p - PlayerRig.bone_head(arm)*1000).dot(PlayerRig.rest_global(arm).basis.y)
			if d < 170:
				_blend(side+"Shoulder", arm, smoothstep(-90, 73, d))
			else:
				_blend(arm, side+"LowerArm", smoothstep(206, 320, d))
		"Skirt":
			if p.y < 720:
				_blend(side+"LowerLeg", side+"UpperLeg", smoothstep(326, 713, p.y))
			else:
				_blend(side+"UpperLeg", "Hips", smoothstep(788, 980, p.y))
		"Boots":
			_blend(side+"Foot", side+"LowerLeg", smoothstep(59, 155, p.y))
		_:
			_blend(joint, joint, 0.0)


## Sweep a sequence of elliptical cross sections [height, radius X, radius Z,
## occlusion, forward bias]. Warp handles cloth folds and irregular outlines.
func _cloth(kind: int, rows: Array, count: int = 24, hem := PLAIN, warp := Callable(),
		start := -PI, arc := TAU) -> void:
	var first := verts.size()
	var step := count + 1
	var closed := is_equal_approx(arc, TAU)
	for j in rows.size():
		var r: Array = rows[j]
		var distance := 0.0
		for i in step:
			var u := float(i)/count
			var a := start + arc*u
			var p := Vector3(r[1]*sin(a), r[0], r[2]*cos(a))
			if r.size() > 4:
				p.z += r[4]
			if warp.is_valid():
				p = warp.call(p, a, u, j)
			p = frame*p
			_skin(p)
			var k := verts.size()
			verts.append(p*0.001)
			if i:
				distance += verts[k-1].distance_to(verts[k])*1000
			var h := 0.0 if not j else uv[k-step].y + verts[k-step].distance_to(verts[k])*1000
			uv.append(Vector2(distance, h))
			colors.append(Color(kind*0.1, r[3] if r.size() > 3 else 1.0, 0.0))
	for j in rows.size():
		for i in step:
			var k := first + step*j + i
			var left := k-1 if i > 0 else (k+count-1 if closed else k)
			var right := k+1 if i < count else (k-count+1 if closed else k)
			var across := verts[right] - verts[left]
			var along := verts[k+step if j+1 < rows.size() else k] - verts[k-step if j > 0 else k]
			var normal := across.cross(along).normalized()
			normals.append(normal if normal.length_squared() > 0.9 else Vector3.UP)
			var edge := uv[k]
			if hem == PLAIN:
				edge.y = 100
			elif hem == BORDER:
				edge = Vector2(edge.y, minf(edge.x, uv[first+step*j+count].x-edge.x))
			stitch.append(edge)
			if i and j:
				indices.append_array([k-step-1, k-1, k, k-step-1, k, k-step])


func _band(kind: int, y: float, x: float, z: float, h: float, warp := Callable()) -> void:
	_cloth(kind, [[y, x-2, z-2, 0.54], [y+1, x, z], [y+h-1, x, z], [y+h, x-2, z-2, 0.66]], 40, PLAIN, warp)


## Front-facing eight-sided amethyst in a double bezel with four compass prongs.
func _clasp(p: Vector3, radius: float) -> void:
	var previous := frame
	frame *= Transform3D(Basis(Vector3.RIGHT, PI/2).scaled(Vector3.ONE*radius), p)
	_cloth(BRASS, [[-0.48, 0.85, 0.85, 0.42], [0.04, 1, 1], [0.10, 0.92, 0.92],
			[0.03, 0.80, 0.80, 0.6], [0.17, 0.70, 0.70], [0.14, 0.50, 0.50]], 24)
	_cloth(AMETHYST, [[0.13, 0.61, 0.61], [0.37, 0.48, 0.48], [0.46, 0.02, 0.02]], 8)
	var original := frame
	for i in 4:
		frame = original.rotated_local(Vector3.UP, i*PI/2)
		_cloth(GOLD, [[0.08, 0.18, 0.39, 0.7, 0.88], [0.23, 0.12, 0.33, 1, 0.88],
				[0.27, 0.01, 0.02, 1, 0.78]], 4, PLAIN, Callable(), 0.0)
	frame = previous


## The hood is a single tube. Its closed tail hangs behind the neck.
## It opens into a pointed arch and rolls inward to form a dark lining.
func _hood() -> void:
	_bind("Head", Vector3(0, 1660, 0), Basis(Vector3.RIGHT, PI/2))
	var hood_fold := func(p: Vector3, a: float, _u, _j):
		var front := smoothstep(34, 165, p.y)
		var peak := maxf(0, -cos(a))
		var sag := maxf(0, cos(a))
		var fold := sin(a*9.0+p.y*0.011)*3 + cos(a*14.0+0.004*p.y)*2
		p.z -= 130.0*(1.0-smoothstep(-296, -112, p.y))
		p.z += 234.0*(1.0-smoothstep(-253, -110, p.y))
		p.z += 20.0*front - 54.0*pow(peak, 14)*front
		p.y += front*(46.0*peak-40.0*sag)
		p.x *= 1.0 + front*(0.08*cos(a) - 0.22*peak)
		return p + Vector3(sin(a), 0, cos(a))*fold
	_cloth(INDIGO, [[-249, 2, 2], [-234, 18, 21], [-202, 35, 36], [-170, 56, 66],
			[-126, 87, 109], [-86, 114, 152], [-20, 131, 176], [28, 134, 177], [82, 130, 166],
			[114, 123, 156], [148, 117, 144], [169, 111, 136]], 64, PLAIN, hood_fold)
	_cloth(VIOLET, [[125, 123, 157, 0.77], [131, 126, 158], [156, 119, 149], [170, 114, 140],
			[173, 109, 134], [171, 100, 127]], 64, BOTTOM, hood_fold)
	_cloth(LINING, [[171, 100, 127], [155, 101, 124], [95, 106, 121, 0.42]], 64, PLAIN, hood_fold)
	_cloth(GOLD, [[160, 119, 147], [164, 118, 145], [168, 116, 144]], 64, PLAIN, hood_fold)
	_cloth(BRASS, [[124, 124, 158], [127, 128, 161], [130, 127, 160]], 64, PLAIN, hood_fold)


func _bead(p: Vector3, radius: float, kind: int) -> void:
	var previous := frame
	frame *= Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*radius), p)
	_cloth(kind, [[-1, 0.04, 0.04, 0.57], [-0.4, 0.94, 0.94], [0.4, 0.94, 0.94],
			[1, 0.04, 0.04]], 6)
	frame = previous


func _wire(a: Vector3, b: Vector3) -> void:
	var original := frame
	var y := a.direction_to(b)
	var x := y.cross(Vector3.UP).normalized()
	frame *= Transform3D(Basis(x, y, x.cross(y)), a)
	_cloth(BRASS, [[0, 2.7, 2.7], [a.distance_to(b), 2.7, 2.7]], 6)
	frame = original


func _robe() -> void:
	_bind("Robe", Vector3(0, 0, 25))
	var pleats := func(p, a, _u, _j):
		var wave = 5*sin(13*a + p.y*0.009) + 3*sin(17*a - p.y*0.014)
		return p + Vector3(sin(a)*wave, 3*cos(7*a), cos(a)*wave)
	_cloth(INDIGO, [[995, 179, 131], [1039, 165, 119], [1095, 162, 115], [1129, 173, 128],
			[1154, 186, 135], [1232, 187, 132], [1302, 194, 143], [1373, 210, 146],
			[1440, 216, 137], [1497, 194, 118], [1544, 68, 79]], 64, PLAIN, pleats)
	for s in [-1, 1]:
		var bias := func(p, a, u, _j):
			p = p.rotated(Vector3.UP, s*(0.06 + maxf(0.0, p.y-1095)*0.001))
			return p + Vector3(0, 3*cos(8*a), 4*sin(PI*u))
		_cloth(VELVET, [[1032, 186, 139], [1079, 175, 133], [1132, 183, 140],
				[1167, 197, 152], [1257, 210, 152], [1362, 222, 160], [1460, 220, 155]],
				12, BORDER, bias, -0.36 if s < 0 else 0, 0.36)
	# The leather girdle anchors the stole and the top of the split skirt.
	_cloth(LEATHER, [[994, 181, 132, 0.54], [1004, 205, 154], [1105, 205, 154],
			[1112, 198, 148], [1115, 164, 112, 0.51]], 48)
	_band(BRASS, 1008, 207, 156, 5)
	_band(BRASS, 1101, 207, 156, 5)
	_band(VIOLET, 1024, 207, 156, 64, func(p, a, _u, _j): return p + Vector3.UP*10*sin(a*2))
	_band(LEATHER, 1041, 211, 160, 30, func(p, a, _u, _j): return p + Vector3.UP*13*sin(a))
	_clasp(Vector3(0, 1057, 161), 43)
	for s in [-1, 1]:
		for j in 4:
			var a: float = s*(0.32+0.14*j)
			_clasp(Vector3(211*sin(a), 1056+13*sin(a), 159*cos(a)), 7)
	# A braided girdle drops from the buckle in two unequal arcs.
	for s in [-1, 1]:
		var ring := 30 if s > 0 else 24
		var anchor := Vector3(0, 1053, 162)
		for k in ring:
			var u := (k+0.5)/ring
			var a: float = u * s * (1.44 if s > 0 else 1.15)
			var chain_rise := (110.0 if s > 0 else 76.0)*sin(PI*u)
			var v := Vector3((207+chain_rise*0.33)*sin(a), 1051-chain_rise,
					(160+chain_rise*0.24)*cos(a))
			_wire(anchor, v)
			_bead(v, 6.8 if k%4 == 0 else 5.2, GOLD if k%4 == 0 else BRASS)
			anchor = v
	# Layered cowl cut deeper over the sternum than over the shoulders.
	var drape := func(p, a, _u, _j):
		var d := smoothstep(1550, 1390, p.y)
		var wave = (sin(9*a)+0.48*sin(16*a+p.y*0.023))*d*4
		var dip = d*(90*pow(absf(cos(a)), 6) + 6*sin(7*a))
		return p + Vector3(sin(a)*wave, -dip, cos(a)*wave)
	_cloth(VELVET, [[1385, 297, 181, 0.56], [1394, 300, 184], [1436, 287, 179],
			[1482, 260, 158], [1510, 235, 143], [1534, 164, 124], [1561, 109, 100]], 80, BOTTOM, drape)
	_cloth(GOLD, [[1390, 301, 186], [1395, 303, 187], [1399, 300, 186]], 80, PLAIN, drape)
	_cloth(VIOLET, [[1432, 297, 193], [1448, 288, 190], [1471, 281, 172],
			[1505, 245, 147], [1528, 190, 134], [1556, 151, 122]], 80, BOTTOM, drape)
	_cloth(BRASS, [[1430, 299, 194], [1433, 299, 195], [1437, 298, 194]], 80, PLAIN, drape)
	for i in 4:
		var h := 1497+i*17
		var x := 229-i*29
		var z := 171-i*13
		_cloth(INDIGO if i%2 == 0 else VELVET,
				[[h, x-10, z-15, 0.45], [h+10, x+6, z], [h+24, x, z+2], [h+44, x-44, z-26, 0.47]], 48, PLAIN,
				func(p, a, _u, _j): return p+Vector3.UP*(7*sin(a+i)+5*cos(6*a+i)-36*pow(absf(cos(a)), 4)))
	# Star studs on both borders of the mantle.
	for s in [-1, 1]:
		for i in 11:
			var a: float = s * (0.23 + i*0.056)
			var v := Vector3(295*sin(a), 1446, 192*cos(a))
			_bead(drape.call(v, a, 0, 0), 6.2 if i%4 == 0 else 3.6, GOLD)
	_bind("Robe", Vector3(0, 0, 25), Basis(Vector3.RIGHT, 0.24))
	# Tilt the amulet against the chest, maintaining its central pivot.
	frame.origin += Vector3(0, 1425, 195) - frame.basis*Vector3(0, 1425, 195)
	_clasp(Vector3(0, 1425, 195), 48)


func _sleeve(s: int) -> void:
	side = "Left" if s > 0 else "Right"
	var arm := side+"UpperArm"
	var elbow := side+"LowerArm"
	var y := -PlayerRig.rest_global(arm).basis.y
	var x := y.cross(Vector3.BACK).normalized()
	_bind("Sleeve", PlayerRig.bone_head(arm)*1000, Basis(x, y, x.cross(y)))
	var folds := func(p, a, _u, _j):
		var wave = 5*cos(7*a+p.y*0.026)+2*sin(13*a)
		return p+Vector3(sin(a)*wave, 6*sin(a*2+p.y*0.022), cos(a)*wave)
	_cloth(INDIGO, [[-325, 62, 69, 0.56], [-304, 66, 74], [-278, 75, 76],
			[-236, 87, 88], [-176, 83, 78], [-125, 78, 89], [-61, 94, 101], [-10, 99, 111],
			[27, 96, 88], [73, 48, 51], [80, 9, 6]], 40, PLAIN, folds)
	# Pointed over-sleeves hang toward the lower edge of each outstretched arm.
	var petal := func(p, a, u, j):
		var drop = smoothstep(0, -126, p.y)*pow(maxf(0, s*sin(a)), 5)
		return folds.call(p, a, u, j)+Vector3(0, -45*drop, 0)
	_cloth(VIOLET, [[-126, 107, 117], [-98, 115, 122], [-54, 121, 126],
			[-12, 116, 122], [16, 110, 110], [63, 65, 85], [98, 4, 6]], 48, BOTTOM, petal)
	_band(GOLD, -128, 110, 119, 6, petal)
	_cloth(VELVET, [[-85, 122, 126], [-50, 129, 133], [-12, 119, 127], [44, 97, 106],
			[72, 67, 77], [105, 4, 7]], 48, BOTTOM, petal)
	_band(BRASS, -86, 124, 128, 6, petal)
	_clasp(Vector3(39*s, -39, 131), 22)
	y = -PlayerRig.rest_global(elbow).basis.y
	x = y.cross(Vector3.BACK).normalized()
	_bind("Sleeve", PlayerRig.bone_head(elbow)*1000, Basis(x, y, x.cross(y)))
	_cloth(LEATHER, [[-253, 38, 42], [-180, 52, 56], [-110, 64, 66], [-48, 63, 67]])
	for i in 3:
		_band(VELVET, -250+23*i, 43+4*i, 48+5*i, 23)
	_band(GOLD, -249, 45, 50, 6)
	var bell := func(p, a, u, j):
		var flare := smoothstep(0, -130, p.y)
		return folds.call(p, a, u, j)+Vector3(20*s*flare, 40*flare*sin(a)*s, 0)
	_cloth(INDIGO, [[-169, 107, 99], [-138, 101, 95], [-78, 87, 84], [-35, 83, 81], [14, 75, 74], [55, 68, 68]], 48,
			PLAIN, bell)
	_cloth(VIOLET, [[-174, 109, 101], [-145, 105, 99], [-114, 103, 96], [-104, 100, 93]], 48, BOTTOM, bell)
	_band(BRASS, -177, 113, 104, 7, bell)
	_band(GOLD, -116, 105, 99, 5, bell)


func _skirt() -> void:
	_bind("Hips", Vector3(0, 0, 25))
	_cloth(LINING, [[815, 194, 117], [890, 197, 118], [969, 178, 113], [1050, 166, 113]], 40)
	for s in [-1, 1]:
		side = "Left" if s > 0 else "Right"
		_bind("Skirt", Vector3(120*s, 0, 24))
		_cloth(LINING, [[225, 58, 71], [396, 70, 84], [546, 70, 86], [682, 81, 92],
				[810, 103, 107], [895, 105, 113], [970, 96, 96]], 24, PLAIN, func(p, _a, _u, _j):
					return p+Vector3(s*(738-p.y)*0.126, 0, -24*(1.0-smoothstep(295, 502, p.y))))
		_bind("Skirt", Vector3(0, 0, 18))
		# Line each half separately so the central split opens with the stride.
		var start := 0.0 if s > 0 else PI
		var pleat := func(p, a, u, _j):
			var t := smoothstep(1010, 235, p.y)
			var wave = (7+12*t)*sin(17*a+0.002*p.y)+4*sin(10*a)
			p.x += s*(t*26-2)+wave*sin(a)
			# Bring the back seams together above the knee.
			p.x -= s*28*smoothstep(390, 780, p.y)*pow(maxf(0, -cos(a)), 8)
			p.z += s*3*smoothstep(390, 780, p.y)*pow(maxf(0, -cos(a)), 8)
			if p.y > 965:
				p *= Vector3.ONE.lerp(Vector3(0.92, 1, 0.94), smoothstep(965, 1030, p.y))
			p.z += wave*cos(a)-t*22
			p.y += t*(12*cos(9*a)+16*sin(PI*u)+32*cos(a))
			return p
		var lower := [[215, 289, 168], [247, 286, 166], [331, 279, 158], [445, 270, 151],
				[553, 260, 151], [660, 253, 158], [787, 245, 170], [882, 229, 158],
				[978, 206, 142], [1044, 184, 127, 0.58]]
		_cloth(INDIGO, lower, 64, BORDER, pleat, start, PI)
		_cloth(VIOLET, [[210, 294, 172], [230, 292, 171], [262, 289, 171], [277, 288, 170]],
				64, BOTTOM, pleat, start, PI)
		for h in [209, 266]:
			_cloth(GOLD, [[h, 295, 174], [h+5, 295, 174]], 64, PLAIN, pleat, start, PI)
		var outer := func(p, a, u, j):
			var t := smoothstep(1020, 340, p.y)
			var shape := pleat.call(p, a, u, j) as Vector3
			shape.y += t*(125*absf(sin(a))-77*absf(cos(2*a)))
			return shape
		_cloth(VELVET, [[393, 292, 186], [425, 291, 184], [545, 286, 178], [629, 278, 181],
				[749, 270, 189], [884, 247, 181], [945, 225, 164], [1035, 191, 140, 0.54]],
				56, BOTTOM, outer, start+0.30, PI-0.60)
		_cloth(BRASS, [[392, 294, 188], [399, 295, 189]], 56, PLAIN, outer, start+0.30, PI-0.60)


func _boot(s: int) -> void:
	side = "Left" if s > 0 else "Right"
	_bind("Boots", Vector3(189*s, 0, 9))
	_cloth(LEATHER, [[42, 50, 68], [98, 52, 68], [135, 46, 63], [169, 56, 68], [220, 61, 79], [305, 76, 89]], 32)
	for i in 5:
		var x := 56 + 5*i
		_band(INDIGO if i%2 else VELVET, 124+31*i, x, x+17, 45,
				func(p, a, _u, _j): return p + Vector3.UP*12*sin(a+i*1.9))
	_band(LEATHER, 275, 82, 100, 38)
	_band(BRASS, 284, 84, 102, 6)
	_band(LEATHER, 126, 60, 81, 22)
	_clasp(Vector3(0, 138, 82), 15)
	_bind(side+"Foot", Vector3(197*s, 0, 88))
	_cloth(LEATHER, [[1, 4, 10], [1, 61, 151], [17, 67, 156], [43, 65, 158], [65, 63, 148],
			[86, 53, 108, 1, -41], [119, 52, 77, 1, -71], [149, 40, 56, 0.8, -76], [155, 5, 8, 0.47, -76]], 32)
	_band(LINING, 2, 69, 160, 19)
	_cloth(BRASS, [[17, 69, 161], [25, 69, 161], [41, 68, 160], [47, 67, 158]], 16, PLAIN,
			func(p, a, _u, j): return p+Vector3.UP*(j*3*pow(cos(a), 12)), -1.02, 2.04)
