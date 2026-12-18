extends "res://tools/clothing/soldier/forge.gd"
## Split tabard, folded sash and belt. Embroidery is sewn to the same
## parameter space and weights as the fabric underneath each band.


func build() -> void:
	_bind("Hips")
	_shell(TROUSERS, [[857, 38, 58, 19, 0.45], [876, 126, 100, 21],
			[922, 177, 126, 20], [965, 181, 135, 18], [1018, 169, 126, 19],
			[1087, 155, 120, 19, 0.6]], 36)
	for side in [-1, 1]:
		_bind("Hips", "LeftUpperLeg" if side > 0 else "RightUpperLeg",
				func(p: Vector3) -> float: return (1.0 - smoothstep(865, 984, p.y)) * smoothstep(0, 36, absf(p.x) + maxf(0, 909 - p.y)))
		_tabard(side)
		# Keep the centre of the wrap on the belt as the leg moves.
		blend = func(p: Vector3) -> float:
			return (1.0 - smoothstep(865, 984, p.y)) * smoothstep(0, 100, absf(p.x))
		_fold(side)
	_bind("Hips", "LeftUpperLeg", func(p: Vector3) -> float: return 1.0 - smoothstep(865, 984, p.y))
	_tails()
	_bind("Hips", "Spine", func(p: Vector3) -> float: return smoothstep(1000, 1120, p.y))
	_belt()
	_pouch()


## Sweep a rectangular swatch over a curved panel, in millimetres.
func _cloth(map: Callable, finish: int, u: float, v: float, w: float, h: float,
		cols: int, rows: int, offset := 0.0) -> void:
	var bands := []
	for i in rows+1:
		bands.append([v + h*i/rows, 1, 1, 0])
	_shell(finish, bands, cols, 0, u, u+w, func(p: Vector3, t: float, _i: int) -> Vector3:
			return map.call(t, p.y, offset))


func _diamond(map: Callable, x: float, y: float, w: float, h: float) -> void:
	for s in [-1, 1]:
		var line := func(t: float, v: float, lift: float) -> Vector3:
			return map.call(x + t, y + v + s*h*(1.0 - absf(t)/w), lift)
		_cloth(line, ENAMEL, -w, -2.5, 2*w, 5, 6, 1, 2.3)
	var lozenge := func(t: float, v: float, lift: float) -> Vector3:
		return map.call(x+t+v, y+v-t, lift)
	_cloth(lozenge, ENAMEL, -4, -4, 8, 8, 1, 1, 2.3)


## Repeated stepped lozenges from the woven borders on the sash and tabs.
func _border(map: Callable, width: float, base: float, repeats: int, rise := 9.0) -> void:
	var step := width/(repeats*8)
	for i in 8*repeats:
		var rung := mini(i%8, 7-i%8)
		var x := i*step
		_cloth(map, ENAMEL, x, base+rise*rung, step+0.25, 5, 1, 1, 2.0)
		if i%8 not in [3, 7]:
			var y := base + rise*(rung if i%8 < 3 else rung-1)
			_cloth(map, ENAMEL, x+step-2, y, 4, rise+5, 1, 1, 2.1)
	for i in repeats:
		_diamond(map, step*(4+i*8), base+rise*6, 14, rise*2)


func _tabard(side: int) -> void:
	var panel := func(u: float, v: float, lift: float) -> Vector3:
		var bottom := 1.0 - v/290.0
		var opening := smoothstep(0.61, 1.0, bottom)
		var angle := u * PI / 540.0 if side > 0 else PI - u * PI / 540.0
		var t := angle + (0.002 + 0.112*opening)*cos(angle)
		var hem := 782.0 - 9*cos(2*t) + 2*cos(12*t)
		var y := lerpf(hem, 1072, v/290.0)
		var spread := 1.0 - smoothstep(855, 1085, y)
		var fold := 5.0*sin(13*t + v*0.003) + 2.0*cos(21*t)
		var r := lift + fold * bottom
		var x := 167 + 38*spread + 10*bottom + r
		var z := 126 + 34*spread + 5*bottom + r
		return Vector3(side*x*sin(t), y, 19+z*cos(t))
	_cloth(panel, HIDE, 0, 0, 540, 290, 60, 9)
	for edge in [0, 536]:
		_cloth(panel, ENAMEL, edge, 0, 4, 290, 1, 9, 2)
	for edge in [0, 8]:
		_cloth(panel, ENAMEL, 0, edge, 540, 3, 60, 1, 2)
	_border(panel, 540, 18, 5)


## Both halves meet at centre front and back. The tie sits high at the
## left hip. The fabric runs down and under the pouch on the right.
func _fold(side: int) -> void:
	var panel := func(u: float, v: float, lift: float) -> Vector3:
		var t := u * PI/570.0 - (PI if side < 0 else 0.0)
		var dip := (1.0 - side*sin(absf(t))) * 63.0
		var y := 977 - dip + v + 9*cos(t*2) + 5*sin(3*t)
		var spread := 1.0 - smoothstep(855, 1085, y)
		var r := 12.0 + lift + 1.5*cos(t*6 + v*0.13) + 3*sin(v*0.19)
		return Vector3((172+41*spread+r)*sin(t), y, 19+(130+39*spread+r)*cos(t))
	_cloth(panel, SASH, 0, 0, 570, 81, 56, 10)
	for edge in [0, 7, 72, 78]:
		_cloth(panel, ENAMEL, 0, edge, 570, 3, 56, 1, 2)
	_border(panel, 570, 13, 6, 6.6)


func _tails() -> void:
	for i in 2:
		var height := 297 if not i else 163
		var band := func(u: float, v: float, lift: float) -> Vector3:
			var a := lerpf(0.675, 0.76, v/height) - 0.255*i + (u-55)*0.004
			var y := 1025 - height + v + (u-55)*0.24
			var spread := 1.0 - smoothstep(836, 1045, y)
			var r := 9*i + 5*sin(u*0.19 + v*0.02) + lift
			return Vector3((208+32*spread+r)*sin(a), y, 19+(174+34*spread+r)*cos(a))
		_cloth(band, SASH, 0, 0, 110, height, 16, 10)
		_border(band, 110, 10, 1)
		for x in [1, 104]:
			_cloth(band, ENAMEL, x, 0, 5, height, 1, 10, 2)
		for x in range(0, 110, 4):
			_cloth(band, ENAMEL, x, -16, 3, 17, 1, 1, 2)
	# Crossed loops of the knot.
	frame = Transform3D(Basis(Vector3.UP, 0.77), Vector3(142, 1021, 164))
	frame = frame.rotated_local(Vector3.BACK, 0.71)
	_shell(SASH, [[-49, 0.2, 0.2, 0, 0.45], [-45, 30, 18, 0], [-35, 42, 25, 0], [0, 47, 35, 0, 0.92, 5],
			[29, 43, 25, 0], [46, 30, 18, 0], [50, 0.2, 0.2, 0, 0.45]], 24, 7)
	_roll(-20, 45, 32, 0, 3, ENAMEL)
	_roll(0, 51, 39, 0, 3, ENAMEL)
	_roll(18, 46, 33, 0, 3, ENAMEL)


func _belt() -> void:
	_shell(HIDE, [[1061, 164, 127, 20, 0.45], [1063, 174, 134, 20],
			[1101, 170, 130, 20], [1105, 165, 125, 20, 0.6]], 48)
	for i in [-2.72, -1.62, -0.48, 0.53, 1.6, 2.65]:
		_shell(HIDE, [[1056, 175, 135, 20, 0.52], [1063, 180, 141, 20],
				[1104, 175, 137, 20], [1109, 166, 128, 20, 0.62]], 3, 0, i-0.052, i+0.052)
	for i in [-1.4, -1.1, -0.86, -0.65, -0.34, -0.23, 0.28, 0.4, 0.71, 0.97, 1.23, 1.41]:
		_stud(Vector3(172*sin(i), 1083, 20+132*cos(i)), 3.5, LINING)
	frame = Transform3D(Basis(Vector3.RIGHT, PI/2), Vector3(0, 1082, 156))
	_shell(GOLD, [[-4, 26, 15, 0, 0.48], [-3, 32, 22, 0], [2, 33, 22, 0],
			[5, 30, 20, 0], [4, 26, 16, 0], [-3, 26, 16, 0]], 32, 0, -PI, PI,
			func(p: Vector3, t: float, _i: int) -> Vector3:
				var s := pow(pow(sin(t), 6) + pow(cos(t), 6), -1.0 / 6.0)
				return Vector3(p.x*s, p.y, p.z*s))
	frame = Transform3D(Basis(Vector3.BACK, PI/2), Vector3(22, 1082, 161))
	_shell(GOLD, [[-14, 2.2, 3, 0], [9, 2.2, 3, 0], [14, 1, 1, 0]], 8)


func _pouch() -> void:
	frame = Transform3D(Basis(Vector3.UP, -0.84), Vector3(-148, 997, 137))
	var square := func(p: Vector3, t: float, _i: int) -> Vector3:
		var s := pow(pow(sin(t), 4)+pow(cos(t), 4), -0.25)
		return Vector3(p.x*s, p.y, p.z*s)
	_shell(HIDE, [[-59, 6, 4, 0, 0.55], [-55, 40, 25, 0, 0.73], [-45, 49, 34, 0],
			[34, 50, 30, 0], [43, 48, 27, 0, 0.64], [44, 2, 1, 0, 0.36]], 20, 0, -PI, PI, square)
	for t in [-0.62, 0.62]:
		_shell(HIDE, [[22, 52, 32, 0], [53, 51, 31, 0], [75, 50, 22, -35],
				[98, 49, 16, -48], [101, 49, 14, -76]], 4, 0, t-0.24, t+0.24, square)
	_shell(HIDE, [[-17, 51, 38, 0], [13, 53, 38, 0], [36, 53, 35, 0],
			[46, 48, 28, 0]], 16, 0, -1.38, 1.38,
			func(p: Vector3, t: float, i: int) -> Vector3:
				var q: Vector3 = square.call(p, t, i)
				if not i:
					q.y += 25*absf(sin(t))
				return q)
	_stud(Vector3(0, 2, 38), 7)
