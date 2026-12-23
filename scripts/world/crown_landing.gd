extends RefCounted
## Crescent Beach landing. Distances along the wharf start at the landward
## sill. Keep the middle lane clear for the first view through the standards.

const Joinery := preload("res://scripts/city/city_joinery.gd")
const Banners := preload("res://scripts/world/crown_banners.gd")
const STANDARDS := [4, 32, 58, 94, 124]
const SILL := 607.316
const SIDES := [-1.0, 1.0]
const BERTHS := [Vector2(-13, 48), Vector2(13, 76), Vector2(-13, 112)]


static func build(parent: Node3D) -> void:
	var landing := Node3D.new()
	landing.name = "SouthLanding"
	landing.position.z = SILL
	parent.add_child(landing)
	var flags := MultiMesh.new()
	flags.transform_format = MultiMesh.TRANSFORM_3D
	flags.mesh = Banners.cloth()
	flags.instance_count = STANDARDS.size() * 2
	var frames: Array[Transform3D] = []
	var finish := HighroadTown.create_finish()
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(WorldGen.chunk_coord_for(landing.position), 7251)
	for section in 4:
		var m := CityMesh.new()
		var start := section * 32
		if section == 0:
			# One level walk surface across all four timber batches.
			m.collider(Vector3(0, 1.77, 64), Vector3(20, .46, 128))
		_floor(m, rng, start)
		for z in range(start + 2, start + 32, 4):
			_bent(m, rng, z)
		for z: int in STANDARDS:
			if z >= start and z < start + 32:
				for side: float in SIDES:
					var rod := _standard(m, Vector3(side * 6.7, 2, z))
					var frame := Transform3D(Basis.from_scale(Vector3.ONE * .303), rod)
					flags.set_instance_transform(frames.size(), frame)
					frames.append(frame)
		for berth: Vector2 in BERTHS:
			if berth.y >= start and berth.y < start + 32:
				_cutter(m, berth)
		for spot: Vector2 in [Vector2(8, 16), Vector2(-7, 40), Vector2(7, 53),
				Vector2(-7.8, 66), Vector2(7, 69), Vector2(7.8, 83),
				Vector2(-7, 104), Vector2(7, 116), Vector2(-8, 120)]:
			if spot.y >= start and spot.y < start + 32:
				_cargo(m, rng, spot)
		m.instantiate(landing, "Wharf%d" % section, finish)
	var standards := MultiMeshInstance3D.new()
	standards.name = "LandingStandards"
	standards.multimesh = flags
	standards.set_meta(&"blast_frames", frames)
	standards.extra_cull_margin = .4
	landing.add_child(standards)


## Stagger the butt joints over the stringers. Slightly irregular saw cuts,
## sun-greyed edges and pairs of iron spikes break up the long perspective.
static func _floor(m: CityMesh, rng: RandomNumberGenerator, start: int) -> void:
	for x in range(-10, 11, 2):
		m.box(Vector3(x * .985, 1.68, start + 16), Vector3(.3, .34, 32), &"wood")
	var z := float(start)
	for row in 100:
		var end := start + (row + 1) * .32
		if row < 99:
			end += rng.randf_range(-.037, .037)
		var x := -10.0
		while x < 10:
			var right := x + (6.0 if rng.randf() < .55 else 4.0)
			if right > 6:
				right = 10.0
			var top := 2.008 if z < 5.0 else rng.randf_range(1.997, 2.008)
			var center := Vector3((x + right) * .5, top - .08, (z + end) * .5)
			var size := Vector3(right - x - .012, .16, end - z - .009)
			var first := m.vertices.size()
			Joinery.board(m, center, size, &"oak", rng.randf_range(.005, .012))
			var faded := rng.randf_range(.13, .36)
			for i in range(first, m.vertices.size()):
				var c := m.colors[i]
				var bleach := faded + .018 * absf(m.vertices[i].x)
				m.colors[i] = c.lerp(Color(.66, .59, .50, c.a), bleach)
			for edge: float in [x + .099, right - .099]:
				var nail := Vector3(edge + rng.randf_range(-.018, .018), top + .003, center.z)
				m.quad(nail + Vector3(-.014, 0, .014), nail + Vector3(.014, 0, .014),
						nail + Vector3(.014, 0, -.014), nail + Vector3(-.014, 0, -.014), &"iron")
			x = right
		z = end


## A pile bent carries the longitudinal stringers on a full-width cap.
static func _bent(m: CityMesh, rng: RandomNumberGenerator, z: int) -> void:
	m.box(Vector3(0, 1.35, z), Vector3(20.45, .34, .34), &"wood")
	for x: float in [-9.8, -5, 0, 5, 9.8]:
		var p := Vector3(x, 0, z)
		var radius := rng.randf_range(.25, .305)
		var top := rng.randf_range(3.05, 3.21) if absf(x) > 9 else 1.22
		m.lathe(p, [Vector2(radius * 1.14, -24), Vector2(radius * 1.1, .24),
				Vector2(radius * 1.06, .48), Vector2(radius, top - .028),
				Vector2(radius - .024, top), Vector2(0, top)], &"wood", 12, {0: &"walnut"})
		m.collider(p + Vector3.UP * ((top - 24) * .5), Vector3(radius * 1.8, top + 24, radius * 1.8))
		if absf(x) < 9:
			continue
		var head := p + Vector3.UP * top
		m.cylinder(head + Vector3.DOWN * .17, head + Vector3.DOWN * .061,
				radius + .018, radius + .017, &"iron", 12)
		for i in 3:
			_wrap(m, p + Vector3.UP * (2.72 + i * .052), radius + .017, .028)
		if z == 126:
			continue
		m.beam(p + Vector3(0, -.44, 0), p + Vector3(0, 1.22, 4), .18, .18, &"walnut")
		var opening := false
		for berth: Vector2 in BERTHS:
			if x * berth.x > 0 and absf(z + 2 - berth.y) < 6:
				opening = true
		if not opening:
			_line(m, p + Vector3.UP * 2.77, p + Vector3(0, 2.77, 4), .23, .032)
			m.collider(p + Vector3(0, 2.4, 2), Vector3(.08, .8, 4))


static func _wrap(m: CityMesh, p: Vector3, radius: float, cord: float) -> void:
	var d := .707 * cord
	m.lathe(p, [Vector2(radius - cord, 0), Vector2(radius - d, -d), Vector2(radius, -cord),
			Vector2(radius + d, -d), Vector2(radius + cord, 0), Vector2(radius + d, d),
			Vector2(radius, cord), Vector2(radius - d, d), Vector2(radius - cord, 0)], &"ochre", 16)


static func _line(m: CityMesh, a: Vector3, b: Vector3, sag: float, r: float) -> void:
	var previous := a
	for i in range(1, 9):
		var t := i * .125
		var p := a.lerp(b, t) - Vector3.UP * (4 * sag * t * (1 - t))
		m.cylinder(previous, p, r, r, &"ochre", 6)
		previous = p


static func _standard(m: CityMesh, p: Vector3) -> Vector3:
	m.lathe(p, [Vector2(.57, 0), Vector2(.57, .16), Vector2(.46, .23), Vector2(.41, .74),
			Vector2(.48, .79), Vector2(.48, .87), Vector2(.39, .92), Vector2(0, .92)],
			&"limestone", 8, {1: &"trim", 4: &"gold"})
	m.collider(p + Vector3.UP * .46, Vector3(.89, .92, .89))
	m.collider(p + Vector3.UP * 3.68, Vector3(.24, 7.36, .24))
	m.lathe(p, [Vector2(.19, .91), Vector2(.19, 1.16), Vector2(.137, 1.23),
			Vector2(.097, 6.86), Vector2(.16, 6.94), Vector2(.16, 7.06),
			Vector2(.084, 7.19), Vector2(.145, 7.37), Vector2(0, 7.73)],
			&"gold", 12, {0: &"iron", 2: &"walnut", 4: &"iron"})
	var rod := p + Vector3(0, 6.63, .345)
	m.beam(rod, rod + Vector3.FORWARD * .43, .13, .13, &"iron")
	m.cylinder(rod - Vector3.RIGHT * 1.21, rod + Vector3.RIGHT * 1.21, .064, .064, &"iron")
	for side: float in SIDES:
		m.ball(rod + Vector3.RIGHT * side * 1.22, Vector3.ONE * .092, &"gold")
	for i in 7:
		m.box(rod + Vector3((i - 3) * .3, -.044, .034), Vector3(.088, .207, .088), &"ochre")
	return rod + Vector3(0, -.096, .047)


## t runs stem to stern, h from keel to gunwale. The rising keel narrows
## each end more sharply below the waterline than at the sheer.
static func _hull(t: float, h: float, side: float) -> Vector3:
	var beam := .03 + 1.7 * (1 - t * t)
	var depth := lerpf(-.76 + 1.1 * t * t, .93 + .57 * t * t, h)
	return Vector3(side * beam * sqrt(h), depth, t * 5.5)


static func _cutter(m: CityMesh, berth: Vector2) -> void:
	m.frame.origin = Vector3(berth.x, 0, berth.y)
	var paint := &"blue" if berth.x < 0 else &"cedar"
	for i in 20:
		var t := (i - 10) * .1
		for side: float in SIDES:
			for course in 7:
				var h := course / 7.0
				var next := (course + 1) / 7.0
				var a := _hull(t, h, side)
				var b := _hull(t, next, side)
				var c := _hull(t + .1, next, side)
				var d := _hull(t + .1, h, side)
				var timber := paint if course >= 5 else &"wood"
				var lap := Vector3.RIGHT * side * .038
				var first := m.vertices.size()
				m.quad(a + lap, b, c, d + lap, timber)
				m.quad(a, a + lap, d + lap, d, &"walnut")
				m.finish_stock(first, a, Vector3.UP, timber, CityMesh._axes(d - a))
			var rail := _hull(t, 1, side)
			var end := _hull(t + .1, 1, side)
			m.beam(rail, end, .128, .102, &"oak")
			m.beam(rail + Vector3.DOWN * .133, end + Vector3.DOWN * .133, .056, .052, &"gold")
			if i % 2 == 0 and i != 0:
				for j in 4:
					var rib := _hull(t, .5 + j * .125, side)
					m.beam(rib, _hull(t, .625 + j * .125, side), .094, .107, &"oak")
			m.collider(rail.lerp(end, .5) - Vector3.UP * .31, Vector3(.2, .72, rail.distance_to(end)),
					Basis(Vector3.UP, atan2(end.x - rail.x, end.z - rail.z)))
		# Tight boards above the wave crests close the bilge. Follow the
		# actual inner breadth so the sea is never visible through the floor.
		var left := _hull(t, .62, -1)
		var right := _hull(t, .62, 1)
		var next_left := _hull(t + .1, .62, -1)
		var next_right := _hull(t + .1, .62, 1)
		for j in 3:
			var a := left.lerp(next_left, j / 3.0)
			var b := right.lerp(next_right, j / 3.0)
			var c := right.lerp(next_right, (j + 1) / 3.0)
			var d := left.lerp(next_left, (j + 1) / 3.0)
			var first := m.vertices.size()
			m.quad(a, d, c, b, &"wood")
			m.finish_stock(first, a, Vector3.RIGHT, &"wood")
		var p := right.lerp(next_right, .5)
		m.collider(Vector3(0, p.y - .45, p.z), Vector3(2 * p.x, .9, .55))
	for i in range(-4, 5, 2):
		var p := _hull(i * .2, .76, 1)
		var seat := Vector3(0, p.y, p.z)
		Joinery.board(m, seat, Vector3(p.x * 2, .09, .38), &"oak")
		m.collider(seat, Vector3(p.x * 2, .09, .38))
	for side: float in SIDES:
		var stem := _hull(side, 1, 0)
		m.beam(stem + Vector3.DOWN * 1.19, stem + Vector3.UP * .25, .164, .158, &"walnut")
		_line(m, stem + Vector3.UP * .08, Vector3(-signf(berth.x) * 3.2, 2.79, side * 6), .32, .035)
	# The open tender has oars laid across the thwarts. The two trading
	# boats are tied up with their sails gathered and lashed to the yards.
	if berth.y == 112:
		for side: float in SIDES:
			m.cylinder(Vector3(.17 * side, .72, -2.68), Vector3(.95 * side, .72, 1.7),
					.055, .037, &"oak")
			Joinery.board(m, Vector3(.20 * side, .72, -2.51), Vector3(.205, .07, .83),
					&"cedar", .022, Basis(Vector3.UP, .175 * side))
	else:
		_mast(m, -signf(berth.x))
	m.frame = Transform3D.IDENTITY


static func _mast(m: CityMesh, direction: float) -> void:
	var head := Vector3.UP * 9.5
	m.cylinder(Vector3.ZERO, head, .152, .067, &"oak")
	m.collider(head * .5, Vector3(.21, head.y, .21))
	m.ball(head, Vector3(.118, .164, .118), &"gold")
	for side: float in SIDES:
		_line(m, head * .96, _hull(side, 1, 0), .09, .023)
		for t: float in [-.25, .25]:
			_line(m, head * .85, _hull(t, 1, side), .07, .022)
	var a := Vector3(.18, 3.1, -3.4 * direction)
	var b := Vector3(.18, 7.1, 4.8 * direction)
	m.cylinder(a, b, .091, .058, &"wood")
	_line(m, head * .92, a.lerp(b, .65), .028, .023)
	for i in 16:
		var p := a.lerp(b, .05 + i * .056) + Vector3.DOWN * .15
		var q := p + (b - a) * .056
		var mid := p.lerp(q, .5) - Vector3.UP * .035
		m.cylinder(p, mid, .118, .165, &"linen")
		m.cylinder(mid, q, .165, .118, &"linen")
		m.cylinder(p, p + (q - p) * .08, .146, .147, &"ochre")


static func _cargo(m: CityMesh, rng: RandomNumberGenerator, spot: Vector2) -> void:
	m.frame = Transform3D(Basis(Vector3.UP, rng.randf_range(-.31, .31)), Vector3(spot.x, 2, spot.y))
	for j in rng.randi_range(1, 3):
		var cask := Vector3(.9 * (j % 2) - .49, 0, .88 * floorf(j * .5))
		m.lathe(cask, [Vector2(.33, 0), Vector2(.381, .19), Vector2(.412, .54),
				Vector2(.38, .86), Vector2(.33, 1.06), Vector2(.292, 1.06),
				Vector2(.292, 1.019), Vector2(0, 1.019)], &"oak", 16, {6: &"wood"})
		for h: float in [.087, .27, .79, .973]:
			var r := .369 if h < .1 or h > .9 else .402
			var p := cask + Vector3.UP * h
			m.lathe(p, [Vector2(r - .029, -.032), Vector2(r, -.032),
					Vector2(r, .032), Vector2(r - .029, .032)], &"iron", 16)
		for i in 16:
			var axis := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16)
			m.beam(cask + axis * .381 + Vector3.UP * .19, cask + axis * .412 + Vector3.UP * .54,
					.008, .008, &"walnut")
			m.beam(cask + axis * .412 + Vector3.UP * .54, cask + axis * .38 + Vector3.UP * .86,
					.008, .008, &"walnut")
		for i in range(-2, 3):
			var x := i * .107
			var span := sqrt(.292 * .292 - x * x)
			m.box(cask + Vector3(x, 1.019, 0), Vector3(.004, .004, 2 * span), &"walnut")
		var bung := cask + Vector3(.16, 1.019, .11)
		m.cylinder(bung, bung + Vector3.UP * .013, .041, .036, &"cedar")
		m.collider(cask + Vector3.UP * .53, Vector3(.714, 1.06, .714))
	_coil(m, Vector3(.62, .033, 1.17), rng.randf() * TAU)
	var box := Vector3(0, .49, -1.24)
	m.collider(box, Vector3(1.42, .98, 1.16))
	for i in 6:
		Joinery.board(m, box + Vector3.RIGHT * (.22 * (i - 2.5)), Vector3(.216, .89, 1.06), &"wood")
	for side: float in SIDES:
		for h: float in [.074, .908]:
			Joinery.board(m, Vector3(0, h, box.z + .55 * side), Vector3(1.42, .14, .06), &"oak")
			Joinery.board(m, Vector3(.69 * side, h, box.z), Vector3(.075, .14, 1.04), &"oak")
		for x: float in SIDES:
			m.box(box + Vector3(.62 * x, 0, side * .548), Vector3(.13, .71, .052), &"oak")
			for y: float in SIDES:
				var stud := box + Vector3(.62 * x, .417 * y, side * .577)
				m.cylinder(stud, stud + Vector3.BACK * side * .015, .02, .016, &"iron", 6)
		m.beam(box + Vector3(-.65, -.38, side * .555), box + Vector3(.65, .38, side * .555),
				.055, .121, &"cedar")
		Joinery.board(m, box + Vector3(side * .49, .447, 0), Vector3(.105, .078, 1.12), &"iron")
	m.frame = Transform3D.IDENTITY


## Sweep one continuous length around the eye, then lead the free end off
## tangent to the outer turn. The ochre yarn uses the town's woven finish.
static func _coil(m: CityMesh, p: Vector3, angle: float) -> void:
	var color := CityMesh._swatches[&"ochre"]
	var previous := -1
	for step in 125:
		var winding := minf(120, step) / 24.0
		var a := angle + TAU * winding
		var radial := Vector3(cos(a), 0, sin(a))
		var r := .111 + .066 * winding + .013 * sin(3 * a)
		var point := p + radial * r + Vector3(-radial.z, 0, radial.x) * (.073 * maxi(0, step - 120))
		var first := m.vertices.size()
		for j in 8:
			var t := TAU * j / 8.0
			var normal := radial * cos(t) - Vector3.UP * sin(t)
			m.vertices.append(m.frame * (point + normal * .031))
			m.normals.append(m.frame.basis * normal)
			m.colors.append(color.darkened(.16 + .075 * sin(2.1 * step + t)))
		if previous >= 0:
			m.join_rings(previous, first, 8)
		previous = first
