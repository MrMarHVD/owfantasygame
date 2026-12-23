class_name CityBalcony
extends RefCounted
## Upper-floor arcades and enclosed projecting oriels. Detail is in local
## metres, so the corner columns, return arches and sill stay aligned.

const SILL := 4.13
const LINTEL := 6.22


static func build(m: CityMesh, lot: Dictionary) -> void:
	var enclosed: bool = lot.style == 1
	var span: float = 2.64 if enclosed else lot.width - 0.96
	var bays := 3 if enclosed else maxi(3, roundi(span / 1.95))
	var depth := 1.07 if enclosed else 1.18
	var pitch := span / bays
	var spring := 5.47 if enclosed else 5.13
	# Cornices step outward above and below the open bays.
	_course(m, span, depth, 3.16, 0.11, 0.10, &"sand")
	_course(m, span, depth, 3.24, 0.06, 0.17, &"trim")
	_course(m, span, depth, 3.32, 0.10, 0.13, &"limestone")
	_course(m, span, depth, 3.40, 0.06, 0.20, &"marble")
	_course(m, span, depth, 6.26, 0.10, 0.14, &"limestone")
	_course(m, span, depth, 6.34, 0.08, 0.20, &"trim")
	_course(m, span, depth, 6.41, 0.06, 0.24, &"marble")
	_course(m, span, depth, 6.49, 0.10, 0.26, &"slate_blue")
	for i in bays + 1:
		var x := pitch * i - span * 0.5
		_column(m, x, depth, spring, enclosed)
		_bracket(m, x, depth, enclosed)
		if i < bays and not enclosed:
			_french_doors(m, x + pitch * 0.5, pitch)
	if enclosed:
		# The side windows are recessed into the facade behind the oriel.
		for side in [-1.0, 1.0]:
			CityDoors.window(m, side * (lot.width * 0.25 + 0.70), 3.35, 1)
		m.box(Vector3(0, 4.81, 0.43), Vector3(span - 0.40, 2.78, 0.86), &"shadow")
	var original := m.frame
	m.frame = original.translated_local(Vector3(0, 0, depth))
	_arcade(m, span, bays, spring, enclosed)
	for side in [-1.0, 1.0]:
		var pivot := Vector3(side * span * 0.5, 0, depth * 0.5)
		m.frame = original * Transform3D(Basis(Vector3.UP, side * PI * 0.5), pivot)
		_arcade(m, depth, 1, spring, enclosed)
		m.box(Vector3(-side * depth * 0.5, 4.81, 0), Vector3(0.19, 2.78, 0.20), &"cream")
	m.frame = original


static func _course(m: CityMesh, span: float, depth: float, y: float, height: float,
		overhang: float, stone: StringName) -> void:
	m.box(Vector3(0, y, (depth + overhang) * 0.5),
			Vector3(span + 2.0 * overhang, height, depth + overhang), stone)


static func _column(m: CityMesh, x: float, z: float, spring: float, enclosed: bool) -> void:
	var r := 0.072 if enclosed else 0.101
	var foot := Vector3(x, SILL, z)
	var head := Vector3(x, spring, z)
	m.box(foot + Vector3.UP * 0.04, Vector3(2.7 * r, 0.08, 2.7 * r), &"cream")
	m.cylinder(foot + Vector3.UP * 0.08, foot + Vector3.UP * 0.15, r * 1.32, r, &"trim")
	m.cylinder(foot + Vector3.UP * 0.15, head - Vector3.UP * 0.20, r, r * 0.83, &"marble")
	m.cylinder(head - Vector3.UP * 0.20, head - Vector3.UP * 0.16, r, r * 1.16, &"cream")
	m.cylinder(head - Vector3.UP * 0.16, head - Vector3.UP * 0.05, r, r * 1.58, &"trim")
	# Eight folded leaves flare away from the bell of the capital.
	for i in 8:
		var outward := Vector3.BACK.rotated(Vector3.UP, i * TAU / 8.0)
		var tangent := Vector3.UP.cross(outward) * r * 0.43
		var base := head + outward * r - Vector3.UP * 0.177
		var crown := head + outward * r * 1.74 - Vector3.UP * 0.057
		var vein := head + outward * r * 1.69 - Vector3.UP * 0.107
		var fold := head + outward * r * 1.48 - Vector3.UP * 0.084
		m.quad(base, fold + tangent, crown, vein, &"marble")
		m.quad(base, vein, crown, fold - tangent, &"trim")
	m.box(head - Vector3.UP * 0.025, Vector3(3.2 * r, 0.05, 3.2 * r), &"marble")
	m.box(Vector3(x, 3.75, z), Vector3(2.6 * r, 0.65, 2.7 * r), &"cream")


static func _bracket(m: CityMesh, x: float, depth: float, enclosed: bool) -> void:
	# Concave carved support with a rolled tip under the projecting stone deck.
	var h := 0.54 if enclosed else 0.31
	var profile := [Vector2(0, 0), Vector2(0, -h), Vector2(0.18, -h),
			Vector2(0.26, -0.61 * h), Vector2(0.46, -0.38 * h),
			Vector2(0.74, -0.31 * h), Vector2(0.91, 0)]
	var origin := Vector3(x, 3.11, 0)
	var half := Vector3.RIGHT * 0.115
	for i in profile.size() - 1:
		var a := origin + Vector3(0, profile[i].y, profile[i].x * depth)
		var b := origin + Vector3(0, profile[i + 1].y, profile[i + 1].x * depth)
		m.quad(a - half, a + half, b + half, b - half, &"cream")
		if i > 0:
			m.tri(origin + half, b + half, a + half, &"trim")
			m.tri(origin - half, a - half, b - half, &"trim")
	var scroll := origin + Vector3(0, -0.055, 0.84 * depth)
	m.cylinder(scroll - half, scroll + half, 0.105, 0.105, &"marble")
	m.box(origin + Vector3(0, -h, 0.11), Vector3(0.25, 0.065, 0.26), &"trim")


static func _arcade(m: CityMesh, span: float, bays: int, spring: float, enclosed: bool) -> void:
	var pitch := span / bays
	var width := 0.48 if enclosed else 0.32
	m.box(Vector3(0, 4.075, 0), Vector3(span, 0.11, width), &"marble")
	m.box(Vector3(0, 3.49, 0), Vector3(span, 0.12, 0.29), &"trim")
	for i in bays:
		var x := (i + 0.5) * pitch - span * 0.5
		var panels := maxi(1, roundi(pitch / 0.58))
		var panel_width := pitch / panels
		for j in panels:
			_quatrefoil(m, x + (j + 0.5) * panel_width - pitch * 0.5, panel_width)
		if enclosed:
			_glazing(m, x, pitch)
		_arch(m, x, pitch, spring, enclosed)


## Pierce the stone parapet with a four-lobed hole. The outer loop follows the
## square's perimeter, including its corners, for a continuous strip of stone.
static func _quatrefoil(m: CityMesh, x: float, width: float) -> void:
	var center := Vector3(x, 3.785, 0.102)
	var inset := Vector3.FORWARD * 0.18
	var edge := Vector3.ZERO
	var rim := Vector3.ZERO
	for i in 17:
		var angle := i * TAU / 16.0
		var spoke := Vector3(cos(angle) * width, sin(angle) * 0.47, 0)
		var outer := center + 0.5 * spoke / maxf(absf(cos(angle)), absf(sin(angle)))
		var inner := center + spoke * (0.326 + 0.082 * cos(4.0 * angle))
		if i > 0:
			m.quad(edge, outer, inner, rim, &"trim")
			m.quad(rim, inner, inner + inset, rim + inset, &"cream")
			m.quad(edge + inset, rim + inset, inner + inset, outer + inset, &"limestone")
		edge = outer
		rim = inner


## Project the arch mouldings in steps. The inner edge, keystone and
## surrounding spandrel share the same pointed elliptical construction.
static func _arch(m: CityMesh, x: float, pitch: float, spring: float, enclosed: bool) -> void:
	var r := pitch * 0.5 - (0.071 if enclosed else 0.102)
	var rise := LINTEL - spring - 0.14
	var offset := 0.56 if enclosed else 0.13
	var angle := acos(offset / (1.0 + offset))
	var cut := Vector3.FORWARD * 0.20
	var origin := Vector3(x, spring, 0.10)
	for sign_x in [-1.0, 1.0]:
		var prev := Vector3.ZERO
		var prev_lip := Vector3.ZERO
		var prev_edge := Vector3.ZERO
		var prev_top := Vector3.ZERO
		for i in 9:
			var theta := angle * i / 8.0
			var u: float = sign_x * ((1.0 + offset) * cos(theta) - offset)
			var v := sin(theta) / sin(angle)
			var p := origin + Vector3(r * u, rise * v, 0)
			var lip := p + Vector3(0.035 * u, 0.054 * v, 0.052)
			var edge := origin + Vector3(0.5 * pitch * u, (rise + 0.109) * v, 0)
			var top := Vector3(edge.x, LINTEL, edge.z)
			if i > 0:
				var stone := &"cream" if i % 3 == 0 else &"limestone"
				if sign_x > 0.0:
					m.quad(prev, p, p + cut, prev + cut, &"sand")
					m.quad(prev, prev_lip, lip, p, &"marble")
					m.quad(prev_lip, prev_edge, edge, lip, &"trim")
					m.quad(prev_edge, prev_top, top, edge, stone)
					m.quad(prev + cut, p + cut, top + cut, prev_top + cut, &"cream")
				else:
					m.quad(p, prev, prev + cut, p + cut, &"sand")
					m.quad(p, lip, prev_lip, prev, &"marble")
					m.quad(lip, edge, prev_edge, prev_lip, &"trim")
					m.quad(edge, top, prev_top, prev_edge, stone)
					m.quad(p + cut, prev + cut, prev_top + cut, top + cut, &"cream")
			prev = p
			prev_lip = lip
			prev_edge = edge
			prev_top = top
	m.box(Vector3(x, LINTEL - 0.076, 0.055), Vector3(0.105, 0.165, 0.225), &"marble")


static func _glazing(m: CityMesh, x: float, pitch: float) -> void:
	m.box(Vector3(x, 5.12, -0.15), Vector3(pitch, 2.20, 0.04), &"glass")
	m.box(Vector3(x, 5.14, -0.114), Vector3(0.052, 2.08, 0.047), &"oak")
	m.box(Vector3(x, 5.46, -0.113), Vector3(pitch, 0.055, 0.054), &"oak")
	# Two crossing runs of diamond leading clipped at the edge of each light.
	for side in [-1.0, 1.0]:
		for row in range(-3, 9):
			var y := SILL + row * 0.26
			var start := maxf(0, (SILL - y) / 0.78)
			var end := minf(1, (LINTEL - y) / 0.78)
			if end - start < 0.01:
				continue
			var a := Vector3(x + side * pitch * (start - 0.5), y + 0.78 * start, -0.124)
			var b := Vector3(x + side * pitch * (end - 0.5), y + 0.78 * end, -0.124)
			var strip := Vector3.UP * 0.016
			if side > 0.0:
				m.quad(a, b, b + strip, a + strip, &"iron")
			else:
				m.quad(b, a, a + strip, b + strip, &"iron")


static func _french_doors(m: CityMesh, x: float, pitch: float) -> void:
	var width := pitch * 0.72
	m.box(Vector3(x, 4.64, 0.054), Vector3(width + 0.14, 2.46, 0.096), &"oak")
	m.box(Vector3(x, 4.64, 0.105), Vector3(width, 2.32, 0.02), &"glass")
	m.box(Vector3(x, 4.64, 0.13), Vector3(0.055, 2.32, 0.04), &"walnut")
	for y in [4.22, 5.04, 5.78]:
		m.box(Vector3(x, y, 0.126), Vector3(width, 0.052, 0.04), &"wood")
	m.box(Vector3(x + pitch * 0.5, 6.10, 0.56), Vector3(0.14, 0.27, 1.08), &"wood")
	for side in [-1.0, 1.0]:
		# Pleated cloth tied back at the lower third of each opening.
		var edge: float = x + side * width * 0.5
		var top := Vector3(edge, 5.88, 0.20)
		var waist := Vector3(edge, 4.38, 0.22)
		var hem := Vector3(edge, 3.49, 0.25)
		for i in range(1, 9):
			var t: float = -side * i / 8.0
			var fold := 0.046 * (i % 2)
			var a := Vector3(edge + 0.28 * width * t, 5.88, 0.20 + fold)
			var b := Vector3(edge + 0.092 * t, 4.38, 0.22 + fold * 0.4)
			var c := Vector3(edge + 0.26 * t, 3.49 + fold, 0.25 + fold)
			if side > 0.0:
				m.quad(top, a, b, waist, &"linen")
				m.quad(waist, b, c, hem, &"linen")
			else:
				m.quad(a, top, waist, b, &"linen")
				m.quad(b, waist, hem, c, &"linen")
			top = a
			waist = b
			hem = c
		m.box(Vector3(edge - side * 0.046, 4.38, 0.24), Vector3(0.118, 0.046, 0.06), &"gold")
