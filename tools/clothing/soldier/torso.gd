extends "res://tools/clothing/soldier/forge.gd"
## The breastplate's seams follow the same section lines as the steel underneath.
## Rows are height, half breadth, half depth, depth offset and edge shading.

const SECTIONS := [
	[1145, 164, 136, 22, 0.75], [1151, 162, 134, 22], [1180, 154, 129, 21],
	[1210, 161, 131, 20], [1250, 177, 139, 20], [1280, 189, 145, 20],
	[1320, 199, 151, 20], [1350, 202, 152, 20], [1360, 201, 151, 20],
	[1400, 196, 141, 20], [1440, 194, 124, 20], [1470, 191, 109, 20],
	[1495, 173, 96, 19], [1510, 143, 88, 19], [1524, 102, 81, 19, 0.8]
]

# Half design, unrolled from the central ridge. The third component is the
# width to either side of the centreline, widening at the two sharp folds.
const CHEVRON := [
	[1.5, 1149, 1.2], [6, 1180, 2.8], [11, 1210, 4.1], [18, 1250, 6],
	[24, 1280, 7.5], [36, 1304, 9], [48, 1320, 10], [79, 1344, 13],
	[65, 1360, 10], [52, 1385, 13], [94, 1411, 15], [131, 1440, 11],
	[144, 1470, 9], [156, 1495, 7], [164, 1510, 6]
]
const EMBOSS := [
	[9, 1158, .5], [17, 1180, 3], [26, 1210, 5], [37, 1250, 7],
	[49, 1280, 9], [72, 1304, 14], [93, 1320, 17], [122, 1337, 15],
	[99, 1360, 11], [91, 1380, 9], [130, 1411, 10], [152, 1440, 4],
	[164, 1470, .2]
]
const SOCKET := [
	[275, 1250, 3], [242, 1273, 6], [205, 1293, 7], [179, 1320, 7],
	[162, 1350, 6], [156, 1375, 6], [157, 1400, 6], [165, 1440, 6],
	[180, 1470, 7], [207, 1495, 9], [251, 1510, 7]
]
const FLANK := [
	[107, 1148, 2], [119, 1180, 3], [147, 1210, 4],
	[187, 1234, 5], [228, 1250, 8], [260, 1259, 7]
]


func build() -> void:
	_bind("Hips", "Spine", func(p: Vector3) -> float: return smoothstep(1000, 1120, p.y))
	_shell(CLOTH, [[995, 165, 125, 20, 0.55], [1040, 161, 120, 20, 0.7],
			[1105, 159, 121, 20, 0.6], [1114, 154, 117, 20, 1, 3],
			[1130, 147, 108, 20, 0.8, 3], [1157, 132, 93, 20, 0.49]], 72, 24)
	_bind("Spine", "Chest", func(p: Vector3) -> float: return smoothstep(1150, 1280, p.y))
	_shell(LINING, [[1106, 142, 114, 21], [1166, 133, 99, 21], [1270, 140, 111, 20]])
	_bind("Chest", "UpperChest", func(p: Vector3) -> float: return smoothstep(1200, 1420, p.y))
	_shell(STEEL, SECTIONS, 72, 0, -PI, PI,
			func(p: Vector3, t: float, _i: int) -> Vector3: return _form(p, t))
	_roll(1147, 164, 136, 22, 3.5, GOLD, -PI, PI,
			func(p: Vector3, t: float, _i: int) -> Vector3: return _form(p, t))
	for side: int in [-1, 1]:
		# Recessed slate-blue enamel between two narrow gilt borders.
		_band(side, CHEVRON, GUNMETAL, 1.16, 1.4)
		_band(side, CHEVRON, GOLD, 1.0, 2.5)
		_band(side, CHEVRON, BLUE, .57, 3.6)
		# A second raised, folded shoulder follows the outer gold line.
		_band(side, EMBOSS, STEEL, .95, 1.15, 3.0)
		_band(side, SOCKET, HIDE, 1.85, 1.6)
		_band(side, SOCKET, GOLD, 1.0, 3.0)
		_band(side, SOCKET, STEEL, .60, 4.2)
		_band(side, FLANK, GUNMETAL, 1.42, 1.5)
		_band(side, FLANK, GOLD, .79, 2.8)
		# The recessed rear clasp rises toward the neck along the spine.
		_band(side, [[495, 1149, 2], [482, 1210, 3], [432, 1280, 4],
				[388, 1320, 5], [340, 1350, 6], [317, 1400, 5], [302, 1470, 4],
				[291, 1508, 3]], GOLD, 1.0, 2.0)
	_diamond()
	_gorget()


## Shape the tapered waist point, the clavicle and a hammered centre keel.
func _form(p: Vector3, t: float) -> Vector3:
	var front := maxf(0, cos(t))
	var keel := maxf(0.0, 1.0 - absf(t) * 2.6)
	p.y -= 31.0 * pow(front, 9) * (1.0 - smoothstep(1145, 1250, p.y))
	p.y -= 17.0 * pow(front, 4) * smoothstep(1450, 1515, p.y)
	p.z += keel * (12.0 + 9.0 * smoothstep(1210, 1350, p.y))
	p.z += front * maxf(0.0, 1.0 - absf(p.y - 1354.0) / 52.0) * 5.0
	return p


## Interpolate the radii and depth at a point on the unrolled pattern.
func _plate(arc: float, y: float, lift: float) -> Vector3:
	var t := arc / 165.0
	var i := 1
	while i < SECTIONS.size() - 1 and y > SECTIONS[i][0]:
		i += 1
	var a: Array = SECTIONS[i - 1]
	var b: Array = SECTIONS[i]
	var f := inverse_lerp(a[0], b[0], y)
	var x := (lerpf(a[1], b[1], f) + lift) * sin(t)
	var z := (lerpf(a[2], b[2], f) + lift) * cos(t) + lerpf(a[3], b[3], f)
	return _form(Vector3(x, y, z), t)


func _rows(path: Array) -> Array:
	var rows := []
	for row in path:
		rows.append([row[1], row[2], 1, 0])
	return rows


func _band(side: int, path: Array, finish: int, scale: float, lift: float, ridge := .55) -> void:
	_shell(finish, _rows(path), 2, 0, -1, 1,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				var row: Array = path[i]
				return _plate(side * row[0] + t * row[2] * scale, row[1], lift + (1 - absf(t)) * ridge))


func _diamond() -> void:
	# Four faces rise to a single point over the sternum.
	var gem := [[0, 1260, .24], [0, 1320, 19], [0, 1350, 27], [0, 1360, 24],
			[0, 1400, 13], [0, 1445, .24]]
	_band(1, gem, GUNMETAL, 1.08, 1.65)
	_band(1, gem, GOLD, .98, 3.3)
	_shell(STEEL, _rows(gem), 2, 0, -1, 1,
			func(_p: Vector3, t: float, i: int) -> Vector3:
				var row: Array = gem[i]
				return _plate(t * row[2] * .75, row[1], 4.5 + (1 - absf(t)) * row[2] * .48))


func _gorget() -> void:
	_bind("UpperChest", "Neck", func(p: Vector3) -> float: return smoothstep(1510, 1650, p.y))
	_shell(LINING, [[1460, 105, 98, 27], [1510, 99, 91, 27], [1574, 81, 82, 30],
			[1594, 68, 71, 30, .62]], 40)
	var gorge := func(p: Vector3, t: float, _i: int) -> Vector3:
		var front := maxf(cos(t), 0)
		p.y -= 29 * pow(front, 4.0) + smoothstep(1540, 1590, p.y) * 25 * pow(front, 24.0)
		p.z += maxf(0, 1 - absf(t) * 2.4) * 14
		return p
	_shell(GUNMETAL, [[1500, 151, 120, 25, .68], [1505, 149, 119, 25],
			[1520, 119, 101, 25], [1536, 103, 99, 25]], 48, 0, -PI, PI, gorge)
	_roll(1504, 151, 120, 25, 3.4, GOLD, -PI, PI, gorge)
	_roll(1514, 132, 111, 25, 1.7, GOLD, -PI, PI, gorge)
	for side: int in [-1, 1]:
		var start := .115 if side > 0 else -PI
		var end := PI if side > 0 else -.115
		_shell(STEEL, [[1515, 121, 107, 25, .55], [1523, 115, 105, 25],
				[1542, 105, 99, 25], [1584, 108, 104, 25],
				[1594, 104, 96, 25, .65], [1587, 73, 69, 25, .32]], 32, 0, start, end, gorge)
		_roll(1587, 107, 102, 25, 2.5, GOLD, start, end, gorge)
		_roll(1528, 113, 104, 25, 2.6, GOLD, start, end, gorge)
		# Turn the leading edge back into the throat. A narrow gilt ridge
		# accentuates the split of the gorget below the chin.
		for trim in [GUNMETAL, GOLD]:
			var width := .072 if trim == GUNMETAL else .027
			var extra := 0.0 if trim == GUNMETAL else 1.5
			var angle := side * .15
			_shell(trim, [[1522, 116, 108 + extra, 25], [1542, 106, 101 + extra, 25],
					[1579, 109, 106 + extra, 25], [1586, 107, 105 + extra, 25]],
					4, 0, angle - width, angle + width, gorge)
		for i in 3:
			var t := side * (.64 + i * .53)
			_stud(gorge.call(Vector3(107 * sin(t), 1573, 25 + 103 * cos(t)), t, 0), 3.8)
