extends "res://tools/clothing/bake_rust_armor.gd"
## Run each derived script with godot --headless -s to bake one outfit.
## The four pieces reuse the original skin, material channels and slot names.

enum Design { PLATE, HIDE_VEST, QUILT }
var design: Design


func _bake(selected: Design) -> void:
	design = selected
	var folder: String = DIR + RustArmor.DESIGNS[design] + "/"
	var patina := load(folder + "patina.tres") as ShaderMaterial
	assert(patina != null)
	rng.seed = 13351 + 73 * design
	headgear()
	_write("Helm", folder, patina)
	torso()
	_write("Harness", folder, patina)
	_skirt()
	_hip_belt()
	_write("Tassets", folder, patina)
	if design == Design.QUILT:
		_greave()
	else:
		_shin_wraps(1)
		if design == Design.PLATE:
			_shin_wraps(-1)
	_write("Boots", folder, patina)
	quit()


func headgear() -> void:
	pass


func torso() -> void:
	pass


## Torn panels move with the nearest femur below the belt. Keep the centre
## slit open so opposing strides cannot stretch a single sheet between legs.
func _skirt() -> void:
	for side: int in [-1, 1]:
		var leg := "LeftUpperLeg" if side > 0 else "RightUpperLeg"
		_bind(leg, Vector3(0, 0, .008))
		_bridge("Hips", .78, .97)
		for layer in 2:
			var outer := layer == 1
			var fabric := RED if design == Design.PLATE else BLACK
			if design == Design.HIDE_VEST:
				fabric = HIDE if outer else RED
			var count := 6 if outer else 4
			for k in count:
				var step := PI / count
				var a := side * step * (k + .5)
				var width := step * rng.randf_range(.98, 1.16)
				var hem := rng.randf_range(.615, .747) + (.081 if outer else 0.0)
				if k == 0:
					hem = .786 if outer else (.506 if side > 0 else .579)
				elif k == 1 and side < 0:
					hem += .052
				if design == Design.HIDE_VEST and k < 2 and side < 0:
					hem += .09
				elif design == Design.QUILT and k == 0:
					hem += .091
				var folds := rng.randf_range(-PI, PI)
				var torn := PackedFloat32Array()
				for cut in 21:
					torn.append(rng.randf_range(-.036, .041) + .02 * sin(cut * 1.19))
				var rows := []
				for t: float in [0, .056, .18, .39, .61, .84, 1]:
					var y := lerpf(hem, 1.005, t)
					var fullness := smoothstep(.0, .42, 1.005 - y)
					var pad := .013 * layer
					rows.append([y, .148 + .055 * fullness + pad, .092 + .032 * fullness + pad,
							.68 if t == 0 else .035, .55 if t == 1 else 1.0])
				_shell(fabric, rows, 20, a - width * .5, width,
					func(p: Vector3, angle: float, u: float, j: int) -> Vector3:
						var drop := 1.0 - inverse_lerp(hem, 1.005, p.y)
						var crest := sin(9 * angle + folds + drop) + .54 * sin(24 * angle + .6 * drop)
						var pleat := crest * (.004 + .009 * drop)
						var fray := torn[roundi(u * 20)] * (1.0 if j == 0 else .12)
						var taper := absf(u - .5) * .165 * drop * drop
						# Reduce the tear depth on short hip panels. Keep the
						# gathers within the belt until they clear its lower edge.
						var fraying := smoothstep(.0, .315, 1.005 - hem)
						p.y += (taper + fray * drop) * fraying - .037 * sin(angle)
						var tucked := smoothstep(.0, .084, .997 - .037*sin(angle) - p.y)
						p.x *= .947 + .053 * tucked
						p.z *= .929 + .071 * tucked
						p.x += sin(angle) * pleat * tucked + side * .018 * drop * drop
						p.z += cos(angle) * pleat * tucked + .037 * drop
						return p)


func _hip_belt() -> void:
	_bind("Hips", Vector3(0, .987, .009), Basis(Vector3.BACK, -.215))
	_shell(HIDE, [[-.027,.157,.106,.4],[-.025,.17,.121,.73],
			[-.021,.171,.122,.13],[.018,.17,.12,.06],[.022,.17,.12,.61],
			[.024,.15,.10,.3]], 52)
	for a: float in [-1.29, -.9, -.71, -.53, -.36, .41, .6, 1.34, 1.77, 2.17, 2.58, 3.02]:
		var n := Vector3(sin(a), 0, cos(a))
		var p := n * Vector3(.171, 1, .121)
		_boss(p, n, .005, IRON if a < -.85 or a > .38 else BLACK)
	var belt := frame
	frame *= Transform3D(Basis(Vector3.UP, .112), Vector3(.023, -.001, .124))
	# Rolled iron frame, central tongue and the leather keeper beside it.
	for s: int in [-1, 1]:
		_fitting(Vector3(.034*s, 0, .004), .058, .0043, IRON)
		_fitting(Vector3(0, .027*s, .004), .068, .0043, IRON, PI/2)
	_fitting(Vector3(-.014, .003, .011), .047, .0029, IRON, 1.68)
	_fitting(Vector3(.052, .0, -.005), .056, .009, BLACK)
	frame = belt
	if design == Design.HIDE_VEST:
		_pouch()
	else:
		frame *= Transform3D(Basis(Vector3.UP, .42), Vector3(.081, 0, .118))
		_shell(HIDE, [[-.214,.004,.003,.74],[-.196,.021,.004,.58],[-.143,.019,.005],[-.103,.019,.005],
				[-.041,.019,.005],[.015,.021,.009,.4]], 12, -PI, TAU,
			func(p: Vector3, _a, _u, _j): return p + Vector3(-.17*p.y, 0, .058*sin(-p.y*9)))
		for i in 5:
			var y := -.055 - .031 * i
			_boss(Vector3(-.17*y, y, .005+.058*sin(-y*9)), Vector3.BACK, .003, BLACK)


func _fitting(at: Vector3, height: float, r: float, material: int, turn := 0.0) -> void:
	var prev := frame
	frame *= Transform3D(Basis(Vector3.BACK, turn), at)
	_shell(material, [[-height*.5,r*.35,r*.35],[-height*.49,r,r,.53],
			[height*.49,r,r,.3],[height*.5,r*.35,r*.35]], 8)
	frame = prev


func _pouch() -> void:
	frame *= Transform3D(Basis(Vector3.UP, .91), Vector3(.153, -.044, .095))
	_shell(BLACK, [[-.086,.026,.012],[-.079,.054,.035,.27],[-.061,.061,.041],
			[-.022,.062,.044],[.032,.057,.031],[.045,.045,.023]], 22)
	_shell(HIDE, [[-.027,.038,.047,.78],[-.014,.057,.052,.19],[.009,.066,.048],
			[.041,.061,.035],[.05,.049,.026,.35],[.052,.001,.001]], 24, -PI, TAU,
			func(p, a, _u, _j): return p + Vector3.UP * .015 * absf(sin(a)))
	_fitting(Vector3(0, -.029, .044), .074, .008, HIDE)
	_boss(Vector3(0, -.005, .053), Vector3.BACK, .009, IRON)
	for i in 12:
		var a := (i - 5.5) * .218
		_fitting(Vector3(.048*sin(a), -.018+.016*absf(sin(a)), .052*cos(a)), .005, .0013, RED, 1.57)


## Keep the ankle and toes exposed. Align every turn to the tibia, including
## its outward slope, then add a loose end that curls away from the leg.
func _shin_frame(side: int) -> void:
	var joint := "LeftLowerLeg" if side > 0 else "RightLowerLeg"
	var y := -PlayerRig.rest_global(joint).basis.y
	var x := y.cross(Vector3.BACK).normalized()
	_bind(joint, PlayerRig.bone_tail(joint) + x * .004 * side, Basis(x, y, x.cross(y)))


func _shin_wraps(side: int) -> void:
	_shin_frame(side)
	var turns := 5 if side > 0 else 6
	var lean := .021 * side
	for i in turns:
		var h := .097 + i * .033
		var r := .034 + .0023 * i
		var tilt := lean if i % 3 else -lean * .75
		_shell(HIDE if i % 2 else BLACK, [[h-.036,r+.001,r-.004,.7],
				[h-.029,r+.002,r-.003,.12],[h-.015,r+.001,r-.004],
				[h+.016,r-.001,r-.006,.2],[h+.027,r,r-.004,.62]], 32, -PI, TAU,
			func(p: Vector3, a: float, _u, j):
				p.y += tilt * sin(a) + .006 * sin(3*a + i*.7)
				if j == 0:
					p.y -= .026 * pow(absf(sin(4*a + i)), 17.0)
				return p)
	var y := .099 + (turns - 1) * .033
	var end := -1.35 if side < 0 else 1.01
	_shell(HIDE, [[y-.133,.075,.056,.8],[y-.083,.051,.052,.42],
			[y-.037,.05,.044],[y+.017,.043,.039,.33]], 10, end-.32, .64,
		func(p, _a, u, j): return p + Vector3(.009*sin(2*j), .04*u - .016*j*u, .016*sin(PI*u)))
	_boss(Vector3(sin(end)*.047,y-.01,cos(end)*.047), Vector3(sin(end),0,cos(end)), .006, IRON)


func _greave() -> void:
	_shin_frame(-1)
	_shell(HIDE, [[.055,.041,.039,.81],[.086,.036,.036],[.18,.042,.033],
			[.282,.048,.039],[.31,.052,.048,.46]], 32, -PI, TAU,
		func(p: Vector3, a: float, _u, j):
			if j == 0:
				p.y += .029*sin(4*a) - .023*absf(sin(9*a))
			return p)
	_shell(HIDE, [[.063,.045,.047,.5],[.081,.042,.043],[.166,.044,.047],
			[.27,.052,.053],[.32,.057,.058,.55],[.331,.058,.051,.71]], 18, -1.34, 2.32,
		func(p: Vector3, a: float, _u, j):
			p.z += .01*pow(cos(a), 12)
			p.y += .036*sin(a) + (.021*sin(9*a) if j == 0 else .0)
			return p)
	for i in 2:
		var y := .12 + i * .15
		var r := .045 + i * .011
		_band(HIDE, y, r+.002, r+.01, .028, 28, -PI, TAU,
			func(p, a, _u, _j): return p + Vector3(.0, .014*sin(a), .008))
		_boss(Vector3(-.022, y+.008, r+.012), Vector3.BACK, .006, IRON)
	for i in 9:
		_fitting(Vector3(.037+.001*i, .102+.025*i, .026+.001*i), .025, .0024, RED, .97)
