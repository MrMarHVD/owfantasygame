class_name CityDoors
extends RefCounted
## Stone reveals, timber portals and leaded windows. The wall ends at z=.025.
## The deep outer moulding casts shadows across the inset joinery.


## Each pair is a radial offset and a depth. The same profile sweeps a
## semicircle or a pair of circular arcs meeting at a Gothic point.
const MOULDING := [
	Vector2(0, .024), Vector2(0, .153), Vector2(.039, .190), Vector2(.06, .165),
	Vector2(.154, .181), Vector2(.177, .228), Vector2(.218, .228), Vector2(.218, .012)
]


## Keep the fanlight and casing on the facade when the leaf swings inwards.
static func door(m: CityMesh, x: float, style: int) -> void:
	var old := m.frame
	m.frame = old.translated_local(Vector3(x, 0, 0))
	const R := .65
	const SPRING := 2.24
	const SHIFT := .06
	var timber := &"oak" if style == 0 or style == 3 else &"walnut"
	# A gently sloping collision surface joins the street to the raised floor.
	m.box(Vector3(0, .02, .18), Vector3(1.87, .10, .88), &"limestone")
	var slope := Basis(Vector3.RIGHT, atan2(.044, .88))
	m.collider(Vector3(0, .02, .18) - slope.y * .05, Vector3(1.84, .10, .882), slope)
	_arch(m, R, SPRING, SHIFT, &"glass")
	m.box(Vector3(0, 2.278, .058), Vector3(1.31, .076, .112), timber)
	for side: float in [-1.0, 1.0]:
		var post := side * .756
		m.box(Vector3(post, 1.155, .091), Vector3(.212, 2.17, .18), &"limestone")
		m.box(Vector3(post, .265, .14), Vector3(.267, .39, .27), &"sand")
		m.box(Vector3(post, .495, .16), Vector3(.254, .075, .29), &"trim")
		m.cylinder(Vector3(post, .53, .184), Vector3(post, 2.03, .184), .089, .073, &"marble")
		m.cylinder(Vector3(post, 2.03, .184), Vector3(post, 2.165, .184), .08, .145, &"trim", 8)
		m.box(Vector3(post, 2.202, .15), Vector3(.33, .076, .34), &"cream")
		for i in range(1, 4):
			var end := _arc_point(R, SHIFT, .062, i / 4.0, side, SPRING)
			_strip(m, Vector2(0, SPRING), Vector2(end.x, end.y), .025, end.z, timber)
			_diamond(m, end.x * .78, lerpf(SPRING, end.y, .78), .035, .07, &"gold")
	m.box(Vector3(0, 2.625, .068), Vector3(.038, .643, .034), timber)
	_diamond(m, 0, 2.751, .089, .09, &"gold")
	_diamond(m, 0, 2.751, .054, .094, &"navy")
	m.frame = old


## Build a separate leaf in doorway space. The pivot is on its inside corner.
static func leaf(m: CityMesh, style: int) -> void:
	var old := m.frame
	var warm := style == 0 or style == 3
	var timber := &"oak" if warm else &"walnut"
	var grain := &"wood" if warm else &"bark"
	var hinge := -1.0 if style % 2 == 0 else 1.0
	var center := Vector3(0, 1.157, -.214)
	m.collider(center, Vector3(1.28, 2.15, .072))
	m.box(center, Vector3(1.289, 2.15, .060), &"shadow")
	for i in 10:
		var offset := Vector3((i - 4.5) * .129, 0, 0)
		m.box(center + offset, Vector3(.124, 2.15, .072), grain if i in [2, 5, 6] else timber)

	# Long iron strap hinges, hammered brass studs and matching ring handles.
	for y: float in [.394, 1.90]:
		m.box(Vector3(hinge * .237, y, -.17), Vector3(.818, .061, .02), &"iron")
		# The split ends of each strap curl back towards the hinge.
		for side: float in [-1.0, 1.0]:
			var prev := Vector2(-hinge * .089, y)
			for i in 10:
				var angle := i * .51
				var r := .119 - i * .007
				var next := Vector2(hinge * (-.238 - sin(angle) * r),
						y + side * (.139 - cos(angle) * r))
				_strip(m, prev, next, .042 - i * .002, -.158, &"iron")
				prev = next
			_diamond(m, prev.x, prev.y, .023, -.153, &"gold")
		_diamond(m, -hinge * .172, y, .081, -.156, &"iron")
		for x: float in [-.17, .032, .25, .46, .587]:
			_diamond(m, hinge * x, y, .019, -.154, &"gold")
		m.cylinder(Vector3(hinge * .643, y - .084, -.25),
				Vector3(hinge * .643, y + .084, -.25), .023, .023, &"iron", 8)
		m.box(Vector3(0, y, -.272), Vector3(1.25, .107, .044), grain)
	# Inlaid key plate and ward below the pull.
	var lock := -hinge * .451
	_diamond(m, lock, .911, .091, -.173, &"iron")
	_diamond(m, lock, .911, .059, -.17, &"gold")
	_diamond(m, lock, .927, .018, -.167, &"shadow")
	_strip(m, Vector2(lock, .882), Vector2(lock, .926), .016, -.166, &"shadow")
	_ring(m, lock, -.178)
	m.beam(Vector3(hinge * .538, .448, -.271), Vector3(-hinge * .538, 1.846, -.271),
			.098, .042, timber)
	m.frame = old.rotated_local(Vector3.UP, PI)
	_ring(m, hinge * .451, .25)
	m.frame = old


static func _ring(m: CityMesh, x: float, z: float) -> void:
	_diamond(m, x, 1.224, .105, z + .003, &"iron")
	m.cylinder(Vector3(x, 1.22, z), Vector3(x, 1.22, z + .084), .046, .031, &"gold", 8)
	var center := Vector3(x, 1.144, z + .067)
	# A single bent bar has no buried end caps between the segments.
	var radial := Vector3.RIGHT
	for i in 16:
		var angle := (i + 1) * TAU / 16
		var next := Vector3(cos(angle), sin(angle), 0)
		var node := Vector2(.095, 0)
		for j in 5:
			var tip := Vector2(.081, 0) + Vector2.from_angle((j + 1) * TAU / 5) * .014
			m.quad(center + radial * node.x + Vector3.BACK * node.y,
					center + next * node.x + Vector3.BACK * node.y,
					center + next * tip.x + Vector3.BACK * tip.y,
					center + radial * tip.x + Vector3.BACK * tip.y, &"iron")
			node = tip
		radial = next


## Styles 0 and 2 are pointed, 1 and 3 use shutters, 4+ use the alley version.
static func window(m: CityMesh, x: float, y: float, style: int) -> void:
	var old := m.frame
	m.frame = old.translated_local(Vector3(x, y, 0))
	if style >= 4:
		_service_window(m)
		m.frame = old
		return
	var shuttered := style % 2 == 1
	var r := .428 if shuttered else .548
	var spring := 2.21 if shuttered else 2.065
	var shift := 0.0 if shuttered else .154
	var mid := (spring + .85) * .5
	var frame_wood: StringName = &"wood" if style < 2 else &"walnut"
	var height := spring - .85
	_arch(m, r, spring, shift, &"glass")
	m.box(Vector3(0, mid, .031), Vector3(2 * r, height, .028), &"glass")
	m.box(Vector3(0, .791, .16), Vector3(2 * r + .62, .118, .36), &"trim")
	m.box(Vector3(0, .703, .111), Vector3(2 * r + .475, .066, .245), &"limestone")
	for side in [-1.0, 1.0]:
		var s: float = side
		var post := s * (r + .10)
		m.box(Vector3(post, mid, .102), Vector3(.20, height, .19), &"limestone")
		m.box(Vector3(post, spring - .036, .135), Vector3(.29, .085, .282), &"trim")
		if shuttered:
			_shutter(m, s, mid, height, style)
		else:
			m.cylinder(Vector3(post, .85, .196), Vector3(post, spring - .174, .196),
					.056, .05, &"trim", 7)
			m.cylinder(Vector3(post, spring - .174, .196), Vector3(post, spring - .07, .196),
					.05, .101, &"cream", 7)
			m.box(Vector3(post, .916, .143), Vector3(.194, .134, .271), &"cream")
		# Fanlights in the head of the arch.
		for i in range(1, 4 if style != 0 else 2):
			var point := _arc_point(r, shift, .07, i * .25, s, spring)
			_strip(m, Vector2(0, spring), Vector2(point.x, point.y), .022, .066, frame_wood)
		if shuttered:
			for i in range(1, 4):
				var h := .85 + height * i / 4
				_strip(m, Vector2(0, h), Vector2(s * r, h), .034, .058, frame_wood)
		else:
			# Clip the lead cames to the straight part of the opening.
			for i in range(-6, 6):
				var intercept := .85 + height * i / 5
				var lo := maxf(-r, (.85 - intercept) / 1.48 - r)
				var hi := minf(r, (spring - intercept) / 1.48 - r)
				if lo < hi:
					_strip(m, Vector2(s * lo, intercept + (lo + r) * 1.48),
							Vector2(s * hi, intercept + (hi + r) * 1.48), .014,
							.059 + s * .001, &"shadow")
	var top := spring + sqrt(r * (r + 2 * shift))
	if style == 0:
		# Four cusped lobes between the fanlight and the pointed crown.
		var center := Vector2(0, spring + .334)
		for i in 4:
			var theta := i * PI * .5
			var pivot := center + Vector2.from_angle(theta) * .133
			for j in 8:
				var a := Vector2.from_angle(theta + (j - 4) * PI * .1875)
				var b := Vector2.from_angle(theta + (j - 3) * PI * .1875)
				var origin := Vector3(pivot.x, pivot.y, .075)
				var p := Vector3(a.x, a.y, 0)
				var q := Vector3(b.x, b.y, 0)
				m.quad(origin + p * .081, origin + p * .109,
						origin + q * .109, origin + q * .081, &"sand")
			var arm := .47 if i % 2 == 0 else .355
			_strip(m, center + Vector2.from_angle(theta) * .22,
					center + Vector2.from_angle(theta) * arm, .031, .079, &"wood")
		top = spring
	m.box(Vector3(0, (.85 + top) * .5, .074), Vector3(.051, top - .85, .056), frame_wood)
	m.box(Vector3(0, spring, .084), Vector3(2 * r, .058, .049), frame_wood)
	m.frame = old


static func _shutter(m: CityMesh, s: float, mid: float, height: float, style: int) -> void:
	var old := m.frame
	m.frame = old * Transform3D(Basis(Vector3.UP, s * .31), Vector3(.856 * s, mid, .178))
	m.box(Vector3.ZERO, Vector3(.394, height, .06), &"navy")
	# Only the slat face and lower bevel show between the timber stiles.
	var half := Vector3.RIGHT * .155
	for i in 12:
		var low := Vector3(0, height * (i / 12.0 - .5), .076)
		var high := low + Vector3(0, height / 12, -.049)
		var lip := low - Vector3(0, .009, .018)
		m.quad(low - half, low + half, high + half, high - half, &"blue")
		m.quad(lip - half, lip + half, low + half, low - half, &"blue")
	for j in [-1.0, 1.0]:
		var sign_x: float = j
		m.box(Vector3(.173 * sign_x, 0, .053), Vector3(.054, height, .046), &"blue")
		var level := sign_x * height * .38
		m.box(Vector3(-s * .045, level, .084), Vector3(.318, .043, .02), &"iron")
		_diamond(m, s * .093, level, .035, .098, &"gold" if style == 3 else &"iron")
	m.frame = old


static func _arch(m: CityMesh, r: float, spring: float, shift: float, fill: StringName) -> void:
	for side in [-1.0, 1.0]:
		var s: float = side
		for i in 8:
			var t := i / 8.0
			var u := (i + 1) / 8.0
			var a := _arc_point(r, shift, .045, t, s, spring)
			var b := _arc_point(r, shift, .045, u, s, spring)
			m.tri(Vector3(0, spring, .045), a if s > 0 else b, b if s > 0 else a, fill)
			a.z = MOULDING[0].y
			b.z = MOULDING[0].y
			# The proud capstone at the crown and alternating inset voussoirs
			# catch raking light along the stepped face of the arch.
			var relief := .028 if i == 7 else (.008 if i % 2 else .0)
			var previous := .0 if i % 2 else .008
			var seam := Vector3.BACK * (previous - relief)
			for j in range(1, MOULDING.size()):
				var profile: Vector2 = MOULDING[j]
				var c := _arc_point(r + profile.x, shift, profile.y, t, s, spring)
				var d := _arc_point(r + profile.x, shift, profile.y, u, s, spring)
				if j in [3, 4]:
					c.z += relief
					d.z += relief
				var stone: StringName = &"trim"
				if j == 1 or j == 7:
					stone = &"sand"
				elif j == 4:
					stone = &"cream" if i % 3 == 0 else &"limestone"
					if i == 7:
						stone = &"marble"
				_face(m, a, c, d, b, s, stone)
				if i > 0:
					if j == 3:
						m.tri(a, c, c + seam, &"sand")
					elif j == 4:
						m.quad(a, c, c + seam, a + seam, &"sand")
					elif j == 5:
						m.tri(a, c, a + seam, &"sand")
				a = c
				b = d


static func _arc_point(r: float, shift: float, depth: float, t: float, s: float,
		spring: float) -> Vector3:
	var radius := r + shift
	var angle := t * acos(shift / radius)
	return Vector3(s * (radius * cos(angle) - shift), spring + radius * sin(angle), depth)


static func _face(m: CityMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, s: float,
		mat: StringName) -> void:
	if s > 0:
		m.quad(a, b, c, d, mat)
	else:
		m.quad(d, c, b, a, mat)


static func _diamond(m: CityMesh, x: float, y: float, r: float, depth: float,
		mat: StringName) -> void:
	m.quad(Vector3(x - r, y, depth), Vector3(x, y - r, depth), Vector3(x + r, y, depth),
			Vector3(x, y + r, depth), mat)


static func _strip(m: CityMesh, a: Vector2, b: Vector2, width: float, depth: float,
		mat: StringName) -> void:
	var delta := (b - a).normalized() * (width * .5)
	var across := Vector3(-delta.y, delta.x, 0)
	var p := Vector3(a.x, a.y, depth)
	var q := Vector3(b.x, b.y, depth)
	m.quad(p - across, q - across, q + across, p + across, mat)


## A smaller arch with plain stone edging for narrow alleys and courtyards.
static func _service_window(m: CityMesh) -> void:
	m.box(Vector3(0, 1.635, .03), Vector3(.818, 1.21, .03), &"glass")
	m.box(Vector3(0, .985, .081), Vector3(1.25, .115, .226), &"limestone")
	for side in [-1.0, 1.0]:
		var s: float = side
		m.box(Vector3(s * .48, 1.635, .054), Vector3(.14, 1.21, .153), &"trim")
		for i in 4:
			var a := _arc_point(.41, 0, .045, i * .25, s, 2.24)
			var b := _arc_point(.41, 0, .045, (i + 1) * .25, s, 2.24)
			m.tri(Vector3(0, 2.24, .045), a if s > 0 else b, b if s > 0 else a, &"glass")
			var c := _arc_point(.55, 0, .13, i * .25, s, 2.24)
			var d := _arc_point(.55, 0, .13, (i + 1) * .25, s, 2.24)
			_face(m, a, c, d, b, s, &"trim")
			_face(m, c, c - Vector3.BACK * .13, d - Vector3.BACK * .13, d, s, &"sand")
	m.box(Vector3(0, 1.84, .061), Vector3(.046, 1.62, .04), &"oak")
	m.box(Vector3(0, 2.227, .06), Vector3(.82, .047, .054), &"oak")
	_strip(m, Vector2(-.41, 1.62), Vector2(.41, 1.62), .033, .061, &"oak")
