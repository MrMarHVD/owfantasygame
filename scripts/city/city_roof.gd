class_name CityRoof
extends RefCounted
## Each slope is built in its own frame with +Z pointing out over the gutter.
## Hips and gables share the same shingle courses, clipped to the ridge ends.

const STONE := [&"limestone", &"limestone", &"cream", &"sand"]
const EAVE := 0.16


static func build(m: CityMesh, lot: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) ^ 0x70A71
	var previous := m.frame
	var style: int = lot.style
	var across := style == 2 or (style == 3 and rng.randf() < 0.35)
	var width: float = lot.width * 0.5 + 0.13
	var depth: float = lot.depth * 0.5 + 0.26
	var span := depth if across else width
	var run := width if across else depth
	var hipped := style == 1 or (style == 0 and rng.randf() < 0.75)
	var hip := minf(run, span * rng.randf_range(0.61, 0.85)) if hipped else 0.0
	var ridge := span - hip
	var rise := run * rng.randf_range(0.48, 0.67)
	var base := Vector3(0.0, lot.floors * 3.35, -lot.depth * 0.5)
	var center := previous * Transform3D(Basis(Vector3.UP, PI * 0.5 if across else 0.0), base)
	m.frame = center
	m.box(Vector3.UP * EAVE * 0.5, Vector3(span * 2.0, EAVE, run * 2.0), &"walnut")
	var main: StringName = &"slate_blue" if rng.randf() < 0.55 else &"slate"
	var peak := Vector3(ridge, rise + EAVE, 0.0)
	_caps(m, -Vector3.RIGHT * ridge + Vector3.UP * peak.y, peak)
	for side in [0, 1]:
		m.frame = center.rotated_local(Vector3.UP, side * PI)
		_slope(m, rng, span, run, hip, rise, run, main)
		if hipped:
			for sign_x: float in [-1.0, 1.0]:
				_caps(m, peak, Vector3(span, EAVE, sign_x * run))
		if style < 2 or across:
			_finial(m, peak, style < 3)
		m.frame = m.frame.rotated_local(Vector3.UP, PI * 0.5)
		if hipped:
			_slope(m, rng, run, hip, run, rise, span, main)
		else:
			_gable(m, rng, run, rise, span, 0.26 if across else 0.13)
	m.frame = center
	if rng.randf() < 0.82:
		var chimney_x := span * rng.randf_range(0.26, 0.61) * (-1.0 if rng.randf() < 0.5 else 1.0)
		var chimney_z := run * rng.randf_range(0.19, 0.47) * (-1.0 if rng.randf() < 0.5 else 1.0)
		_chimney(m, rng, chimney_x, chimney_z, peak.y + rng.randf_range(0.24, 0.74))
	m.frame = previous
	if style < 2 and lot.floors >= 2:
		_awning(m, rng, lot, main)


## Continue the roof over CityBalcony's projecting cornice. Extend the head
## into the main slope so the flashing meets even a shallow two-storey roof.
static func _awning(m: CityMesh, rng: RandomNumberGenerator, lot: Dictionary, main: StringName) -> void:
	var original := m.frame
	var enclosed: bool = lot.style == 1
	var span: float = 1.58 if enclosed else lot.width * 0.5 - 0.22
	var edge := 1.33 if enclosed else 1.44
	# Upper rooms have a solid facade above the balcony. Keep the rafters
	# and their collision inside the wall where there is no roof to join.
	var run := edge + (0.56 if lot.floors == 2 else 0.06)
	var rise := 0.65
	m.frame = original.translated_local(Vector3.UP * (6.57 - EAVE))
	_slope(m, rng, span, run, 0.0, rise, edge, main)
	for side: float in [-1.0, 1.0]:
		var toe := Vector3(side * span, EAVE, edge)
		var head := toe + Vector3(0.0, rise, -run)
		var back := toe - Vector3.BACK * run
		if side > 0.0:
			m.tri(toe, back, head, &"limestone")
		else:
			m.tri(toe, head, back, &"limestone")
		_caps(m, toe, head)
	m.frame = original


static func _slope(m: CityMesh, rng: RandomNumberGenerator, span: float, run: float,
		taper: float, rise: float, edge: float, main: StringName) -> void:
	var foot := Vector3(0.0, EAVE, edge)
	var climb := Vector3(0.0, rise, -run)
	var top := foot + climb
	var bottom_half := Vector3.RIGHT * span
	var top_half := Vector3.RIGHT * (span - taper)
	# Dark sarking remains visible in the small joints between stones.
	if span == taper:
		m.tri(foot - bottom_half, foot + bottom_half, top, &"walnut")
	else:
		m.quad(foot - bottom_half, foot + bottom_half, top + top_half, top - top_half, &"walnut")
	m.box(foot + Vector3(0.0, -0.05, 0.022), Vector3(2.0 * span, 0.095, 0.08), &"slate_blue")
	var count := maxi(3, roundi(climb.length() / 0.32))
	var pitch := rng.randf_range(0.39, 0.46)
	for i in count:
		var f := float(i) / count
		var g := float(i + 1) / count
		var lower := foot + climb * f
		var upper := foot + climb * g + Vector3.UP * 0.006
		var lo := span - taper * f
		var hi := span - taper * g
		var x := floorf(-lo / pitch) * pitch - (i % 2) * pitch * 0.5
		while x < lo:
			var left := maxf(x, -lo)
			var right := minf(x + pitch - 0.008, lo)
			if right - left > 0.012:
				var corner := lower + Vector3.UP * rng.randf_range(0.032, 0.052)
				var a := corner + Vector3.RIGHT * left
				var b := corner + Vector3.RIGHT * right
				var c := upper + Vector3.RIGHT * clampf(right, -hi, hi)
				var d := upper + Vector3.RIGHT * clampf(left, -hi, hi)
				var color := main
				var roll := rng.randf()
				if roll < 0.055:
					color = &"slate_light"
				elif roll < 0.31:
					color = &"slate" if main == &"slate_blue" else &"slate_blue"
				# Clip the exposed toes of the eaves. Smaller irregular chips in
				# higher courses keep the slope from reading as a regular grid.
				if c.x - d.x > 0.12 and right - left > 0.18 and (i == 0 or roll > .82):
					var clip := .013 + .032 * roll
					var l := a + Vector3.RIGHT * clip
					var r := b - Vector3.RIGHT * clip
					var p := a.lerp(d, .10)
					var q := b.lerp(c, .10)
					m.quad(l, r, q, p, color)
					m.quad(p, q, c, d, color)
					if i == 0:
						var drop := Vector3.DOWN * (corner.y - lower.y)
						m.quad(l - drop, r - drop, r, l, color)
						m.quad(p - drop, l - drop, l, p, color)
						m.quad(r - drop, q - drop, q, r, color)
				elif c.x - d.x > 0.001:
					m.quad(a, b, c, d, color)
				else:
					m.tri(a, b, c, color)
			x += pitch
		# One shared dark edge per course keeps the slate relief legible at street level.
		if i > 0:
			var half := Vector3.RIGHT * lo
			var lip := lower + Vector3.UP * 0.032
			m.quad(lower - half, lower + half, lip + half, lip - half, &"slate")
	# Inscribe strips in a tapered slope, keeping the collision entirely under the slates.
	var strips := 1 if taper == 0.0 else 4
	var basis := Basis(Vector3.RIGHT, atan2(rise, run))
	for i in strips:
		var size_x := span - taper * float(i + 1) / strips
		if size_x > 0.0:
			var mid := foot + climb * ((i + 0.5) / strips) - basis.y * 0.055
			m.collider(mid, Vector3(2.0 * size_x, 0.15, climb.length() / strips), basis)


## Limestone gable with individual staggered ashlar faces and a louvered oculus.
static func _gable(m: CityMesh, rng: RandomNumberGenerator, run: float, rise: float,
		edge: float, overhang: float) -> void:
	var base := Vector3(0.0, EAVE, edge - overhang)
	var peak := base + Vector3.UP * rise
	var half := Vector3.RIGHT * run
	m.tri(base - half, base + half, peak, &"mortar")
	var rows := ceili(rise / 0.32)
	for i in rows:
		var y := i * rise / rows + 0.007
		var h := rise / rows - 0.014
		var span := run * (1.0 - y / rise)
		var end := maxf(0.0, span - run * h / rise)
		var x := -span
		while x < span:
			var right := minf(span, x + rng.randf_range(0.46, 0.83))
			var p := base + Vector3(0.0, y, rng.randf_range(0.008, 0.026))
			if right - x > 0.02:
				var a := p + Vector3.RIGHT * x
				var b := p + Vector3.RIGHT * right
				var c := p + Vector3(clampf(right, -end, end), h, 0.0)
				var d := p + Vector3(clampf(x, -end, end), h, 0.0)
				var tint: StringName = STONE[rng.randi_range(0, STONE.size() - 1)]
				if c.x - d.x > 0.001:
					m.quad(a, b, c, d, tint)
				else:
					m.tri(a, b, c, tint)
			x = right + 0.014
	var eye := base + Vector3.UP * rise * 0.42
	m.cylinder(eye, eye + Vector3.BACK * 0.095, 0.51, 0.455, &"trim", 16)
	m.cylinder(eye + Vector3.BACK * 0.094, eye + Vector3.BACK * 0.107, 0.36, 0.36, &"shadow", 16)
	for row in range(-3, 4):
		var height := row * 0.09
		var chord := 2.0 * sqrt(0.355 * 0.355 - height * height)
		m.box(eye + Vector3(0.0, height, 0.125), Vector3(chord, 0.045, 0.06), &"blue", Basis(Vector3.RIGHT, 0.3))
	var out := Vector3.BACK * overhang
	for sign_x: float in [-1.0, 1.0]:
		var start := base + half * sign_x
		m.beam(start + out * 0.5, peak + out * 0.5, overhang, 0.15, &"trim")
		_caps(m, start + out, peak + out)


static func _caps(m: CityMesh, a: Vector3, b: Vector3) -> void:
	var count := ceili(a.distance_to(b) / 0.84)
	for i in count:
		var start := a.lerp(b, float(i) / count)
		var end := a.lerp(b, float(i + 1) / count)
		var color := &"slate_light" if i % 4 == 0 else &"slate_blue"
		m.cylinder(start, end, 0.092, 0.13, color, 7)


static func _finial(m: CityMesh, p: Vector3, gilded: bool) -> void:
	var metal := &"gold" if gilded else &"iron"
	m.cylinder(p, p + Vector3.UP * 0.23, 0.13, 0.045, metal, 8)
	m.ball(p + Vector3.UP * 0.245, Vector3(0.108, 0.12, 0.108), metal, 8, 4)
	m.cylinder(p + Vector3.UP * 0.35, p + Vector3.UP * 0.55, 0.054, 0.005, metal, 8)


static func _chimney(m: CityMesh, rng: RandomNumberGenerator, x: float, z: float, height: float) -> void:
	var start := Vector3(x, EAVE, z)
	var neck := Vector3(x, height, z)
	m.box((start + neck) * 0.5, Vector3(0.62, height - EAVE, 0.62), &"mortar")
	var courses := ceili((height - EAVE) / 0.36)
	var h := (height - EAVE) / courses
	for i in courses:
		var pos := start + Vector3.UP * ((i + 0.5) * h)
		var tint: StringName = STONE[rng.randi_range(0, STONE.size() - 1)]
		m.box(pos, Vector3(0.645, h - 0.012, 0.645), tint)
	m.box(neck - Vector3.UP * 0.096, Vector3(0.71, 0.08, 0.71), &"sand")
	m.box(neck, Vector3(0.79, 0.11, 0.79), &"trim")
	m.box(neck + Vector3.UP * 0.067, Vector3(0.55, 0.032, 0.55), &"shadow")
	for dx in [-0.25, 0.25]:
		for dz in [-0.25, 0.25]:
			m.box(neck + Vector3(dx, 0.22, dz), Vector3(0.123, 0.36, 0.123), &"cream")
	var cap := neck + Vector3.UP * 0.42
	m.box(cap - Vector3.UP * 0.06, Vector3(0.73, 0.06, 0.73), &"sand")
	m.box(cap, Vector3(0.83, 0.09, 0.83), &"trim")
	var corner := Vector3(0.42, 0.045, 0.42)
	for i in 4:
		var next := corner.rotated(Vector3.UP, PI * 0.5)
		m.tri(cap + corner, cap + next, cap + Vector3.UP * 0.32, &"sand")
		corner = next
	m.collider((start + cap) * 0.5, Vector3(0.65, cap.y - EAVE, 0.65))
