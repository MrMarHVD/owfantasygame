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


static func door(m: CityMesh, x: float, style: int) -> void:
	var old := m.frame
	m.frame = old.translated_local(Vector3(x, 0, 0))
	const R := 0.65
	const SPRING := 2.07
	var warm := style == 0 or style == 3
	var timber: StringName = &"oak" if warm else &"walnut"
	var grain: StringName = &"wood" if warm else &"bark"
	m.box(Vector3(0, .07, .30), Vector3(1.89, .16, .64), &"limestone")
	m.box(Vector3(0, .22, .19), Vector3(1.81, .14, .42), &"trim")
	m.collider(Vector3(0, .135, .17), Vector3(1.81, .27, .38))
	# A semicircular timber leaf fits under a taller, pointed stone tympanum.
	_arch(m, R, SPRING, .22, &"cream")
	m.box(Vector3(0, 1.18, .037), Vector3(2 * R, 1.78, .022), &"shadow")
	for side in [-1.0, 1.0]:
		var s: float = side
		var post := s * .756
		m.box(Vector3(post, 1.18, .091), Vector3(.212, 1.78, .18), &"limestone")
		m.box(Vector3(post, .48, .14), Vector3(.269, .38, .27), &"sand")
		m.box(Vector3(post, .675, .16), Vector3(.254, .075, .29), &"trim")
		m.cylinder(Vector3(post, .71, .184), Vector3(post, 1.90, .184), .089, .073, &"marble")
		m.cylinder(Vector3(post, 1.9, .184), Vector3(post, 2.035, .184), .08, .145, &"trim", 8)
		m.box(Vector3(post, 2.043, .15), Vector3(.33, .081, .34), &"cream")
		# Continue grain across the spring line and taper the stave ends into the arch.
		for i in 20:
			var a := acos(1.0 - i * .05)
			var b := acos(1.0 - (i + 1) * .05)
			var p := Vector3(s * R * cos(a), SPRING + R * sin(a), .054)
			var q := Vector3(s * R * cos(b), SPRING + R * sin(b), .054)
			_face(m, Vector3(p.x, .29, p.z), p, q, Vector3(q.x, .29, q.z), s,
					grain if (i >= 4 and i < 8) or (i >= 16 and s < 0) else timber)
		for i in range(1, 5):
			var u := i * R / 5
			_strip(m, Vector2(s * u, .29), Vector2(s * u, SPRING + sqrt(R * R - u * u)),
					.009, .058, &"shadow")
		for y in [.57, 1.81, 2.24]:
			var h: float = y
			_strip(m, Vector2(s * .09, h), Vector2(s * .628, h), .047, .066, &"iron")
			_diamond(m, s * .115, h, .071, .07, &"iron")
			for pin in [.13, .29, .49, .589]:
				_diamond(m, s * float(pin), h, .019, .074, &"gold")
		for i in 3:
			var v := Vector2(0, 2.744 + i * .042)
			var tip := v + Vector2(s * (.177 - i * .048), .075)
			_strip(m, v, tip, .016, .056, &"gold")
			_diamond(m, tip.x, tip.y, .029, .061, &"gold")
	_strip(m, Vector2(0, .29), Vector2(0, 2.72), .016, .059, &"shadow")
	_strip(m, Vector2(0, 2.72), Vector2(0, 2.9), .016, .059, &"gold")
	_diamond(m, 0, 1.422, .091, .077, &"iron")
	m.cylinder(Vector3(0, 1.418, .05), Vector3(0, 1.418, .165), .043, .034, &"gold", 8)
	var center := Vector3(0, 1.31, .134)
	for i in 12:
		var a := Vector2.from_angle(i * TAU / 12) * .106
		var b := Vector2.from_angle((i + 1) * TAU / 12) * .106
		m.cylinder(center + Vector3(a.x, a.y, 0), center + Vector3(b.x, b.y, 0),
				.018, .018, &"iron", 5)
	m.frame = old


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
	for i in 12:
		var y := height * ((i + .5) / 12 - .5)
		m.box(Vector3(0, y, .032), Vector3(.336, height / 12, .031),
				&"blue", Basis(Vector3.RIGHT, -.42))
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
			for j in range(1, MOULDING.size()):
				var profile: Vector2 = MOULDING[j]
				var c := _arc_point(r + profile.x, shift, profile.y, t, s, spring)
				var d := _arc_point(r + profile.x, shift, profile.y, u, s, spring)
				var stone: StringName = &"trim"
				if j == 1 or j == 7:
					stone = &"sand"
				elif j == 4:
					stone = &"cream" if i % 3 == 0 else &"limestone"
				_face(m, a, c, d, b, s, stone)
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
