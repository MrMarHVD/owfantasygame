extends "res://tools/clothing/relics/outfit.gd"
## Slashed gambeson. The missing left flank exposes the costal margin.


func _initialize() -> void:
	_bake(Design.QUILT)


func headgear() -> void:
	# A padded collar rolls back around the nape, leaving the skull bare.
	_bind("UpperChest", Vector3(0, 1.506, .013))
	_shell(RED, [[-.045, .119, .104, .06, .53], [-.026, .105, .094],
			[.007, .091, .078], [.028, .083, .072, .27], [.032, .077, .068, .52],
			[.028, .069, .061], [.021, .068, .059, .15, .64], [-.027, .074, .062, 0, .38]],
			44, .14, TAU - .28, func(p, a, _u, j):
				var fold := .003 * sin(12.0 * a + j * .21)
				return p + Vector3(fold * sin(a), .005 * sin(a * 3.0)
						- .075 * pow(maxf(cos(a), 0), 5.0), fold * cos(a)))


func torso() -> void:
	_bind("Chest", Vector3(0, 0, .01))
	_bridge("UpperChest", 1.265, 1.425)
	# The same tailor's pattern locates the diamond seams, bindings and studs.
	var radius := func(y: float) -> Vector2:
		var body := smoothstep(1.065, 1.242, y)
		var neck := smoothstep(1.37, 1.518, y)
		var flare := 1.0 - smoothstep(.94, 1.096, y)
		return Vector2(.134 + .04 * body - .048 * neck + .043 * flare,
				.099 + .037 * body - .041 * neck + .025 * flare)
	var start := -PI - .57
	var arc := PI + 1.055
	# Cut the quads along the nearest depressed seam on either bias.
	# Both directions now carry a continuous line of dark stitches.
	var quilt := func(first: int, first_index: int, cols: int):
		for k in range(first, verts.size()):
			var i := (k - first) % (cols + 1)
			var j := (k - first) / (cols + 1)
			if (i - j) % 10 == 0 or (i + j) % 10 == 0:
				colors[k].b *= .18
			if i < cols and k + cols + 2 < verts.size() and (i + j + 1) % 10 == 0:
				var offset := first_index + (j * cols + i) * 6
				indices[offset + 2] = k + 1
				indices[offset + 3] = k + cols + 1
	var first := verts.size()
	var first_index := indices.size()
	var rows := []
	for j in 61:
		var y := .97 + j * .009
		var r: Vector2 = radius.call(y)
		rows.append([y, r.x, r.y, .64 if j == 0 else .0, .78 if j == 60 else 1.0])
	_shell(RED, rows, 80, start, arc, func(p: Vector3, a: float, u: float, j: int):
		# Pinch the batting along both bias seams. The top and hem taper
		# independently so the bottom droops on the intact side.
		var i := roundi(80 * u)
		var x := i * PI / 10
		var t := j * PI / 10
		var puff := absf(sin(x + t) * sin(x - t))
		var bulge := .017 * pow(puff, .38) - .004 + .001 * sin(a * 11 + j * .31)
		var hem := 1.0 - smoothstep(0, 11, j)
		p.y += hem * (.035 * sin(2.7 * a) - .032 + .012 * sin(30 * a))
		if j == 0:
			p.y -= rng.randf_range(.0, .032)
		p.y -= smoothstep(47, 60, j) * .11 * pow(maxf(cos(a), 0), 6.0)
		if i == 0 or i == 80:
			p.x += rng.randf_range(-.017, .008)
		return p + Vector3(sin(a) * bulge, 0, cos(a) * bulge))
	quilt.call(first, first_index, 80)
	for j in 61:
		colors[first + j * 81].g = rng.randf_range(.22, .87)
		colors[first + j * 81 + 80].g = rng.randf_range(.22, .87)
	# Heavy stitched centre seam with crossed ties above each strap.
	_shell(HIDE, rows.slice(0, 51), 4, -.036, .072,
			func(p, _a, u, j): return p + Vector3(.003 * sin(j * .43), 0, .012 + .002 * sin(PI * u)))
	for j in 21:
		var y := 1.008 + j * .019
		var r: Vector2 = radius.call(y)
		var slant := .014 if j % 2 else -.014
		_shell(RED, [[y, r.x, r.y + .016, .69], [y + .004, r.x, r.y + .017, .54]],
				5, -.098, .196, func(p, _a, u, _j):
					return p + Vector3.UP * (u - .5) * slant)
	# Three nailed leather straps, canted at different angles.
	for l in 3:
		var y := 1.094 + l * .108
		var rise := .009 + l * .009
		var depth_at := func(a: float) -> float: return y + rise * sin(a + .34)
		var strap := func(p: Vector3, a: float, u: float, _j: int):
			var h: float = depth_at.call(a) + p.y
			var r: Vector2 = radius.call(h)
			var chamfer := clampf(minf(u, 1 - u) * 20, 0, 1)
			return Vector3(r.x * sin(a) + p.x, h - p.y * .35 * (1 - chamfer),
					r.y * cos(a) + p.z)
		_band(HIDE, -.018, .018, .018, .036, 40, start + .11, arc - .22, strap)
		for a: float in [-PI - .31, -2.42, -1.95, -1.15, -.72, .232]:
			var h: float = depth_at.call(a)
			var r: Vector2 = radius.call(h)
			var axis := Vector3(sin(a), 0, cos(a))
			var p := Vector3(r.x * sin(a), h, r.y * cos(a)) + axis * .018
			_boss(p, axis, .008, IRON, true)

	# Cinch the hem under the sloping hip belt, including the sewn placket.
	# The tucked section follows the buckle during spine twists.
	var belt := Transform3D(Basis(Vector3.BACK, -.215), Vector3(0, .987, .009))
	var local := belt.affine_inverse()
	for k in range(first, verts.size()):
		var pos := local * verts[k]
		if pos.y > .145:
			continue
		var distance := Vector2(pos.x / .152, pos.z / .103).length()
		var tuck := 1.0 - smoothstep(.03, .076, pos.y)
		var scale := lerpf(1.0, 1.0 / maxf(distance, 1.0), tuck)
		verts[k] = belt * Vector3(pos.x * scale, pos.y, pos.z * scale)
		bones[k * 4 + 1] = PlayerRig.BONE_ORDER.find("Hips")
		var release := smoothstep(.036, .145, pos.y)
		weights[k * 4] = release
		weights[k * 4 + 1] = 1.0 - release

	# Ragged sleeve remnants fan out over both shoulder joints.
	for s: float in [-1, 1]:
		_bind("LeftShoulder" if s > 0 else "RightShoulder", Vector3(s * .151, 1.45, .009))
		_bridge("UpperChest", .216, .075, Vector3.RIGHT * s)
		rows.clear()
		for j in 21:
			var t := j / 20.0
			var r := cos(t * PI * .5)
			rows.append([-.053 + .126 * sin(1.57 * t), .115 * r + .001, .094 * r + .001,
					.53 if j == 0 else .0])
		first = verts.size()
		first_index = indices.size()
		_shell(RED, rows, 70, -PI, TAU,
				func(p: Vector3, a: float, u: float, j: int):
					var sag := .032 * pow(maxf(0, s * sin(a)), 2) * (1 - smoothstep(4, 19, j))
					var rip := rng.randf_range(.0, .047) if j == 0 else 0.0
					var x := roundi(70 * u) * PI / 10
					var t := j * PI / 10
					var puff := absf(sin(x + t) * sin(x - t))
					var bulge := (.014 * pow(puff, .39) - .004) * (1 - smoothstep(11, 20, j))
					var axis := Vector3(sin(a), j * .08, cos(a)).normalized()
					return p + axis * bulge - Vector3.UP * (p.x * .21 * s + sag + rip))
		quilt.call(first, first_index, 70)

	# A single hammered shoulder shell rides on the left upper arm.
	var up := -PlayerRig.rest_global("LeftUpperArm").basis.y
	var right := up.cross(Vector3.BACK).normalized()
	_bind("LeftUpperArm", PlayerRig.bone_head("LeftUpperArm"), Basis(right, up, right.cross(up)))
	var dent := func(p: Vector3, a: float, _u: float, _j: int):
		var damage := .0025 * sin(5.0 * a + p.y * 11) + .0013 * sin(a * 8)
		p.y += (.026 * cos(2 * a) - .008 * sin(a * 5)) * (1 - smoothstep(-.074, .012, p.y))
		return p + Vector3(p.x, 0, p.z) * (damage * 10)
	_shell(IRON, [[-.069, .098, .097, 0, .38], [-.075, .103, .102, .85],
			[-.073, .107, .105, .87], [-.065, .105, .104, .36], [-.052, .102, .101],
			[-.022, .099, .096], [.016, .091, .088], [.043, .078, .078],
			[.066, .062, .062], [.081, .042, .043], [.091, .022, .024], [.094, .001, .001]],
			32, -.33, PI + .72, dent)
	_band(IRON, .037, .084, .084, .01, 32, -.33, PI + .72, dent)
	for a: float in [-.12, .43, 1.24, 1.92, 2.74, 3.22]:
		var axis := Vector3(sin(a), 0, cos(a))
		_boss(dent.call(axis * .103 + Vector3.DOWN * .053, a, 0, 0), axis, .007, IRON, true)

	# Laced leather vambrace follows the radius and stops short of the wrist.
	up = -PlayerRig.rest_global("LeftLowerArm").basis.y
	right = up.cross(Vector3.BACK).normalized()
	_bind("LeftLowerArm", PlayerRig.bone_head("LeftLowerArm"), Basis(right, up, right.cross(up)))
	_shell(HIDE, [[-.249, .039, .044, .71], [-.243, .037, .043],
			[-.188, .035, .042], [-.11, .043, .05], [-.078, .049, .054, .46]], 22, .37, TAU - .18)
	for i in 3:
		var h := -.241 + i * .072
		var r := .041 + i * .004
		_band(BLACK, h, r, r + .006, .017, 20)
		_boss(Vector3(-.011, h + .008, r + .004), Vector3.BACK, .005, IRON, true)
	for i in 7:
		var h := -.221 + .02 * i
		var r := .040 + smoothstep(-.19, -.09, h) * .01
		_shell(RED, [[h, r, r + .006, .6], [h + .003, r, r + .006, .45]],
				6, -.045, .63, func(p, _a, u, _j): return p + Vector3.UP * (u * .009))
