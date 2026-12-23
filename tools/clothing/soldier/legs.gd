extends "res://tools/clothing/soldier/forge.gd"
## Riding breeches, pointed half-greaves and low laced marching boots.
## Greave dimensions follow the lower leg from the ankle up to the knee.

const PLATE := [
	[-362, 56, 71, -3], [-325, 51, 65, -5], [-264, 56, 70, -10],
	[-202, 63, 79, -13], [-160, 70, 85, -12], [-123, 74, 86, -10],
	[-86, 74, 84, -5], [-54, 73, 83, 1], [-29, 77, 88, 1],
]


func build() -> void:
	for side in ["Left", "Right"]:
		var outward := 1.0 if side == "Left" else -1.0
		_breeches(side, outward)
		_bind(side + "LowerLeg")
		frame = _limb(side + "LowerLeg")
		_greave(outward)


func boots() -> void:
	for side in ["Left", "Right"]:
		_boot(side)


func _breeches(side: String, outward: float) -> void:
	var thigh := side + "UpperLeg"
	var shin := side + "LowerLeg"
	var origin := positions.size()
	_bind(thigh, shin, func(p: Vector3) -> float: return 1.0 - smoothstep(471, 590, p.y))
	frame = _limb(thigh)
	# Alternating bias folds compress behind the knee and roll over the strap.
	_shell(TROUSERS, [[-540, 49, 57, -13, .47], [-477, 58, 63, -6, .73],
			[-460, 60, 67, -4, .53], [-448, 71, 74, -2, .88], [-443, 70, 74, -1],
			[-436, 63, 70, 0, .57], [-426, 74, 78, 0], [-409, 75, 82, 1],
			[-402, 67, 73, 0, .65], [-391, 79, 85, 2], [-378, 81, 84, 1],
			[-368, 73, 76, 2, .72], [-358, 83, 86, 3], [-350, 84, 85, 4],
			[-336, 74, 79, 3, .59], [-321, 82, 84, 4], [-310, 75, 77, 3, .66],
			[-288, 80, 85, 4, .87], [-264, 85, 90, 8], [-245, 83, 90, 9],
			[-213, 87, 94, 10], [-177, 91, 97, 12], [-90, 93, 103, 16],
			[-15, 91, 103, 15, .72], [20, 82, 86, 14, .42]], 28, 0, -PI, PI,
			func(p: Vector3, t: float, _i: int) -> Vector3:
				var a := t * outward
				var tuck := sin(6*a + .093*p.y)*3.4 + cos(3*a + .053*p.y)*2.1
				var high := smoothstep(-350, -240, p.y)
				tuck = lerpf(tuck, 3*cos(8*a + p.y*.023) + 1.2*sin(14*a - p.y*.03), high)
				p.y += 14*sin(2*a + outward*.6) + 6.5*cos(.056*p.y - 3*a)
				return p + Vector3(sin(t), 0, cos(t))*tuck)
	# Use one continuous tube from the knee to the split hem.
	for j in range(origin, positions.size()):
		var hips := smoothstep(.825, .978, positions[j].y)
		if hips > 0.0:
			bones[4*j + 1] = PlayerRig.BONE_ORDER.find("Hips")
			weights[4*j] = 1.0 - hips
			weights[4*j + 1] = hips


## Each engraved contour shares the plate's centre ridge, chevron at the
## poleyn and arched clearance over the ankle.
func _surface(t: float, row: Array, rise: float) -> Vector3:
	var y: float = row[0]
	var crest := maxf(0.0, 1.0 - absf(t)*1.24)
	var dip := maxf(0.0, 1.0 - absf(1.12 - absf(t))*1.16)
	y += smoothstep(-110, -29, y) * (48.0*crest - 10.0*dip)
	y -= (1.0 - smoothstep(-362, -290, y)) * 25.0*dip
	var keel := 13.5 * maxf(0.0, 1.0 - absf(t)*2.5)
	return Vector3((row[1]+rise)*sin(t), y, row[3]+keel+(row[2]+rise)*cos(t))


func _greave(outward: float) -> void:
	_shell(HIDE, [[-377, 46, 61, -4, .6], [-328, 47, 60, -5], [-236, 53, 65, -11],
			[-176, 64, 76, -13], [-116, 69, 80, -11], [-55, 65, 73, -4], [-35, 61, 68, -2, .6]])
	_shell(STEEL, PLATE, 32, 0, -1.68, 1.68, func(_p: Vector3, a: float, i: int) -> Vector3:
		return _surface(a, PLATE[i], 0.0))
	for row: Array in [PLATE.front(), PLATE.back()]:
		_roll(row[0], row[1], row[2], row[3], 2.7, GOLD, -1.68, 1.68,
				func(p: Vector3, t: float, _i: int) -> Vector3:
					return _surface(t, row, 0.0) + p - Vector3(row[1]*sin(t), row[0], row[2]*cos(t)+row[3]))
	for s in [-1, 1]:
		var rim: Array[Vector3] = []
		for row: Array in PLATE:
			rim.append(_surface(s*1.68, row, 0))
		_cord(rim, 2.2, GOLD)
		# Fine gold tracks flank the blued recess on the split arrowhead.
		var angle := [.018, .12, .25, .42, .67, .49, .47, .77, 1.04]
		for k in [-1, 0, 1]:
			var path: Array[Vector3] = []
			for i in PLATE.size():
				path.append(_surface(s * (angle[i] + k*.070), PLATE[i], .85))
			_cord(path, 4.1 if k == 0 else 1.6, BLUE if k == 0 else GOLD)
		var fillet: Array[Vector3] = []
		for i in range(1, 7):
			fillet.append(_surface(s * [.0, .005, .08, .15, .22, .12, .005][i], PLATE[i], .9))
		_cord(fillet, 2.1, GOLD)
	for i in [2, 5]:
		var row: Array = PLATE[i]
		_shell(HIDE, [[row[0]-11,row[1]-2,row[2]-2,row[3],.58],
				[row[0]-9,row[1]+2,row[2]+1,row[3]], [row[0]+9,row[1]+3,row[2]+2,row[3]],
				[row[0]+11,row[1]-2,row[2]-1,row[3],.58]], 20, 0, 1.18, TAU-1.18)
		var clasp: Array[Vector3] = []
		for p in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1), Vector2(-1,-1)]:
			clasp.append(_surface(outward*(1.33 + .155*p.x), row, 5.0) + Vector3.UP*12*p.y)
		_cord(clasp, 2.6, GOLD)
		_stud(_surface(outward*1.36, row, 6), 3.5)


## Tubular wire binding, leather cord or chased inlay.
func _cord(path: Array[Vector3], width: float, finish: int) -> void:
	var rows := []
	var last_axis := Vector3.ZERO
	var axes: Array[Basis] = []
	for i in path.size():
		var along := path[maxi(0, i-1)].direction_to(path[mini(path.size()-1, i+1)])
		var x := last_axis.slide(along).normalized()
		if x.is_zero_approx():
			x = along.cross(Vector3.UP if absf(along.z) > .85 else Vector3.BACK).normalized()
		last_axis = x
		axes.append(Basis(x, along, x.cross(along)))
		rows.append([i*width, width, width, 0])
	_shell(finish, rows, 6, 0, -PI, PI, func(p: Vector3, _t: float, i: int) -> Vector3:
		return path[i] + axes[i]*Vector3(p.x, 0, p.z))


func _boot(side: String) -> void:
	_bind(side + "Foot")
	var x := PlayerRig.bone_head(side + "Foot").x * 1000.0
	frame.origin = Vector3(x, 0, 0)
	var taper := func(p: Vector3, t: float, _i: int) -> Vector3:
		p.x *= .94 + .18*cos(t)
		return p
	_shell(LINING, [[0, 1, 2, 78], [1, 66, 159, 80], [13, 68, 160, 80],
			[18, 66, 158, 80, .64]], 28, 0, -PI, PI, taper)
	_shell(HIDE, [[14, 64, 157, 80, .67], [18, 68, 159, 80], [22, 65, 157, 80],
			[29, 65, 156, 80, .6], [48, 64, 153, 80], [62, 60, 148, 79],
			[72, 55, 134, 74], [79, 54, 103, 52, .82], [96, 53, 83, 36],
			[112, 51, 69, 18], [129, 47, 60, 7], [152, 43, 53, 1, .76],
			[175, 41, 50, 0, .42]], 28, 0, -PI, PI, taper)
	_roll(136, 46, 57, 7, 2.2, HIDE, 0.52, TAU - .52)
	# Stitch the cap line up the sides and over the vamp.
	for s in [-1, 1]:
		_cord([Vector3(s*58,23,158), Vector3(s*58,48,164), Vector3(s*53,62,166),
				Vector3(s*45,72,164), Vector3(s*31,77,162), Vector3(0,81,160)], 1.7, SASH)
		_cord([Vector3(s*54,20,34), Vector3(s*51,61,47), Vector3(s*45,82,86),
				Vector3(s*40,83,118), Vector3(s*30,79,151)], 1.5, LINING)
	# Overlapping facings over the boot tongue.
	_shell(LINING, [[78, 32, 23, 143], [93, 28, 17, 110], [107, 25, 14, 86],
			[125, 22, 12, 61], [147, 21, 10, 45]], 14, 0, -1.42, 1.42)
	var lace := [Vector2(80,164), Vector2(90,138), Vector2(103,107), Vector2(116,86),
			Vector2(130,70), Vector2(143,60)]
	for i in lace.size():
		var p: Vector2 = lace[i]
		for sign_x in [-1, 1]:
			var start := Vector3(sign_x*20, p.x, p.y - 2)
			_stud(start, 3.0, GOLD)
			if i == lace.size()-1:
				continue
			var q: Vector2 = lace[i+1]
			var next := Vector3(-sign_x*20, q.x, q.y - 2)
			_cord([start, (start+next)*.5 + Vector3.BACK*(5.0 + sign_x*1.9), next], 2, SASH)
	_bind(side + "LowerLeg")
	frame = _limb(side + "LowerLeg")
	_shell(HIDE, [[-411, 43, 56, 0, .73], [-382, 47, 59, -3],
			[-339, 44, 56, -7], [-260, 47, 61, -9, .72]], 24)
