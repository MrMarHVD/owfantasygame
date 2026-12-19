extends RefCounted
## Slate funerary couch, a worn gilt braid, and a lunar headstone above
## the old winding sheet. The long side toward the aisle stays unobstructed.

static func carve(m: CityMesh, site_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = site_seed
	var stone := &"cobble_dark" if site_seed % 2 else &"slate_light"
	# Height, half width and half length of each chamfered course.
	var outline := [Vector3(-.04,.61,1.265), Vector3(.06,.61,1.265),
			Vector3(.12,.554,1.204), Vector3(.145,.554,1.204), Vector3(.164,.51,1.17),
			Vector3(.318,.51,1.17), Vector3(.358,.55,1.214), Vector3(.374,.55,1.214),
			Vector3(.42,.605,1.265), Vector3(.457,.605,1.265), Vector3(.48,.573,1.23)]
	var last := PackedVector3Array()
	for j in outline.size():
		var ring := PackedVector3Array()
		var p: Vector3 = outline[j]
		for axis: Vector2 in [Vector2(1,-1), Vector2(1,1), Vector2(-1,1), Vector2(-1,-1)]:
			var corner := Vector3(axis.x * p.y, p.x, axis.y * p.z)
			var dx := Vector3(.128 * axis.x, 0, 0)
			var dz := Vector3(0, 0, .128 * axis.y)
			var even := axis.x == axis.y
			ring.append(corner - (dz if even else dx))
			ring.append(corner - (dx if even else dz))
		if j:
			var mat := stone
			if j in [1, 4, 8]:
				mat = &"slate"
			elif j in [3, 7]:
				mat = &"iron"
			for i in 8:
				m.quad(last[i-1], ring[i-1], ring[i], last[i], mat)
				if j == outline.size() - 1:
					m.tri(ring[i], ring[i-1], Vector3.UP * p.x, stone)
		last = ring
	m.collider(Vector3(0,.24,0), Vector3(1.20,.48,2.50))
	var dye := &"navy" if site_seed % 2 else &"terracotta"
	m.box(Vector3(0,.483,0), Vector3(.82,.007,2.24), dye)
	for s: float in [-1., 1.]:
		m.box(Vector3(s*.367,.487,0), Vector3(.023,.003,2.18), &"gold")
		# The bronze ribbons pass alternately above and below each other.
		for strand: float in [-1., 1.]:
			var previous := Vector3.ZERO
			for i in 61:
				var a := i * TAU / 12.
				var point := Vector3(s * (.524 + strand*.007*cos(a)), .244 + .057*strand*sin(a), (i-30)*.034)
				if i and rng.randf() > .057:
					m.beam(previous, point, .013,.015, &"gold" if strand < 0 else &"iron")
				previous = point
		for i in range(-4, 6):
			var centre := Vector3(s*.51,.241,(i-.5)*.204)
			m.cylinder(centre, centre + Vector3.RIGHT * (.016*s), .025,.018, &"slate", 8)
			m.ball(centre + Vector3.RIGHT * (.016*s), Vector3(.009,.011,.011), &"gold")
	# A shallow neck rest under the skull and fluted half-round tablet.
	m.ball(Vector3(0,.493,-.727), Vector3(.218,.066,.159), &"mortar", 16)
	var hub := Vector3(0,.483,-1.123)
	var face := Vector3.BACK
	m.collider(hub + Vector3(0,.202,-.07), Vector3(1.,.414,.14))
	for i in 24:
		var a := Vector3.RIGHT.rotated(face, PI * i / 24.)
		var b := Vector3.RIGHT.rotated(face, PI * (i+1) / 24.)
		m.tri(hub, hub + a*.526, hub + b*.526, stone)
		m.tri(hub - face*.14, hub + b*.526 - face*.14, hub + a*.526 - face*.14, stone)
		m.quad(hub + b*.526, hub + a*.526, hub + a*.526 - face*.14, hub + b*.526 - face*.14, stone)
		m.beam(hub + a*.513, hub + b*.513, .046, .045, &"slate")
		m.beam(hub + a*.412, hub + b*.412, .02, .016, &"gold")
		if i % 2 and rng.randf() > .09:
			m.cylinder(hub + b*.187, hub + b*.375, .026,.001, &"slate", 6)
	for j in 3:
		var h := Vector3(.418,.48,-.90+j*.128)
		var wax := h + Vector3.UP * rng.randf_range(.05,.18)
		m.cylinder(h, wax, .044, .041, &"cream")
		m.cylinder(wax, wax + Vector3(.009,.024,.003), .005,.003, &"shadow", 6)
