extends "res://tools/clothing/relics/outfit.gd"
## A cutaway jerkin with a single articulated spaulder. The head slot
## carries the turned-up neck guard, leaving the skull bare.


func _initialize() -> void:
	_bake(Design.HIDE_VEST)


func headgear() -> void:
	_bind("UpperChest", Vector3(0, 0, .022))
	_shell(HIDE, [[1.462,.101,.092,.1,.58], [1.484,.092,.084], [1.51,.078,.069],
			[1.542,.083,.076], [1.559,.094,.085,.42], [1.56,.09,.082,.67],
			[1.544,.079,.073,.08,.65], [1.48,.073,.068,.0,.43]], 48, .79, TAU-1.58,
			func(p: Vector3, a: float, u: float, j: int):
				var curl := .006 * sin(8*a) + .003 * sin(14*a)
				var end := pow(absf(u*2-1), 5)
				p.y += .009*sin(a) - .044*end + curl + (.005*sin(47*a) if j in [4,5] else 0.)
				return p + Vector3(sin(a),0,cos(a)) * (.021*end + curl*.36))


func torso() -> void:
	_bind("Chest")
	_bridge("UpperChest", 1.265, 1.425)
	# Sweep from the frayed split tails up over the shoulders, rolling
	# the upper edge inwards until it seats under the neck guard.
	var rows := []
	const N := 96
	var hem := PackedFloat32Array()
	for i in N + 1:
		hem.append(rng.randf_range(-.017, .012) - (.055 if i % 9 == 2 else 0.))
	for j in 49:
		var y := 1.003 + j * .01
		var flare := smoothstep(.0, .135, 1.14-y)
		var ribs := smoothstep(1.128, 1.29, y)
		var waist := .137 + .036*ribs + .055*flare
		var depth := .096 + .038*ribs + .025*flare - .037*smoothstep(1.373, 1.49, y)
		rows.append([y, waist, depth, .47 if j < 2 else .01, 1., .012])
	rows.append_array([[1.498,.131,.084],[1.505,.093,.076],[1.503,.073,.064,.29,.71]])
	var base := verts.size()
	var start := indices.size()
	_shell(HIDE, rows, N, .1, TAU-.2,
			func(p: Vector3, _a: float, u: float, j: int):
				var y := p.y
				var spread := .203 + .282*smoothstep(1.18,1.35,y) + .295*smoothstep(0.,.145,1.14-y)
				spread += .357*smoothstep(1.42,1.51,y)
				var a := lerpf(spread,TAU-spread,u)
				var hem_fall := (hem[roundi(u*N)] + .026*sin(5*a)) * pow(1.-minf(1.,j/10.),3)
				var crease := .007*sin(16*a+10*y) + .004*sin(29*a-22*y) + .002*cos(63*a+38*y)
				crease += .012*sin(1.8*a+64*y)*exp(-absf(y-1.125)*14)
				var rough := .004 * sin(48*a+74*y) * pow(absf(2*u-1),6)
				var x := (float(rows[j][1])+crease)*sin(a) + rough
				var z := (float(rows[j][2])+crease)*cos(a) + .012 - .018*smoothstep(1.32,1.42,y)
				# Stand the front clear of the projecting lower costal arch.
				z += .019 * smoothstep(1.18,1.267,y) * smoothstep(.0,.5,cos(a))
				z += .017 * smoothstep(1.416,1.495,y)
				var slope := smoothstep(1.43,1.50,y)*.029*absf(sin(a))
				return Vector3(x,y+hem_fall-slope,z))
	# Cut irregular holes through both panels and scallop the arm openings.
	var keep := PackedInt32Array()
	for k in range(start, indices.size(), 3):
		var i := indices[k]
		var p := (verts[i]+verts[indices[k+1]]+verts[indices[k+2]])/3.
		var arm := Vector2((absf(p.x)-.184)/.026, (p.y-1.439)/.057).length()
		var rip := minf(Vector2((p.x-.109)/.016, (p.y-1.264-p.x*.19)/.032).length(),
				Vector2((p.x+.122)/.013, (p.y-1.176+p.x*.29)/.021).length())
		if p.z < .05:
			rip = 10.
		var gap := minf(arm, rip) + rng.randf_range(-.13,.13)
		if gap < 1.0:
			continue
		for n in 3:
			var index := indices[k+n]
			if gap < 1.27:
				colors[index].g = .52
			keep.append(index)
	indices.resize(start)
	indices.append_array(keep)

	# Saddle stitches cross the two rolled lapels.
	for side: int in [-1,1]:
		for j in range(4, 48, 2):
			if j in [14,16,18] or rng.randf() < .14:
				continue
			var i := base + j*(N+1) + (0 if side > 0 else N)
			var a := verts[i] + Vector3(-side*.003,0,.003)
			var b := verts[i+side+(N+1)] + normals[i+side+(N+1)]*.003
			var length := a.distance_to(b)
			var axis := a.direction_to(b)
			var x := axis.cross(Vector3.UP).normalized()
			frame = Transform3D(Basis(x,axis,x.cross(axis)),a)
			_shell(RED, [[-.001,.001,.001],[length*.45,.0023,.0023],[length,.001,.001]],5)
	frame = Transform3D.IDENTITY
	_band(BLACK,1.139,.148,.118,.042,44,-PI,TAU,
			func(p: Vector3, a: float, _u, _j):
				return p+Vector3(0,.009*sin(a),.011))
	_band(HIDE,1.142,.151,.121,.036,36,-1.52,3.04,
			func(p: Vector3, a: float, _u, _j):
				return p+Vector3(0,.009*sin(a),.011))
	for edge: int in [-1,1]:
		_band(HIDE,1.158 + .014*edge,.152,.122,.0035,36,-1.31,2.62,
				func(p: Vector3, a: float, _u, _j):
					return p+Vector3(0,.009*sin(a),.011))
	for i: int in [-3,-2,-1,1,2,3]:
		var angle := .176*i
		_boss(Vector3(.152*sin(angle),1.16+.009*sin(angle),.011+.122*cos(angle)),
				Vector3(sin(angle),0,cos(angle)),.005,BLACK)
	frame = Transform3D(Basis(Vector3.RIGHT, PI/2),Vector3(.006,1.16,.134))
	_shell(IRON, [[-.005,.023,.026], [.001,.026,.029,.53], [.005,.025,.028,.92],
			[.005,.019,.022,.63], [-.004,.019,.022]], 24,-PI,TAU,
			func(p: Vector3, a: float, _u, _j):
				p.x *= pow(maxf(.001,absf(sin(a))),-.58)
				p.z *= pow(maxf(.001,absf(cos(a))),-.58)
				return p)
	frame = Transform3D(Basis(Vector3.FORWARD, PI/2),Vector3(-.021,1.16,.138))
	_shell(IRON, [[0,.003,.003,.7],[.029,.003,.003,.48],[.036,.001,.001,.74]],7)

	# Carry the torn cap sleeves on the clavicles. The left yoke tucks
	# beneath the spaulder, the shorter right one ends at the humerus.
	for s: int in [-1,1]:
		_bind("LeftShoulder" if s > 0 else "RightShoulder", Vector3(0,1.412,.011),
				Basis(Vector3.BACK, PI*.5))
		_bridge("UpperChest",.20,.076,Vector3.RIGHT*s)
		var yoke := [[.067,.099,.100,.21], [.092,.094,.113], [.13,.084,.105],
				[.153,.084,.092,.14], [.167,.082,.086], [.184,.077,.078],
				[.211 if s > 0 else .199, .072,.070,.48]]
		if s > 0:
			yoke.append([.239,.059,.062,.1,.61])
		for row: Array in yoke:
			row[0] *= -s
		if s > 0:
			yoke.reverse()
		_shell(HIDE,yoke,36,-.62,PI+1.24,func(p: Vector3,a: float,_u,_j):
			var hem_weight := smoothstep(.166,.20,absf(p.y))
			var edge := .006*sin(12*a)+.004*sin(27*a)
			p.y += hem_weight * edge
			p.x += .004*cos(44*p.y+5*a)+edge*.36
			p.z += .004*sin(51*p.y+3*a)
			return p)
		_band(BLACK,-.154*s-.008,.089,.097,.016,22,-.48,PI+.96)
		for i in 12:
			var angle := -.33 + i*.325
			var normal := Vector3(sin(angle),0,cos(angle))
			var point := Vector3(.09*normal.x,-.154*s,.098*normal.z)
			_boss(point,normal,.0038,RED)
		_boss(Vector3(-.022,-.154*s,.093),Vector3(-.25,0,1),.009,IRON)

	# Each lame overlaps the next one. The raised lower rim follows the
	# pointed centre, with an iron pivot at both ends.
	var up := -PlayerRig.rest_global("LeftUpperArm").basis.y
	var outward := up.cross(Vector3.BACK).normalized()
	_bind("LeftUpperArm",PlayerRig.bone_head("LeftUpperArm"),Basis(outward,up,outward.cross(up)))
	_shell(BLACK,[[-.19,.067,.067,.45],[-.132,.059,.068],[-.042,.071,.077],[.016,.049,.051]],
			42,-.25,PI+.5,func(p: Vector3,a: float,_u,j):
				if j == 0:
					p.y += .021*sin(a*23)+.013*sin(a*39)
				return p)
	for i in 3:
		var low := -.163 + .052*i
		var r := .068 + .011*i
		var profile := [[low,r-.005,r-.003,.09,.58],[low+.003,r+.002,r+.005,.78],
				[low+.008,r+.002,r+.005,.41],[low+.011,r-.001,r+.002,.12],
				[low+.041,r-.007,r-.003],[low+.066,r-.019,r-.015,.01,.7]]
		if i == 2:
			profile.append_array([[.029,.057,.066],[.048,.036,.045],[.055,.004,.008]])
		_shell(IRON,profile,30,-.29,PI+.58,func(p: Vector3,a: float,_u,j: int):
			p.y -= .024*pow(absf(sin(a)),6)*maxf(0.,1.-.14*j)
			if i == 0 and j < 2:
				p.y += .006*sin(36*a)
			return p)
		for sign_z: int in [-1,1]:
			_boss(Vector3(.009,low+.021,sign_z*r),Vector3(.14,0,sign_z),.011,IRON)
