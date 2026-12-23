extends RefCounted
## A single roughly split slab, a flat stone under the skull and the
## remains of a winding sheet. Keep the long side clear for the rising pose.


static func carve(m: CityMesh, site_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = site_seed
	var stone := &"cobble_dark" if site_seed % 2 else &"slate_light"
	_slab(m, rng, stone)
	m.collider(Vector3(0,.24,0), Vector3(1.20,.48,2.50))
	_shroud(m, rng)
	var start := m.vertices.size()
	m.ball(Vector3(.014,.487,-.727), Vector3(.229,.072,.175), stone, 10, 6)
	for i in range(start, m.vertices.size()):
		var p := m.vertices[i]
		p.x += .026 * sin(21.0 * p.z + 7.0 * p.y)
		p.z += .018 * sin(22.0 * p.x)
		m.vertices[i] = p


## Uneven bedding planes run the length of the stone. A few deep spalls
## below the lip take out pieces of the rim without disturbing the body.
static func _slab(m: CityMesh, rng: RandomNumberGenerator, stone: StringName) -> void:
	var edge := PackedVector3Array()
	for side in 4:
		var along := 21 if side % 2 == 0 else 11
		var start := Vector3(.597, 0, -1.248)
		if side % 2:
			start.z *= -1.
		if side > 1:
			start = -start
		var end := start
		if side % 2:
			end.x *= -1.
		else:
			end.z *= -1.
		for i in along:
			var t := (i + rng.randf_range(-.22, .22)) / along if i else 0.
			var point := start.lerp(end, t)
			if i == 0:
				point -= point.sign() * rng.randf_range(.045,.096)
			edge.append(point)
	var phase := rng.randf() * TAU
	var profile: Array[PackedVector3Array] = []
	for i in edge.size():
		var p := edge[i]
		var out := Vector3(p.x / .6, 0, p.z / 1.25).normalized()
		var chip := rng.randf_range(.044,.135) if rng.randf() < .21 else rng.randf_range(.01,.034)
		var split := rng.randf() < .075
		var layer := .213 + .027 * sin(.33 * i + phase) + rng.randf_range(-.011,.011)
		p += out * rng.randf_range(-.026,.018)
		var ledge := p - out * (.048 if split else .012)
		var shoulder := p - out * rng.randf_range(.005,.025)
		profile.append(PackedVector3Array([
			p - Vector3.UP * .044,
			p + Vector3.UP * (layer - .025),
			ledge + Vector3.UP * layer,
			p + Vector3.UP * (layer + .017),
			shoulder + Vector3.UP * (.479 - chip),
			shoulder - out * chip + Vector3.UP * .48]))
	for i in profile.size():
		var a := profile[i-1]
		var b := profile[i]
		for j in a.size() - 1:
			var tone := &"slate" if j == 2 else stone
			m.tri(a[j], a[j+1], b[j+1], tone)
			m.tri(a[j], b[j+1], b[j], tone)
		m.tri(b[-1], a[-1], Vector3.UP * .48, stone)


## Warp threads split into uneven tongues along the torn ends. The
## original linen is reduced to a narrow strip at the ankles.
static func _shroud(m: CityMesh, rng: RandomNumberGenerator) -> void:
	var dye := Color("736657").lerp(Color("57534c"), rng.randf())
	var phase := rng.randf() * TAU
	var previous := PackedVector3Array()
	for i in 26:
		var u := (i - 12.5) / 12.5
		var row := PackedVector3Array()
		var root := rng.randf_range(-1.07, -.94) + absf(u)*.12
		var tip := rng.randf_range(.87,1.085) - absf(u)*.23
		if rng.randf() < .23:
			tip -= rng.randf_range(.09,.34)
		for j in 17:
			var z := lerpf(-.62, .43, (j-2.) / 12.)
			if j < 2:
				z = lerpf(root,-.62,j*.5)
			elif j > 14:
				z = lerpf(.43,tip,(j-14)*.5)
			var width := .351 - .061 * smoothstep(.3,1.,z)
			if absf(u) > .75:
				var hem := .023 * sin(z*19. + phase*u) + rng.randf_range(-.006,.006)
				width += hem * smoothstep(.75, 1., absf(u))
			var x := u * width + sin(4.2*z + phase) * .036
			var fold := .008 * sin(z*34. + 7.*x + phase) * absf(x)
			row.append(Vector3(x, .487 + fold + rng.randf_range(-.002,.002), z))
		if i:
			for j in 16:
				var first := m.colors.size()
				m.quad(previous[j], previous[j+1], row[j+1], row[j], &"linen")
				var pigment := dye.darkened(.12 * sin(row[j].z*7.+phase) + rng.randf_range(.0,.09))
				for k in range(first, m.colors.size()):
					pigment.a = m.colors[k].a
					m.colors[k] = pigment
		previous = row
