extends RefCounted
## Cut the edges into the opaque batch, so torn cloth costs no alpha test.


## Each strip carries the damaged selvedge down into an occasional
## trailing thread. A bias keeps the long tears together in strands.
static func hanging(m: CityMesh, half: float, rng: RandomNumberGenerator) -> void:
	var rod := Vector3(half + 0.11, 0, 0.058)
	m.cylinder(rod * Vector3(-1, 1, 1), rod, 0.022, 0.022, &"walnut", 6)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(side * (half + 0.072), 0, 0.028), Vector3(0.046, 0.098, 0.064), &"iron")
	const STRIPS := 27
	var previous := PackedVector3Array()
	var lean := rng.randf_range(-0.24, 0.24)
	var phase := rng.randf_range(-PI, PI)
	for i in STRIPS + 1:
		var t := 2.0 * i / STRIPS - 1.0
		var fold := sin(11 * t + phase)
		var x := half * t
		var height := 1.04 + lean * t + 0.09 * fold - 0.13 * absf(t)
		height += rng.randf_range(-0.08, 0.10)
		if rng.randf() < 0.17:
			height -= 0.32
		var z := 0.09 + 0.024 * fold
		var band := 0.16 + 0.22 * absf(t)
		var points := PackedVector3Array([
			Vector3(x, 0, 0.075), Vector3(x, -band, z), Vector3(x, -band - 0.024, z),
			Vector3(x, -maxf(height, band + 0.065), z + rng.randf_range(0.005, 0.039))])
		if i:
			for j in 3:
				m.quad(previous[j], previous[j + 1], points[j + 1], points[j], &"sand" if j == 1 else &"navy")
			if rng.randf() < 0.44:
				var thread := previous[-1].lerp(points[-1], 0.28)
				m.tri(previous[-1], thread + Vector3.DOWN * rng.randf_range(0.08, 0.26), thread, &"navy")
		previous = points


## Join four trapezoids to the intact inner weave. The corner diagonals
## agree at the ends, even where a fringe meets a torn side.
static func hem(m: CityMesh, across: float, depth: float, fringe: bool, rng: RandomNumberGenerator) -> void:
	const BORDER := 0.17
	var count := ceili(across * 28)
	var prior_edge := Vector3.ZERO
	var prior_base := Vector3.ZERO
	var wear := 0.0
	for i in count + 1:
		var t := i * 2.0 / count - 1.0
		wear = clampf(wear * 0.83 + rng.randf_range(-0.31, 0.28), 0.0, 0.93)
		var cut := wear if rng.randf() > 0.1 else rng.randf_range(0.59, 0.96)
		if i == 0 or i == count:
			cut = 0.42
		var base := Vector3(t * (across - BORDER), 0.016, depth - BORDER)
		var edge := Vector3(t * (across - cut * BORDER), 0.009 + 0.012 * cut, depth - cut * BORDER)
		if i:
			m.quad(prior_base, prior_edge, edge, base, &"navy")
			if fringe and rng.randf() > 0.17:
				var center := prior_edge.lerp(edge, 0.5)
				var tip := center + Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(0.03, 0.16))
				tip.y = 0.006
				m.tri(prior_edge.lerp(edge, 0.27), tip, prior_edge.lerp(edge, 0.63), &"sand")
		prior_base = base
		prior_edge = edge
