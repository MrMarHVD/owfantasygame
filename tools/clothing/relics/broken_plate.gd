extends "res://tools/clothing/relics/outfit.gd"
## A corroded half-cuirass with an open fracture, a sallet and a surviving
## patch of mail. The ribcage and sides of the skull stay exposed.


func _initialize() -> void:
	_bake(Design.PLATE)


func headgear() -> void:
	_bind("Head", Vector3(.002, 1.709, .047), Basis(Vector3.BACK, -.059))
	# Flare the rolled lower edge at the ears, keeping the sockets clear.
	var rim := func(p: Vector3, a: float, _u, _j):
		var fall := .027 * cos(a) + .003 * sin(a * 3.) - .005
		p.y += fall * (1. - smoothstep(.02, .111, p.y))
		return p
	_shell(IRON, [[.008,.103,.122,0,.41],[0,.108,.128,.35,.54],
			[.002,.112,.132,.87],[.006,.112,.132,.44],[.017,.104,.124],
			[.039,.097,.115],[.063,.09,.106],[.083,.079,.094],
			[.101,.064,.075],[.114,.043,.052],[.121,.024,.03],[.124,.0004,.0004]],
			48, -PI, TAU, rim)
	_shell(IRON, [[.007,.11,.13,0,.5],[.009,.112,.132,.73],[.031,.104,.124],
			[.034,.104,.124,.77],[.036,.1,.12,0,.63]], 48, -PI, TAU, rim)
	for i in 17:
		var a := TAU * i / 17
		var p := Vector3(.108 * sin(a), .021, .128 * cos(a))
		_boss(rim.call(p, a, 0, 0), Vector3(sin(a), .28, cos(a)), .0058, IRON)


func torso() -> void:
	_bind("Chest")
	_bridge("UpperChest", 1.265, 1.425)
	for s: int in [-1, 1]:
		_plate_half(s)
		_suspender(s)
	# Low back plate and two narrow underarm straps.
	_shell(IRON, [[1.17,.153,.113,.59],[1.186,.151,.114],[1.276,.161,.121],
			[1.368,.163,.124],[1.415,.151,.114,.41]], 32, PI - 1.19, 2.38,
			func(p: Vector3, a: float, _u, j):
				p.y -= .048 * absf(sin(a)) * (j / 4.)
				return p)
	for s: int in [-1, 1]:
		_band(HIDE, 1.205, .172, .147, .032, 16, s * PI * .5 - .57, 1.14)
		for a: float in [1.097, 2.043]:
			_boss(Vector3(.172 * s * sin(a), 1.221, .147 * cos(a)),
					Vector3(s * sin(a), 0, cos(a)), .009, IRON)
	_mail()
	for s: int in [-1, 1]:
		_wrist(s)


## A shared fracture path splits lower down. Successive rings narrow around
## the arm openings and bend up at the shoulder strap attachment points.
func _plate_half(s: int) -> void:
	var rows := []
	for i in 33:
		rows.append([i / 32., 1, 1, .53 if i in [0, 32] else 0., .98])
	_shell(IRON, rows, 32, 0, 1, func(p: Vector3, _a, u: float, j: int):
		var t := p.y
		var f := u if s > 0 else 1. - u
		var split := maxf(.0, .624 - t)
		var crack := .023 + .42 * split + (.031 * sin(j * 2.19) + .019 * cos(j * 3.)) * minf(1., split * 13.)
		var opening := .018 * split + .167 * split * split
		var extent := 1.43 - .66 * smoothstep(.27, .91, t)
		var a := lerpf(crack + s * opening, s * extent, f)
		var lower := 1.205 - .062 * absf(sin(a)) + .004 * sin(a * 26.) + .006 * sin(a * 67.)
		var upper := 1.391 + .047 * smoothstep(.11, .62, absf(a))
		var y := lerpf(lower, upper, t)
		var x := (.165 + .006 * sin(t * PI) - .012 * t) * sin(a)
		var z := .016 + (.136 + .016 * sin(t * PI) - .008 * t) * cos(a)
		# Hammered keel, blade dent and the lifted lip on one side of the break.
		z += .011 * exp(-21. * absf(a))
		z -= .009 * exp(-Vector2((x - .096) * 64., (y - 1.322) * 47.).length_squared())
		z += .0018 * sin(47. * x + 93. * y) + .001 * sin(117. * x - 52. * y)
		z += .015 * split * s * pow(1. - f, 5)
		return Vector3(x, y, z))


## A flattened closed section follows the path over the clavicle. Keep the
## strap's cut edges proud of the plate and roll the tongue over its rivet.
func _suspender(s: int) -> void:
	var path := [Vector3(.079,1.371,.146), Vector3(.083,1.382,.151),
			Vector3(.088,1.425,.136), Vector3(.095,1.457,.111),
			Vector3(.102,1.472,.072), Vector3(.108,1.474,.029),
			Vector3(.106,1.473,-.003), Vector3(.101,1.465,-.046),
			Vector3(.094,1.449,-.081), Vector3(.086,1.413,-.105),
			Vector3(.081,1.365,-.119), Vector3(.08,1.356,-.118)]
	var rows := []
	for j in path.size():
		rows.append([j, .012 if j in [0, path.size()-1] else .02, .005, .26])
	_shell(HIDE, rows, 12, -PI, TAU, func(p: Vector3, _a, _u, j: int):
		var dir: Vector3 = path[maxi(0, j-1)].direction_to(path[mini(j+1, path.size()-1)])
		var at: Vector3 = path[j]
		at.x *= s
		return at + Vector3.RIGHT * p.x + Vector3.RIGHT.cross(dir).normalized() * clampf(p.z * 2., -.005, .005))
	_boss(Vector3(.083*s, 1.385, .155), Vector3.BACK, .007, IRON)
	_boss(Vector3(.081*s, 1.37, -.123), Vector3.FORWARD, .007, IRON)
	var center := Vector3(.088*s, 1.428, .142)
	var right := Vector3(.022, -.004*s, 0)
	var up := Vector3(.002*s, .014, -.007)
	for k: int in [-1, 1]:
		_iron_bar(center + k * right, up)
		_iron_bar(center + k * up, right)
	_iron_bar(center + Vector3.BACK * .002, up)


func _iron_bar(center: Vector3, half: Vector3) -> void:
	var y := half.normalized()
	var x := y.cross(Vector3.BACK).normalized()
	var old := frame
	frame = Transform3D(Basis(x, y, x.cross(y)), center)
	var h := half.length() + .002
	_shell(IRON, [[-h,.0027,.0027,.44],[h,.0027,.0027,.44]], 6)
	frame = old


func _wrist(s: int) -> void:
	var joint := "LeftLowerArm" if s > 0 else "RightLowerArm"
	var y := -PlayerRig.rest_global(joint).basis.y
	var x := y.cross(Vector3.BACK).normalized()
	_bind(joint, PlayerRig.bone_tail(joint), Basis(x, y, x.cross(y)))
	for k in 4 if s > 0 else 3:
		var h := .02 + k * .028
		var r := .026 + k * .001
		_band(HIDE if k % 2 else BLACK, h, r, .032 + .001 * k, .029, 22, -PI, TAU,
				func(p: Vector3, a: float, _u, j):
					p.y += (.015 if k % 2 else -.015) * sin(a) + .003 * sin(8. * a + j)
					return p)
	_boss(Vector3(0,.03,.032), Vector3.BACK, .005, IRON)


## Interleaved iron links fall in broken rows from the left shoulder.
func _mail() -> void:
	# Carry the top row on a leather tab folded over the left strap.
	_bind("UpperChest")
	_bridge("LeftUpperArm", .109, .205, Vector3.RIGHT)
	var path := [Vector2(.096, 1.475), Vector2(.106, 1.479), Vector2(.132, 1.479),
			Vector2(.153, 1.493), Vector2(.176, 1.507), Vector2(.198, 1.526), Vector2(.221, 1.53)]
	var rows := []
	for j in path.size():
		rows.append([j, .004, .017 + .003 * j, .15])
	_shell(HIDE, rows, 12, -PI, TAU, func(p: Vector3, _a, _u, j: int):
		var at: Vector2 = path[j]
		return Vector3(at.x, at.y - p.x, .023 + p.z))
	_boss(Vector3(.109, 1.483, .023), Vector3.UP, .007, IRON)
	var joint := "LeftUpperArm"
	var y := -PlayerRig.rest_global(joint).basis.y
	var x := y.cross(Vector3.BACK).normalized()
	_bind(joint, PlayerRig.bone_head(joint), Basis(x, y, x.cross(y)))
	var shoulder := frame
	var profile := [[0,.012,.012,.29], [.0023,.0098,.0098,.42],
			[0,.0076,.0076,0,.51], [-.0023,.0098,.0098,0,.67], [0,.012,.012,.29]]
	for i in 21:
		var length := 8 + roundi(2. * sin(i * .7)) + rng.randi_range(0, 3)
		if i in [3, 9, 17]:
			length += 4
		for j in length:
			var radius := .067 - .0009 * maxf(j - 6., 0.)
			var a := -.78 + .231 * (i + .5 * (j % 2))
			var up := .061 - .015 * j
			var dip := .62 * maxf(0, 3. - j) / 3.
			radius -= .005 * maxf(0, 3. - j)
			var normal := Vector3(sin(a), 0, cos(a))
			var roll := (.57 if j % 2 else -.57) + rng.randf_range(-.09, .09)
			var axis := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, PI/2 - dip) * Basis(Vector3.BACK, roll)
			frame = shoulder * Transform3D(axis, normal * radius + Vector3.UP * up)
			_shell(IRON, profile, 8)
