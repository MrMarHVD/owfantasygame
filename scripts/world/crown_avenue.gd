extends RefCounted
## The processional road climbs from the wharf into a ring of eight forecourts.
## Keep the clear lane through each pair of standards wider than the vault.

const Plan := preload("res://scripts/world/crown_plan.gd")
const Materials := preload("res://scripts/world/crown_materials.gd")
const Banners := preload("res://scripts/world/crown_banners.gd")
const Joinery := preload("res://scripts/city/city_joinery.gd")
const SIDES := [-1.0, 1.0]
const GATE := TAU / 8.0


## Each sector can be culled independently from inside the bowl.
class Sector:
	var rng := RandomNumberGenerator.new()
	var stone := CityMesh.new()
	var brass := CityMesh.new()
	var oak := CityMesh.new()
	var flags: Array[Transform3D] = []

	func install(parent: Node3D, label: String) -> void:
		var group := Node3D.new()
		group.name = label
		parent.add_child(group)
		stone.instantiate(group, "Limestone", Materials.stone())
		brass.instantiate(group, "Gilt", Materials.gold())
		oak.instantiate(group, "Masts", Materials.timber())
		var cloth := MultiMesh.new()
		cloth.transform_format = MultiMesh.TRANSFORM_3D
		cloth.mesh = Banners.cloth()
		cloth.instance_count = flags.size()
		for i in flags.size():
			cloth.set_instance_transform(i, flags[i])
		var banners := MultiMeshInstance3D.new()
		banners.name = "Lions"
		banners.multimesh = cloth
		banners.set_meta(&"blast_frames", flags)
		banners.extra_cull_margin = .4
		group.add_child(banners)


static func build(parent: Node3D) -> void:
	var road := Sector.new()
	road.rng.seed = WorldGen.chunk_seed(Vector2i(0, 8), 7532)
	_approach(road)
	road.install(parent, "ProcessionalWay")
	for i in 8:
		var angle := i * GATE
		var sector := Sector.new()
		sector.rng.seed = WorldGen.chunk_seed(WorldGen.chunk_coord_for(_point(157, angle)), 7533)
		var radial := Basis(Vector3.UP, PI * .5 - angle)
		for side: float in SIDES:
			for r: float in [138, 169]:
				var gap := 7.7 if r == 138 else 10.6
				_standard(sector, Transform3D(radial, _point(r, angle) + radial.x * gap * side))
			# Two gently diverging lines of inset stones lead to the tunnel.
			var p := _point(130, angle) + radial.x * 6.0 * side
			var q := _point(173, angle) + radial.x * 9.0 * side
			for j in 27:
				_edging(sector, p.lerp(q, j / 27.0), p.lerp(q, (j + 1) / 27.0), .38, .018)
		for bay in 6:
			_rest(sector, angle + (bay + .5) * GATE / 6)
		# Leave generous openings where the trails join the paved ring.
		var a := angle + .043
		while a < angle + GATE - .043:
			var b := minf(a + sector.rng.randf_range(.003, .0054), angle + GATE - .043)
			if b - a > .0008:
				_edging(sector, _point(173.5, a), _point(173.5, b), .6, .078)
			a = b
		sector.install(parent, "Promenade%d" % i)


static func _point(r: float, a: float) -> Vector3:
	return Vector3((256 + r) * cos(a), 20, (192 + r) * sin(a))


## Survey the middle of the baked road away from the two junctions. Skip
## the forks when laying the broken edge courses so both tracks stay open.
static func _middle(z: float) -> float:
	var weighted := 0.0
	var total := 0.0
	for x in range(-30, 19):
		var road := Plan.path(x, z)
		weighted += x * road
		total += road
	return weighted / total


static func _approach(s: Sector) -> void:
	var points := PackedVector3Array()
	for z in [368, 383, 398, 414, 430, 446, 462, 478, 494, 518, 534, 550, 580, 595, 606]:
		points.append(Vector3(_middle(z), 0, z))
	for i in range(1, points.size()):
		var p := points[i - 1]
		var q := points[i]
		var across := Vector3.UP.cross(p.direction_to(q))
		for side: float in SIDES:
			var a := p + across * 9.6 * side
			var b := q + across * 9.6 * side
			if int(q.z) in [398, 446, 494, 534, 595]:
				b.y = Plan.get_height(b.x, b.z)
				_standard(s, Transform3D(Basis(across, Vector3.UP, p.direction_to(q)), b))
			if (q.z == 518 and side < 0) or (q.z == 580 and side > 0):
				continue
			var length := p.distance_to(q)
			var along := 0.0
			while along < length - .5:
				var end := minf(along + s.rng.randf_range(.7, 1.3), length)
				if s.rng.randf() > .13:
					var u := a.lerp(b, along / length)
					var v := a.lerp(b, end / length)
					u.y = Plan.get_height(u.x, u.z)
					v.y = Plan.get_height(v.x, v.z)
					_edging(s, u, v, .4, s.rng.randf_range(.015, .076))
				along = end


## The ends follow the grade. Vary each chipped corner separately and
## darken the flanks down to the joint. The shallow lip is walk-through.
static func _edging(s: Sector, a: Vector3, b: Vector3, width: float, rise: float) -> void:
	var x := a.direction_to(b)
	var z := x.cross(Vector3.UP).normalized()
	var m := s.stone
	m.frame = Transform3D.IDENTITY
	var half := width * .5
	var start := a + x * .009
	var end := b - x * .009
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for corner: Vector3 in [start + z * half, end + z * half, end - z * half, start - z * half]:
		var cut := s.rng.randf_range(.014, .047)
		if s.rng.randf() < .15:
			cut *= 2
		var inward := corner.direction_to((a + b) * .5)
		var bevel := inward * cut + z * signf(z.dot(inward)) * cut * .7
		lower.append(corner - Vector3.UP * .16)
		upper.append(corner + bevel + Vector3.UP * (rise + s.rng.randf_range(-.008, .008)))
	for i in 4:
		var p := lower[i - 1] + Vector3.UP * (.13 + rise)
		var q := lower[i] + Vector3.UP * (.13 + rise)
		m.quad(lower[i - 1], lower[i], q, p, &"mortar")
		m.quad(p, q, upper[i], upper[i - 1], &"curb")
	m.quad(upper[0], upper[1], upper[2], upper[3], &"cream" if s.rng.randf() < .6 else &"limestone")


static func _standard(s: Sector, pose: Transform3D) -> void:
	var m := s.stone
	var g := s.brass
	m.frame = pose
	g.frame = pose
	s.oak.frame = pose
	var first := m.vertices.size()
	Joinery.board(m, Vector3.DOWN * .08, Vector3(1.68, .59, 1.68), &"mortar", s.rng.randf_range(.05, .09))
	Joinery.board(m, Vector3.UP * .32, Vector3(1.47, .24, 1.47), &"cream", .043)
	Joinery.board(m, Vector3.UP * 1.08, Vector3(1.13, 1.32, 1.13), &"limestone", s.rng.randf_range(.075, .11))
	Joinery.board(m, Vector3.UP * 1.76, Vector3(1.29, .14, 1.29), &"sand", .036)
	Joinery.board(m, Vector3.UP * 1.91, Vector3(1.45, .2, 1.45), &"marble", .04)
	# Runoff below the spar and mud splashed up the first courses.
	for i in range(first, m.vertices.size()):
		var p := m.vertices[i]
		var splash := 1.0 - smoothstep(-.18, .48, p.y - pose.origin.y)
		var streak := .5 + .5 * sin(p.dot(Vector3(21.6, .42, 13.1)))
		m.colors[i] *= Color(1, .97, .95) * (1.0 - splash * .53 - streak * .14)
	m.collider(Vector3.UP * .9, Vector3(1.34, 2.22, 1.34))
	for j in 4:
		var face := pose.rotated_local(Vector3.UP, j * PI * .5)
		m.frame = face
		g.frame = face
		_sun(m, g)
	g.frame = pose
	g.lathe(Vector3.ZERO, [Vector2(.42, 2), Vector2(.4, 2.09), Vector2(.25, 2.17),
			Vector2(.2, 2.29), Vector2(.2, 2.56), Vector2(.14, 2.6)], &"white", 12)
	s.oak.cylinder(Vector3.UP * 2.48, Vector3.UP * 8.6, .157, .111, &"white", 12)
	s.oak.collider(Vector3.UP * 5.4, Vector3(.28, 6.8, .28))
	g.lathe(Vector3.UP * 8.4, [Vector2(.16, 0), Vector2(.16, .22), Vector2(.09, .29),
			Vector2(.21, .45), Vector2(.13, .61), Vector2(.075, .68), Vector2(0, 1.05)], &"white", 10)
	var spar := Vector3(0, 8.19, .43)
	s.oak.cylinder(spar - Vector3.RIGHT * 1.23, spar + Vector3.RIGHT * 1.23, .066, .066, &"white")
	s.oak.cylinder(Vector3.UP * spar.y, spar, .09, .09, &"white")
	for side: float in SIDES:
		var axis := Vector3.RIGHT * side
		g.cylinder(spar + axis * 1.14, spar + axis * 1.25, .088, .105, &"white")
		g.cylinder(spar + axis * 1.25, spar + axis * 1.48, .105, 0, &"white")
		for i in 3:
			var ring := spar + axis * (.19 + i * .37)
			g.cylinder(ring - axis * .026, ring + axis * .026, .085, .085, &"white", 8)
	s.flags.append(pose.translated_local(spar).scaled_local(Vector3.ONE * .3))


## Eight faceted rays rise out of a dark inset. Each ridge catches the sun
## from a different angle as the player passes the foot of the standard.
static func _sun(m: CityMesh, g: CityMesh) -> void:
	var hub := Vector3(0, 1.08, .59)
	m.cylinder(hub - Vector3.BACK * .04, hub, .446, .41, &"slate", 16)
	for i in 8:
		var axis := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / 8)
		var edge := Vector3.BACK.cross(axis) * .066
		var a := hub + axis * .106
		var b := hub + axis * (.394 if i % 2 == 0 else .302)
		var ridge := a + Vector3.BACK * .07
		g.tri(a - edge, b, ridge, &"white")
		g.tri(ridge, b, a + edge, &"white")
	g.frame = g.frame.translated_local(hub).rotated_local(Vector3.RIGHT, PI * .5)
	g.lathe(Vector3.ZERO, [Vector2(.134, 0), Vector2(.121, .073), Vector2(.089, .076),
			Vector2(.075, .104), Vector2(.042, .121), Vector2(0, .126)], &"white", 16, {1: &"sand"})
	g.lathe(Vector3.ZERO, [Vector2(.417, -.009), Vector2(.409, .013), Vector2(.396, .014),
			Vector2(.391, -.002)], &"cream", 16)


## Stone seats and a planted urn on the seam between the two paving bands.
static func _rest(s: Sector, angle: float) -> void:
	var normal := Vector3(cos(angle) / 413, 0, sin(angle) / 349).normalized()
	var m := s.stone
	m.frame = Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), _point(157, angle))
	for side: float in SIDES:
		var seat := Vector3.RIGHT * side * s.rng.randf_range(2.72, 3.08)
		for end: float in SIDES:
			var foot := seat + Vector3.RIGHT * end * 1.09
			Joinery.board(m, foot + Vector3.UP * .175, Vector3(.32, .37, .52), &"sand", .046)
			Joinery.board(m, foot + Vector3.UP * .31, Vector3(.51, .12, .56), &"cream", .027)
		Joinery.board(m, seat + Vector3.UP * .425, Vector3(3.1, .16, .74), &"marble", s.rng.randf_range(.025, .049))
		m.collider(seat + Vector3.UP * .25, Vector3(3.07, .5, .72))
	Joinery.board(m, Vector3.UP * .09, Vector3(1.1, .2, 1.1), &"sand", .042)
	m.lathe(Vector3.ZERO, [Vector2(.46, .18), Vector2(.44, .27), Vector2(.24, .35),
			Vector2(.22, .49), Vector2(.33, .62), Vector2(.55, .69), Vector2(.71, .95),
			Vector2(.73, 1.16), Vector2(.78, 1.19), Vector2(.79, 1.29), Vector2(.7, 1.31),
			Vector2(.65, 1.21), Vector2(0, 1.21)], &"cream", 20, {5: &"sand", 8: &"trim", 11: &"shadow"})
	m.collider(Vector3.UP * .65, Vector3(1.22, 1.3, 1.22))
	for i in 36:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var fern := i < 16
		var foot := Vector3.UP * 1.2 + axis * (.19 if fern else .34)
		var tip := foot + axis * s.rng.randf_range(.39, .72)
		tip.y += s.rng.randf_range(.55, 1.19) if fern else s.rng.randf_range(.37, .69)
		var edge := axis.cross(Vector3.UP) * (.155 if fern else .29)
		m.card(foot - edge, foot + edge, tip + edge, tip - edge, &"fern" if fern else &"bramble")
