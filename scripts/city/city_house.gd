class_name CityHouse
extends RefCounted
## A limestone townhouse. The lot frame sits on the street threshold, facing +Z.
## Courses continue around all four walls; only the street ashlar gets deep bevels.

const STOREY := 3.35
const COURSES := 8
const WALL := 0.25
const DOOR_HALF := 0.65
const LINTEL := 2.24


static func build(m: CityMesh, lot: Dictionary) -> void:
	var width: float = lot.width
	var depth: float = lot.depth
	var floors: int = lot.floors
	var style: int = lot.style
	var height := floors * STOREY
	var rng := RandomNumberGenerator.new()
	rng.seed = lot.seed
	var centre := Vector3(0, 0, -depth * 0.5)
	var courses := _courses(floors, rng)
	var door_x := width * (-0.31 if style % 2 == 0 else 0.31)
	var cream_share := rng.randf_range(0.1, 0.58)
	var street := m.frame
	for side in 4:
		var rotation := Basis(Vector3.UP, side * PI * 0.5)
		var span := width if side % 2 == 0 else depth
		var offset := depth if side % 2 == 0 else width
		m.frame = street * Transform3D(rotation, centre + rotation.z * offset * 0.5)
		if side == 0:
			_entrance(m, span, height, door_x)
			_plinth(m, -span * 0.5 - 0.12, door_x - 0.95)
			_plinth(m, door_x + 0.95, span * 0.5 + 0.12)
		else:
			var reach := span * 0.5 if side == 2 else span * 0.5 - WALL
			_panel(m, -reach, reach, 0.0, height)
			var extra := 0.12 if side == 2 else 0.0
			_plinth(m, -span * 0.5 - extra, span * 0.5 + extra)
		_wall(m, span, courses, side == 0, cream_share, rng, door_x)
		_dentils(m, span, height, side == 0)
		_openings(m, span, side, floors, style, door_x)
	m.frame = street
	_quoins(m, width, depth, courses)
	_mouldings(m, width, depth, floors)
	if floors > 1 and style < 2:
		CityBalcony.build(m, lot)
	CityRoof.build(m, lot)


## Split the facade into two jambs and a lintel. Both the collision and the
## masonry leave the same clear opening for the swinging timber door.
static func _entrance(m: CityMesh, width: float, height: float, door_x: float) -> void:
	var left := door_x - DOOR_HALF
	var right := door_x + DOOR_HALF
	_panel(m, -width * 0.5, left, 0.0, height)
	_panel(m, right, width * 0.5, 0.0, height)
	_panel(m, left, right, LINTEL, height)
	for side: float in [-1.0, 1.0]:
		var x := door_x + side * (DOOR_HALF + 0.065)
		m.box(Vector3(x, LINTEL * 0.5, -WALL - 0.028),
				Vector3(0.13, LINTEL, 0.06), &"oak")
		m.box(Vector3(x, 0.15, -WALL - 0.042), Vector3(0.13, 0.30, 0.09), &"walnut")
	m.box(Vector3(door_x, LINTEL + 0.075, -WALL - 0.034), Vector3(1.66, 0.15, 0.076), &"oak")
	m.box(Vector3(door_x, LINTEL + 0.17, -WALL - 0.047), Vector3(1.76, 0.04, 0.098), &"walnut")


## The plastered interior is the back of the wall. Mortar faces the street
## through the joints between the exterior stones.
static func _panel(m: CityMesh, left: float, right: float, low: float, high: float) -> void:
	var center := Vector3((left + right) * 0.5, (low + high) * 0.5, -WALL * 0.5)
	var size := Vector3(right - left, high - low, WALL)
	m.box(center, size, &"cream", Basis.IDENTITY, &"plaster")
	m.collider(center, size)
	m.occlude_wall(center, size)
	m.quad(Vector3(left, low, 0.001), Vector3(right, low, 0.001),
			Vector3(right, high, 0.001), Vector3(left, high, 0.001), &"mortar")


static func _courses(floors: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var lines := PackedFloat32Array([0.24])
	for floor_index in floors:
		for row in range(1, COURSES + 1):
			var shift := rng.randf_range(-0.045, 0.045) if row < COURSES else 0.0
			var start := 0.24 if floor_index == 0 else 0.0
			lines.append(floor_index * STOREY + lerpf(start, STOREY, float(row) / COURSES) + shift)
	return lines


static func _wall(m: CityMesh, span: float, lines: PackedFloat32Array, front: bool,
		cream_share: float, rng: RandomNumberGenerator, door_x: float) -> void:
	var length := 0.81 if front else 1.06
	for row in lines.size() - 1:
		var x := -span * 0.5 + 0.09
		var end := span * 0.5 - 0.09
		var low := lines[row] + 0.006
		var high := lines[row + 1] - 0.006
		var first := true
		while x < end:
			var run := length * rng.randf_range(0.79, 1.25)
			if first and row % 2 == 1:
				run *= 0.65
			first = false
			var next := end if end - x < run + 0.37 else x + run
			var tint := rng.randf()
			var stone := &"limestone"
			if tint < (0.25 if row < 2 else 0.065):
				stone = &"sand"
			elif tint > 1.0 - cream_share:
				stone = &"cream"
			if not front:
				m.quad(Vector3(x + 0.007, low, 0.009), Vector3(next - 0.007, low, 0.009),
						Vector3(next - 0.007, high, 0.009), Vector3(x + 0.007, high, 0.009), stone)
			elif low < LINTEL and next > door_x - DOOR_HALF and x < door_x + DOOR_HALF:
				# Only draw the parts of a cut block outside the opening.
				_block(m, x, next, LINTEL, high, stone, rng)
				_block(m, x, door_x - DOOR_HALF, low, minf(high, LINTEL), stone, rng)
				_block(m, door_x + DOOR_HALF, next, low, minf(high, LINTEL), stone, rng)
			else:
				_block(m, x, next, low, high, stone, rng)
			x = next


## Taper each block back into the mortar. Independent corner cuts break up the
## long highlight along the joint without introducing cracks through the wall.
static func _block(m: CityMesh, x0: float, x1: float, y0: float, y1: float,
		stone: StringName, rng: RandomNumberGenerator) -> void:
	if x1 - x0 < 0.065 or y1 - y0 < 0.035:
		return
	var z := rng.randf_range(0.012, 0.025)
	var bottom := rng.randf_range(0.005, 0.014)
	var top := rng.randf_range(0.005, 0.014)
	var a := Vector3(x0 + rng.randf_range(0.012, 0.028), y0 + bottom, z)
	var b := Vector3(x1 - rng.randf_range(0.012, 0.028), y0 + bottom, z)
	var c := Vector3(x1 - rng.randf_range(0.012, 0.028), y1 - top, z)
	var d := Vector3(x0 + rng.randf_range(0.012, 0.028), y1 - top, z)
	var p := Vector3(x0 + 0.005, y0, 0)
	var q := Vector3(x1 - 0.005, y0, 0)
	var r := Vector3(x1 - 0.005, y1, 0)
	var s := Vector3(x0 + 0.005, y1, 0)
	m.quad(a, b, c, d, stone)
	m.quad(p, q, b, a, stone)
	m.quad(q, r, c, b, stone)
	m.quad(r, s, d, c, stone)
	m.quad(s, p, a, d, stone)


static func _quoins(m: CityMesh, width: float, depth: float,
		lines: PackedFloat32Array) -> void:
	# Leave room for the shutter on the outside of each window.
	var corner := minf(width * 0.19 - 1.08, 0.51)
	for row in lines.size() - 1:
		var long := row % 2 == 0
		var w := corner * (1.0 if long else 0.72) + 0.048
		var d := (0.34 if long else 0.54) + 0.048
		var height := lines[row + 1] - lines[row] - 0.013
		var y := (lines[row + 1] + lines[row]) * 0.5
		# One dressed stone wraps both walls. The three visible faces taper
		# into the mortar, leaving a narrow sunlit arris on each corner.
		var cut := 0.028 + (row % 3) * 0.007
		var foot := Vector3.UP * (height * 0.5 - 0.014)
		var edge := Vector3.UP * (height * 0.5)
		for dir: float in [-1.0, 1.0]:
			for end: float in [-1.0, 1.0]:
				var corner_point := Vector3(dir * (width * 0.5 + 0.048), y,
						-depth * 0.5 + end * (depth * 0.5 + 0.048))
				var along := (Vector3.LEFT * dir) if dir == end else (Vector3.FORWARD * end)
				var around := (Vector3.FORWARD * end) if dir == end else (Vector3.LEFT * dir)
				var left := w if dir == end else d
				var right := d if dir == end else w
				var rim := [along * left, along * cut, around * cut, around * right]
				var inset := [along * (left + 0.015) + around * 0.05,
						(along + around) * 0.05, (along + around) * 0.05,
						around * (right + 0.015) + along * 0.05]
				for j in 3:
					var a: Vector3 = corner_point + rim[j]
					var b: Vector3 = corner_point + rim[j + 1]
					m.quad(a - foot, b - foot, b + foot, a + foot, &"trim" if j == 1 else &"cream")
					var c: Vector3 = corner_point + inset[j + 1]
					var e: Vector3 = corner_point + inset[j]
					if j == 1:
						m.tri(a + foot, b + foot, e + edge, &"trim")
						m.tri(b - foot, a - foot, e - edge, &"sand")
					else:
						m.quad(a + foot, b + foot, c + edge, e + edge, &"cream")
						m.quad(b - foot, a - foot, e - edge, c - edge, &"sand")
				for j in [0, 3]:
					var outer: Vector3 = corner_point + rim[j]
					var inner: Vector3 = corner_point + inset[j]
					var up := 1.0 if j == 0 else -1.0
					m.quad(outer - foot * up, outer + foot * up,
							inner + edge * up, inner - edge * up, &"limestone")


static func _plinth(m: CityMesh, left: float, right: float) -> void:
	var x := (left + right) * 0.5
	m.box(Vector3(x, 0.11, 0.055), Vector3(right - left, 0.24, 0.11), &"sand")
	m.box(Vector3(x, 0.255, 0.06), Vector3(right - left, 0.06, 0.12), &"trim")


static func _dentils(m: CityMesh, span: float, height: float, front: bool) -> void:
	var count := roundi(span / (0.43 if front else 0.66))
	for i in count:
		var x := span * ((i + 0.5) / count - 0.5)
		m.box(Vector3(x, height - 0.27, 0.058), Vector3(0.16, 0.14, 0.112), &"trim")


static func _mouldings(m: CityMesh, width: float, depth: float, floors: int) -> void:
	for level in range(1, floors):
		var y := STOREY * level
		for side: float in [-1.0, 1.0]:
			var z := -depth * 0.5 + side * depth * 0.5
			var x := side * width * 0.5
			m.box(Vector3(0, y - 0.068, z), Vector3(width + 0.122, 0.07, 0.122), &"cream")
			m.box(Vector3(x, y - 0.068, -depth * 0.5), Vector3(0.122, 0.07, depth - 0.122), &"cream")
			m.box(Vector3(0, y, z), Vector3(width + 0.18, 0.085, 0.18), &"trim")
			m.box(Vector3(x, y, -depth * 0.5), Vector3(0.18, 0.085, depth - 0.18), &"trim")
	var top := STOREY * floors
	m.collider(Vector3(0, top - 0.07, -depth * 0.5), Vector3(width, 0.14, depth))
	m.box(Vector3(0, top - 0.105, -depth * 0.5), Vector3(width + 0.18, 0.07, depth + 0.18), &"cream")
	m.box(Vector3(0, top - 0.035, -depth * 0.5), Vector3(width + 0.26, 0.07, depth + 0.26), &"trim")


static func _openings(m: CityMesh, span: float, side: int, floors: int, style: int, door_x: float) -> void:
	for level in floors:
		var y := level * STOREY
		if side == 0:
			if level == 1 and style < 2:
				continue # The loggia or oriel fills this storey.
			# Pair the pointed ground arches under an arcade. The wider
			# gap by the entrance leaves space for a pot or a shop sign.
			if level == 0 and style % 2 == 0 and span < 10.4:
				CityDoors.door(m, door_x, style)
				CityDoors.window(m, -door_x - 1.88, y, style)
				CityDoors.window(m, -door_x, y, style)
				continue
			var window_style := 3 if style == 2 and level == 1 else style
			var bays := 4 if span >= 10.4 else 3
			var entrance := 0 if door_x < 0.0 else bays - 1
			var pitch := 0.62 * span / (bays - 1)
			for i in bays:
				var x := (i - 0.5 * (bays - 1)) * pitch
				if level == 0 and i == entrance:
					CityDoors.door(m, door_x, style)
				else:
					CityDoors.window(m, x, y, window_style)
		elif side == 2:
			CityDoors.window(m, -span * 0.23, y, style + 4)
			CityDoors.window(m, span * 0.23, y, style + 4)
		else:
			CityDoors.window(m, 0, y, style + 4)
