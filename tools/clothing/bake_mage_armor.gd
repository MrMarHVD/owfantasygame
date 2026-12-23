extends SceneTree
## Sew the mage's vestments in PlayerRig rest space, with dimensions in mm.
## godot --headless -s res://tools/clothing/bake_mage_armor.gd

enum { CHARCOAL, SMOKE, BRASS, LEATHER, LINING, THREAD, STOLE, VELVET }
enum { PLAIN, BOTTOM, BORDER, HOOD, BELL }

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
var drop := 0.0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 713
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
	var worn := hem != PLAIN
	var key := float(first % 239)
	var hanging := hem == BELL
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
			drop = 0.0
			if warp.is_valid():
				p = warp.call(p, a, u, j)
			p = frame*p
			_skin(p)
			var k := verts.size()
			verts.append(p*0.001)
			if i:
				distance += verts[k-1].distance_to(verts[k])*1000
			var h := 0.0
			if j:
				var dy := (verts[k] - verts[k-step]).length() * 1000.0
				h = uv[k-step].y + dy + (absf(colors[k-step].b - drop)*500.0 if hanging else 0.0)
			uv.append(Vector2(distance, h))
			colors.append(Color(kind*0.1, r[3] if r.size() > 3 else 1.0, drop))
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
				edge.y = 1000
			elif hem == HOOD:
				edge.y = uv[first + (rows.size()-1)*step+i].y-edge.y
			elif hem == BORDER:
				edge.y = minf(edge.y, minf(edge.x, uv[first+step*j+count].x-edge.x))
			if kind == STOLE:
				edge = Vector2((float(i)/count - 0.5)*rows[j][1], rows[j][0] - rows[0][0])
				if joint == "Robe":
					edge.y += 336.0
			stitch.append(edge)
			if i and j:
				# Break the weave along the lower edges without disconnecting the lining.
				if worn and kind != STOLE and edge.y < 57 and count >= 40:
					var tear := sin(key+1.6*i)*sin(key-0.51*i)
					if tear > (0.62 if j == 1 else 0.89):
						indices.append_array([k-step-1, k-1, k])
						continue
				indices.append_array([k-step-1, k-1, k, k-step-1, k, k-step])


	# Loose warp fibres hang from the cut itself. Carry the original binding
	# through to their tips, even across the elbow and knee seams.
	if worn and (hem == BELL or joint != "Sleeve"):
		for i in range(1, count-1):
			if rng.randf() < (0.7 if hem == BELL else 0.29):
				_thread(first+i+((rows.size()-1)*step if hem == HOOD else 0), hem, kind)


func _thread(root: int, hem: int, kind: int) -> void:
	if hem == HOOD and verts[root].y > 1.72:
		return
	var n := verts.size()
	var width := rng.randf_range(0.0014, 0.0035)
	var length := rng.randf_range(0.014, 0.07)
	if hem == BELL:
		length *= rng.randf_range(1.4, 2.3)
	elif hem == BORDER:
		length *= 0.48
	elif hem == HOOD:
		length *= 0.65
	var side_dir := (verts[root+1]-verts[root-1]).normalized()
	var loop := rng.randf() < 0.26
	var phase := rng.randf_range(0, TAU)
	var tint := SMOKE if kind != STOLE else VELVET
	for j in 6:
		var t := j*0.2
		var pull := t
		var p := verts[root] + side_dir*0.005*sin(phase+8*t)*t
		if loop:
			p = p.lerp(verts[root+1], t*t)
			pull = sin(t*PI)
		var sag := colors[root].b
		if hem == BELL:
			sag = minf(1, lerpf(sag, colors[root+1].b, t*t if loop else 0)+length*2*pull)
		else:
			p.y -= length*pull
		for k in 2:
			verts.append(p + side_dir*width*(k-0.5)*(1.0-0.74*pull))
			normals.append(normals[root])
			colors.append(Color(0.1*tint, 0.9, sag))
			uv.append(Vector2(k*width, t*length)*1000)
			stitch.append(Vector2(j, 0))
			for m in 4:
				bones.append(bones[root*4+m])
				weights.append(weights[root*4+m])
		if j:
			var a := n+j*2
			indices.append_array([a-2,a,a+1,a-2,a+1,a-1])


func _band(kind: int, y: float, x: float, z: float, h: float, warp := Callable()) -> void:
	_cloth(kind, [[y, x-2, z-2, 0.54], [y+1, x, z], [y+h-1, x, z], [y+h, x-2, z-2, 0.66]], 16, PLAIN, warp)


## Irregular lengths of dangling warp threads. The high frequencies are cut
## into the silhouette. The broader waves continue up into the cloth folds.
func _fray(a: float) -> float:
	var tooth := absf(sin(31*a + 4*sin(9*a) + sin(13*a)))
	return 0.27*sin(9*a)+0.17*cos(17*a)+0.36*tooth-0.93*pow(1-tooth, 4)


func _hood() -> void:
	_bind("Head", Vector3(0, 1660, 0), Basis(Vector3.RIGHT, PI/2))
	var hood_fold := func(p: Vector3, a: float, _u, _j):
		var front := smoothstep(52, 175, p.y)
		var peak := maxf(0, -cos(a))
		var sag := maxf(0, cos(a))
		var fold := 6*sin(9*a+p.y*0.012) + 3*cos(14*a+0.008*p.y) + 1.9*sin(20*a)
		var tail := 1.0-smoothstep(-320, -130, p.y)
		p.z += tail*67 - 125*(1-smoothstep(-235, -90, p.y))
		p.z += front*(12 - 51*pow(peak, 7))
		p.y += front*(50*peak-129*sag)
		p.x *= 1.0 + front*(0.20*cos(a) - 0.08*peak)
		p.x += tail*19 + 6*cos(p.y*0.031)
		p.z += 24*maxf(0, sin(a))*front
		p.y += _fray(a)*22*front
		p.z -= peak*8*sin(7*a+p.y*0.058)
		return p + Vector3(sin(a), 0, cos(a))*fold
	_cloth(CHARCOAL, [[-314, 3, 4], [-303, 12, 10], [-282, 27, 32], [-260, 32, 46],
			[-228, 42, 55], [-198, 56, 69], [-149, 81, 104], [-112, 101, 123], [-64, 122, 152],
			[-18, 133, 173], [24, 139, 178], [70, 135, 181], [121, 142, 169], [149, 144, 171],
			[169, 143, 168], [180, 141, 171]], 72, HOOD, hood_fold)
	_cloth(LINING, [[179, 138, 167], [158, 134, 155], [134, 127, 148], [69, 120, 144, 0.38],
			[30, 105, 137, 0.2], [-11, 65, 115, 0.22], [-42, 3, 3, 0.14]], 40, PLAIN, hood_fold)
	_cloth(SMOKE, [[-302, 15, 17], [-282, 29, 33], [-253, 41, 52], [-217, 54, 64], [-180, 67, 82],
			[-155, 87, 105], [-130, 97, 112], [-99, 115, 139]], 28, HOOD, hood_fold, PI*0.55, PI*0.93)
	# A torn overhang extending behind the ear and down into the scarf.
	for s in [-1, 1]:
		var flap := func(p: Vector3, a, u, j):
			var q: Vector3 = hood_fold.call(p, a, u, j)
			q.z += smoothstep(0.9, 0.04, absf(sin(a))) * (19+35*_fray(a+1))
			return q
		_cloth(VELVET, [[-125, 101, 122], [-84, 123, 160], [24, 145, 181], [93, 143, 185],
				[151, 149, 177], [173, 145, 176], [185, 145, 178]], 30, HOOD, flap,
				0.24 if s > 0 else -2.19, 1.95)


## Sweep strands around a curved centreline. Parallel transport of the radial
## direction keeps the braiding continuous around the knot and both tails.
func _cord(path: PackedVector3Array, radius: float, turns: float, strands := 2) -> void:
	var aim := Vector3.FORWARD
	var axes: Array[Basis]
	for i in path.size():
		var y := path[maxi(i-1, 0)].direction_to(path[mini(i+1, path.size()-1)])
		var x := aim.cross(y).normalized()
		if x.length_squared() < 0.5:
			x = Vector3.RIGHT.cross(y).normalized()
		aim = y.cross(x)
		axes.append(Basis(x, y, -aim))
	for strand in strands:
		var weave := func(p: Vector3, _a, _u, j):
			var t := float(j)/(path.size()-1)
			var phase := TAU*(turns*t+float(strand)/strands)
			if strands > 1:
				p += Vector3(cos(phase), 0, sin(phase))*radius*0.45
			return path[j] + axes[j]*p
		var section: Array = []
		for j in path.size():
			var width := radius * (0.68 if strands > 1 else 1.0)
			section.append([0, width, width, 0.8+0.17*cos(j*0.74)])
		_cloth(SMOKE if strand == 0 else VELVET, section, 5, PLAIN, weave)


func _girdle() -> void:
	_bind("Robe", Vector3(0, 0, 25))
	for wrap in 3:
		var loop := PackedVector3Array()
		for j in 99:
			var a := TAU*(float(j)/98 - 0.5)
			var h := 1042 + 24*wrap + 18*sin(a+0.46*wrap) - 12*cos(2*a)
			loop.append(Vector3((195+wrap*3)*sin(a), h, (156+wrap)*cos(a)))
		_cord(loop, 15.5, 21)
	for i in 3:
		var knot := PackedVector3Array()
		for j in 21:
			var a := TAU*j/20
			knot.append(Vector3(25+26*i+19*cos(a+i*0.68), 1058+48*sin(a), 163+30*cos(a)))
		_cord(knot, 16, 4)
	# Pair the cords and their fringes to the same upper leg as the right skirt leaf.
	_bind("Skirt", Vector3(0, 0, 25))
	side = "Left"
	for i in 2:
		var tail := PackedVector3Array()
		var n := 31+15*i
		for j in n+1:
			var t := float(j)/n
			tail.append(Vector3(48+38*i+49*sin(1.9*t)+8*sin(7*t), 1041-t*(245+158*i),
					187 + 39*t + 29*sin(PI*t)))
		_cord(tail, 11, n/6.0)
		var end := tail[-1]
		frame.origin += end
		_band(VELVET, -10, 16, 16, 27)
		_band(BRASS, -5, 16.8, 16.8, 3)
		_cloth(SMOKE, [[-126, 19, 20], [-81, 15, 17], [-57, 19, 18], [-30, 19, 20],
				[-12, 12, 12], [-5, 11, 11]], 34, BOTTOM, func(p, a, _u, j):
					return p + Vector3(sin(a)*sin(14*a)*4, _fray(a)*31 if j == 0 else 0.0, 3*cos(12*a)))
		frame.origin -= end


func _robe() -> void:
	_bind("Robe", Vector3(0, 0, 25))
	var pleats := func(p: Vector3, a, _u, _j):
		var wave := 10*sin(16*a+p.y*0.008) + 4*sin(23*a-p.y*0.012) + 2*cos(8*a+p.y*0.064)
		return p + Vector3(sin(a)*wave, 6*cos(7*a), cos(a)*wave)
	_cloth(CHARCOAL, [[995, 179, 131], [1020, 172, 129], [1051, 165, 119], [1095, 162, 115],
			[1129, 173, 128], [1154, 186, 135], [1232, 187, 132], [1302, 194, 143], [1373, 210, 146],
			[1440, 216, 137], [1497, 194, 118], [1544, 68, 79]], 56, PLAIN, pleats)
	for s in [-1, 1]:
		var bias := func(p: Vector3, _a, u, _j):
			var t := (p.y-1030)/400
			p.x = (u-0.5)*90 + s*(52+40*t)
			p.z += 2*sin(11*u) - 18*pow(p.x/120,2)
			return p
		_cloth(STOLE, [[1030, 90, 0, 0.5, 148], [1070, 90, 0, 0.7, 145], [1125, 90, 0, 1, 161],
			[1180, 90, 0, 1, 167], [1275, 90, 0, 1, 173], [1320, 90, 0, 0.67, 163],
			[1387, 90, 0, 0.40, 142]], 9, PLAIN, bias, -0.2, 0.4)
	# Bias-cut shawl with three weathered layers and transverse tension folds.
	for i in 3:
		var drape := func(p: Vector3, a, _u, j):
			var d := smoothstep(1570, 1410, p.y)
			var wave := (sin(11*a+i)+0.58*sin(16*a+p.y*0.036))*d*8
			var dip := d*((87-7*i)*pow(absf(cos(a)), 4)+ 36*sin(2*a+i*0.55)+6*sin(7*a))
			p += Vector3(sin(a)*(wave+9*i), 27*i-dip, cos(a)*(wave+4*i))
			p.y += _fray(a+i)*26*smoothstep(3, 0, j)
			return p
		_cloth([CHARCOAL, SMOKE, VELVET][i], [[1365, 274, 183, 0.78], [1388, 270, 176],
				[1404, 261, 164], [1436, 246, 154], [1477, 213, 147], [1505, 178, 125], [1518, 142, 105]],
				70, BOTTOM, drape)
	for i in 4:
		var h := 1438+i*25
		var x := 240-i*22
		var z := 230-i*10
		_cloth(CHARCOAL if i%2 == 0 else VELVET,
				[[h, x-10, z-23, 0.36], [h+6, x+3, z-7, 0.72], [h+15, x+6, z], [h+23, x, z-2], [h+42, x-35, z-26, 0.47]], 48, PLAIN,
				func(p, a, _u, j):
					var warp := 32*sin(2*a-i*0.45)+7*cos(7*a+i)-(67-4*i)*pow(absf(cos(a)), 4)
					p.y += warp + _fray(a+i)*12*smoothstep(2,0,j)
					p.z += sin(9*a+i-j*0.35)*3+sin(3*a)*8
					return p)
	_girdle()


func _sleeve(s: int) -> void:
	side = "Left" if s > 0 else "Right"
	var arm := side+"UpperArm"
	var elbow := side+"LowerArm"
	var y := -PlayerRig.rest_global(arm).basis.y
	var x := y.cross(Vector3.BACK).normalized()
	_bind("Sleeve", PlayerRig.bone_head(arm)*1000, Basis(x, y, x.cross(y)))
	var folds := func(p: Vector3, a, _u, _j):
		var wave := 8*cos(7*a+p.y*0.024)+4*sin(13*a)+4*sin(3*a+0.15*p.y)
		return p+Vector3(sin(a)*wave, 10*sin(a*2+p.y*0.022), cos(a)*wave)
	_cloth(CHARCOAL, [[-325, 62, 69, 0.56], [-304, 66, 74], [-278, 75, 76],
			[-236, 87, 88], [-176, 83, 78], [-125, 78, 89], [-61, 94, 101], [-10, 99, 111],
			[27, 96, 88], [73, 48, 51], [80, 9, 6]], 40, PLAIN, folds)
	for i in 3:
		var petal := func(p: Vector3, a, u, j):
			var edge := smoothstep(4, 0, j)
			var point := maxf(0, s*sin(a))
			p = folds.call(p, a, u, j)
			p.y += i*51 - edge*(49*pow(point, 2)-54*_fray(a+1.36*i))
			return p
		_cloth([CHARCOAL, SMOKE, VELVET][i], [[-176, 112+5*i, 113+4*i], [-141, 112+5*i, 115+4*i],
				[-128, 109+5*i, 112+4*i], [-94, 102+5*i, 111+4*i], [-53, 95, 103], [0, 82, 85],
				[33, 4, 6]], 48, BOTTOM, petal)
	y = -PlayerRig.rest_global(elbow).basis.y
	x = y.cross(Vector3.BACK).normalized()
	_bind("Sleeve", PlayerRig.bone_head(elbow)*1000, Basis(x, y, x.cross(y)))
	_cloth(LINING, [[-200, 39, 43], [-180, 52, 56], [-110, 64, 66], [-48, 63, 67]])
	# The underarm of each long bell is cut on the bias. Its hanging weight
	# pulls down in model space after skinning, even with an upraised forearm.
	for i in 2:
		var bell := func(p: Vector3, a, u, j):
			var flare := smoothstep(58, -240, p.y)
			var underside := clampf((1-cos(a-(0.82 if s==1 else -0.16)))*0.5, 0.0, 1.0)
			var fringe := _fray(a+2*i+0.45*s)
			var edge := smoothstep(3, 0, j)
			drop = clampf(flare*pow(underside, 1.25)*(0.81-0.26*i-0.50*edge*fringe), 0.0, 1.0)
			p.y += 48*i - edge*(19*fringe + 8*sin(15*a))
			p = folds.call(p, a, u, j)
			var ripple := 7*sin(16*a+0.008*p.y) + 4*sin(23*a)
			p += Vector3(sin(a), 0, cos(a))*flare*ripple
			p.z -= 16*flare
			return p
		_cloth(CHARCOAL if not i else SMOKE, [[-239, 104+8*i, 97+10*i], [-220, 99+8*i, 98+9*i],
				[-198, 104+5*i, 99+7*i], [-181, 96+6*i, 90+8*i], [-159, 102, 97], [-139, 88, 91],
				[-115, 95, 92], [-96, 87, 85], [-74, 91, 90], [-52, 81, 82], [-34, 77, 84],
				[12, 72, 74], [44, 61, 64]], 68, BELL, bell)


func _skirt() -> void:
	_bind("Hips", Vector3(0, 0, 25))
	_cloth(LINING, [[815, 194, 117], [890, 197, 118], [969, 178, 113], [1050, 166, 113]], 40)
	for s in [-1, 1]:
		side = "Left" if s > 0 else "Right"
		_bind("Skirt", Vector3(120*s, 0, 24))
		_cloth(LINING, [[125, 67, 71], [396, 70, 84], [546, 70, 86], [682, 81, 92],
				[810, 103, 107], [895, 105, 113], [970, 96, 96]], 15, PLAIN, func(p, _a, _u, _j):
					return p+Vector3(s*(738-p.y)*0.126, 0, -24*(1.0-smoothstep(295, 502, p.y))))
		_bind("Skirt", Vector3(0, 0, 18))
		var start := 0.0 if s > 0 else PI
		var pleat := func(p: Vector3, a, _u, j):
			var t := smoothstep(1060, 60, p.y)
			var wave := (8+13*t)*sin(21*a+0.002*p.y)+7*sin(14*a+0.001*p.y)+3*sin(37*a)
			p.x += s*(t*7-34)+wave*sin(a)
			p.x -= s*30*smoothstep(290, 780, p.y)*pow(maxf(0, -cos(a)), 8)
			p.z += s*11*smoothstep(290, 780, p.y)*pow(maxf(0, -cos(a)), 8)
			p.z += wave*cos(a)-t*34
			p.y += t*(9*cos(9*a)+4*cos(a))+smoothstep(3,0,j)*_fray(a+1.5)*50
			p.y += smoothstep(230, 60, p.y)*clampf(0.33*p.z, -32.0, 52.0)
			return p
		var lower := [[68, 395, 245], [99, 372, 228], [149, 354, 218], [213, 338, 201],
				[264, 323, 196], [335, 304, 184], [447, 285, 172], [554, 268, 166], [663, 255, 163],
				[787, 245, 170], [882, 229, 158], [978, 206, 142], [1044, 184, 127, 0.58]]
		_cloth(CHARCOAL, lower, 76, BORDER, pleat, start-0.15, PI+0.3)
		# Long, overlapping diagonal panels are open down each leg for walking.
		for i in 2:
			var outer := func(p: Vector3, a, u, j):
				var t := smoothstep(1020, 105, p.y)
				p = pleat.call(p, a, u, j)
				p = p.rotated(Vector3.UP, -s*t*0.12)
				p.y += t*(117*absf(sin(a*1.5+i))+45*sin(7*a)+i*66)
				p.y += smoothstep(3,0,j)*_fray(a+i)*55
				return p
			_cloth(VELVET if i == 0 else SMOKE, [[112, 386, 251], [173, 368, 246],
					[231, 351, 235], [316, 334, 232], [456, 305, 218], [599, 289, 209], [710, 271, 192],
					[845, 259, 181], [952, 228, 163], [1035, 191, 140, 0.54]], 42, BORDER, outer,
					start+0.57+1.04*i, 1.36)
		var stole := func(p: Vector3, _a, u, j):
			var t := smoothstep(1040, 325, p.y)
			p.x = (u-0.5)*124 + s*(63-12*t+7*sin(t*4.5))
			p.z += 2*sin(9*u+0.004*p.y) + 3*sin(0.016*p.y) - 3*pow(p.x/135, 2) + 12*t
			p.y += smoothstep(4,0,j)*(47*_fray(1.6*u+s)+43*sin(u*3.4+s))
			return p
		_cloth(STOLE, [[323,124,0,1,206], [354,124,0,1,206], [396,124,0,1,202],
			[465,124,0,1,201], [550,124,0,1,201], [642,124,0,1,207], [735,124,0,1,201],
			[826,124,0,1,197], [914,124,0,1,183], [976,124,0,1,167], [1033,124,0,0.55,144]], 14, BOTTOM, stole, -0.2, 0.4)


func _boot(s: int) -> void:
	side = "Left" if s > 0 else "Right"
	_bind("Boots", Vector3(189*s, 0, 9))
	_cloth(LEATHER, [[42, 50, 68], [98, 52, 68], [135, 46, 63], [169, 56, 68], [220, 61, 79], [305, 76, 89]], 22)
	for i in 5:
		var x := 56 + 5*i
		_band(CHARCOAL if i%2 else VELVET, 124+31*i, x, x+17, 45,
				func(p, a, _u, _j): return p + Vector3.UP*12*sin(a+i*1.9))
	_bind(side+"Foot", Vector3(197*s, 0, 88))
	_cloth(LEATHER, [[1, 4, 10], [1, 61, 151], [17, 67, 156], [43, 65, 158], [65, 63, 148],
			[86, 53, 108, 1, -41], [119, 52, 77, 1, -71], [149, 40, 56, 0.8, -76], [155, 5, 8, 0.47, -76]], 22)
	_band(LINING, 2, 69, 160, 19)
