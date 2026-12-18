extends "res://tools/clothing/soldier/forge.gd"
## Three swept lames, a gilt comb and a narrow, folded nasal.
## All dimensions in millimetres in the unposed human rig.

const EDGE := 0.92
const CHEEKS := [[1582, 87, 102, 45, .44], [1586, 91, 112, 45, .7],
	[1600, 92, 115, 46], [1625, 94, 116, 48], [1648, 99, 120, 49],
	[1678, 101, 122, 51], [1708, 99, 119, 51, .42]]


func build() -> void:
	_bind("Head")
	_mail()
	# The interleaved upper plates follow the brow where they meet the
	# central spine. Grooves and rolled lips are cut into the silhouette.
	_band(STEEL, [[0, -3], [1, 0], [7, .3], [14, 0], [16, -1.8, .5],
			[19, -.4], [22, .5], [28, 1], [33, 1.5], [34, -1.8, .5],
			[38, .6], [44, 1], [50, 1.6], [51, -1.8, .55], [54, .6],
			[58, .8], [64, 0], [71, 0], [77, 0], [83, 0], [89, 0], [89.98, 0]])
	_band(GOLD, [[-.6, -3.2, .48], [.1, 2], [1.5, 2.4], [2.3, .35]])
	_band(BLUE, [[13, .6, .72], [16.8, .6, .62], [18, .5]])
	_band(GOLD, [[11.8, 0], [12.4, 1.8], [13.6, 1.8], [14, .4]])
	_band(GOLD, [[17, .3], [17.7, 1.8], [18.7, 1.8], [19.5, -.1]])
	for h: float in [34., 51.]:
		_band(GUNMETAL, [[h - 3, 1.7, .44], [h - 1.2, 1.75, .78]])
		_band(GOLD, [[h - 1.8, .7], [h - .8, 2.2], [h, 2.2], [h + .5, .1, .55]])
	for i in 14:
		var t := TAU * (i + .5) / 14.0
		_stud(_cap(t, 7, .25), 2.55, GOLD)
	# Raised winglets split the high arches at the root of the crest.
	for side in [-1, 1]:
		_wing(side)
	_nasal()
	_comb()


## The lower edge clears the eyebrows, dips to the bridge, then falls
## away towards the ears. The V at the centre grows deeper up the dome.
func _cap(t: float, degrees: float, depth: float) -> Vector3:
	var angle := deg_to_rad(degrees)
	var arc := absf(wrapf(t, -PI, PI))
	var wave := 1.0 - smoothstep(.45, 1.65, arc)
	var notch := maxf(0, 1 - arc * 2.2)
	var bend := .18 * sin(angle * 2) * (wave - 1.54 * notch) - .08 * sin(angle * 2) * smoothstep(.8, 1.72, arc)
	var lift := sin(angle + bend)
	var radius := cos(angle + bend)
	var brow := 1677 + wave * 37 - 16 * notch - 13 * smoothstep(1.65, PI, arc)
	var y := lerpf(brow, 1820, lift) + depth * lift
	var z := 54 - lift * 10 + (125 + depth) * radius * cos(t)
	var x := (103 + depth) * radius * sin(t)
	return Vector3(x, y, z)


func _band(finish: int, sections: Array) -> void:
	var rows := []
	for row: Array in sections:
		rows.append([row[0], 100, 100, 0, row[2] if row.size() > 2 else 1.0])
	_shell(finish, rows, 72, 0, -PI, PI,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				return _cap(t, sections[i][0], sections[i][1]))


func _wing(side: int) -> void:
	var stations := [[13, .060, .012], [27, .112, .037], [39, .18, .057],
			[52, .30, .083], [61, .49, .064], [68, .82, .005]]
	var rows := []
	for station: Array in stations:
		rows.append([station[0], 8, 8, 0])
	_shell(STEEL, rows, 4, 0, -1, 1,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				var angle: float = side * stations[i][1] + t * stations[i][2]
				var foot := -1.5 if i == 0 or i == stations.size() - 1 else 5.0
				return _cap(angle, stations[i][0], foot - 5 * absf(t)))
	_shell(GOLD, rows, 2, 0, -.5, .5,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				var angle: float = side * stations[i][1] + t * stations[i][2]
				var lip := -.5 if i == 0 or i == stations.size() - 1 else 5.65
				return _cap(angle, stations[i][0], lip - 5 * absf(t)))


func _nasal() -> void:
	# A flattened diamond cross section. Its spine extends past the tip of
	# the nose on the longest facial morph, with both eye sockets open.
	_shell(STEEL, [[1641, .7, 1, 189], [1650, 6, 4.5, 189],
			[1678, 9, 5.5, 182], [1696, 13, 8, 177], [1710, 16, 8.5, 176],
			[1728, 9, 11, 170], [1748, 4.5, 8, 166], [1764, 1, 6, 161]], 4)
	for side: int in [-1, 1]:
		_stud(Vector3(10 * side, 1711, 177), 2.1)


func _comb() -> void:
	# Fore-and-aft sections of the curved fin. Turn a local loft so the
	# contour can pull away from the crown into a free tip at the back.
	frame = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3.ZERO)
	var sections := [[180, 1718, 1720, 1], [175, 1724, 1757, 6],
			[164, 1742, 1782, 10], [144, 1763, 1805, 11],
			[120, 1788, 1823, 11], [92, 1801, 1836, 10],
			[63, 1811, 1844, 8], [36, 1817, 1848, 7],
			[10, 1834, 1850, 5], [-9, 1845, 1850, 2.6], [-20, 1849, 1850, .4]]
	var ridge := []
	var trim := []
	for s: Array in sections:
		ridge.append([-s[0], s[3], (s[2] - s[1]) * .5, (s[2] + s[1]) * .5])
		trim.append([-s[0], minf(s[3], 2.6), minf(2.4, (s[2] - s[1]) * .4), s[2] - .7])
	_shell(STEEL, ridge, 6)
	_shell(GOLD, trim, 6)
	frame = Transform3D.IDENTITY


func _drape(p: Vector3, t: float, _i: int) -> Vector3:
	var loose := 1.0 - smoothstep(1580, 1675, p.y)
	p.y += loose * (32 * smoothstep(0, 1, -cos(t)) + 3 * sin(t * 10))
	p.z += loose * 18 * minf(0, cos(t))
	# Shallow ripples where the mail hangs in folds below the ear.
	p += Vector3(sin(t), 0, cos(t)) * (2.3 * loose * cos(t * 19 + loose * 1.8))
	return p


func _mail() -> void:
	_shell(MAIL, CHEEKS, 56, 0, EDGE, TAU - EDGE, _drape)
	for border in [EDGE, TAU - EDGE]:
		_shell(HIDE, CHEEKS, 4, 0, border - .026, border + .026,
			func(p: Vector3, t: float, i: int) -> Vector3:
				var bias := 1.3 + cos((t - border) * 60)
				return _drape(p, t, i) + Vector3(sin(t), 0, cos(t)) * bias)
		# A row of actual rings casts shadows along the opening. The mail
		# shader fills the rest, keeping the number of triangles modest.
		for i in 13:
			var height := 1589.0 + 8.2 * i
			var j := 1
			while CHEEKS[j][0] < height:
				j += 1
			var low: Array = CHEEKS[j - 1]
			var high: Array = CHEEKS[j]
			var fraction := inverse_lerp(low[0], high[0], height)
			var x := sin(border) * lerpf(low[1], high[1], fraction)
			var z := cos(border) * lerpf(low[2], high[2], fraction) + lerpf(low[3], high[3], fraction)
			var centre := _drape(Vector3(x, height, z), border, j) + Vector3(0, 0, 4)
			frame = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), centre)
			frame = frame.rotated_local(Vector3.FORWARD, sin(border) * (1.3 if i % 2 else .1))
			_shell(STEEL, [[-1, 3, 4, 0, .4], [-1, 5, 6, 0, .65], [1, 5, 6, 0, .65],
					[1, 3, 4, 0], [-1, 3, 4, 0, .55]], 8)
		frame = Transform3D.IDENTITY
