extends RefCounted
## Steam-bent country chairs and adzed benches. Work in seat space, facing +Z.
## Keep wear choices independent of the room's layout and table settings.

const Joinery := preload("res://scripts/city/city_joinery.gd")
const SIDES := [-1.0, 1.0]


static func build(m: CityMesh, width: float, wood: StringName, bench: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(m.frame.origin)
	var half := width * .5
	var old := m.frame
	var spread := half - (.12 if bench else .055)
	for side: float in SIDES:
		var x := spread * side
		for end: float in SIDES:
			# Rake each leg from a wider foot into its mortise.
			var splay := Vector3(side * rng.randf_range(.018, .028), 0, end * rng.randf_range(.02, .032))
			var foot := Vector3(x, .007, end * .136) + splay
			m.frame = old.translated_local(foot)
			m.frame.basis.y -= old.basis * splay / .423
			Joinery.leg(m, Vector3.ZERO, .423, rng.randf_range(.03, .036), wood)
			m.frame = old
		var stretcher := Vector3(x + side * .014, .16, 0)
		m.cylinder(stretcher + Vector3.FORWARD * .16, stretcher + Vector3.BACK * .16, .019, .019, wood, 9)
		if not bench:
			# The rear posts incline with the pierced splat.
			var post := Vector3(x, .441, -.127)
			m.frame = old.translated_local(post)
			m.frame.basis.y -= old.basis.z * .099
			var h := rng.randf_range(.462, .471)
			m.lathe(Vector3.ZERO, [Vector2(.029, 0), Vector2(.025, .057), Vector2(.021, .196),
					Vector2(.026, .29), Vector2(.031, .32), Vector2(.023, .35), Vector2(.031, .373),
					Vector2(.031, h), Vector2(.021, h + .008), Vector2(.029, h + .028),
					Vector2(.025, h + .042), Vector2(.016, h + .052), Vector2(0, h + .056)], wood, 12)
			m.frame = old
			var pin := Vector3(x, .847, -.167)
			m.cylinder(pin - Vector3.BACK * .033, pin + Vector3.BACK * .033, .009, .011, &"oak", 8)
		var apron := Vector3(0, .389, side * .133)
		Joinery.board(m, apron, Vector3(spread * 2, .071, .034), wood, .005)
	m.cylinder(Vector3(-spread - .02, .16, 0), Vector3(spread + .02, .16, 0), .023, .02, wood, 10)
	_saddle(m, half, wood, rng)
	if not bench:
		_back(m, wood, rng)
	var height := .47 if bench else .96
	m.collider(Vector3(0, height * .5, 0), Vector3(width, height, .38))


## Sweep the eased profile across a shallow dish. Pull the corners back,
## undulate the live edges and wear the front lip where the knees pass.
static func _saddle(m: CityMesh, half: float, wood: StringName, rng: RandomNumberGenerator) -> void:
	var first := m.vertices.size()
	var count := 16 if half < .3 else 24
	var prev := PackedVector3Array()
	for i in count + 1:
		var u := 2.0 * i / count - 1.0
		var x := half * u
		var roundoff := pow(absf(u), 8) * .037
		var lip := .194 - roundoff + rng.randf_range(-.004, .004)
		var back := -.186 + roundoff * .58 + rng.randf_range(-.003, .003)
		var sink := .019 * (1 - u * u) if half < .3 else .008 * sin(8 * x) ** 2
		var h := .476 - roundoff * .28 + rng.randf_range(-.0012, .0012)
		var section := PackedVector3Array([
			Vector3(x, .419, back + .01), Vector3(x, .419, lip - .012),
			Vector3(x, .431, lip), Vector3(x, h - .019, lip),
			Vector3(x, h - .007, lip - .007), Vector3(x, h, lip - .026),
			Vector3(x, h - sink * .64, .065), Vector3(x, h - sink, -.019),
			Vector3(x, h - sink * .63, -.091), Vector3(x, h, back + .015),
			Vector3(x, h - .013, back), Vector3(x, .43, back)])
		_sweep(m, prev, section, wood, i == count, 4)
		prev = section
	m.finish_stock(first, Vector3.UP * .447, Vector3(half * 2, .055, .38), wood)


## Face each end with a fan around an interior point. Ring order is clockwise
## looking down the length of the board from its right end.
static func _sweep(m: CityMesh, prev: PackedVector3Array, ring: PackedVector3Array,
		wood: StringName, last: bool, worn: int) -> void:
	var middle := (ring[0] + ring[ring.size() / 2]) * .5
	for j in ring.size():
		if not prev.is_empty():
			var start := m.vertices.size()
			m.quad(prev[j - 1], ring[j - 1], ring[j], prev[j], wood)
			if j == worn or j == worn + 1:
				Joinery.rub(m, start, .15)
		if prev.is_empty():
			m.tri(middle, ring[j - 1], ring[j], wood)
		elif last:
			m.tri(middle, ring[j], ring[j - 1], wood)


static func _back(m: CityMesh, wood: StringName, rng: RandomNumberGenerator) -> void:
	var arch := rng.randf_range(.061, .095)
	var phase := rng.randf() * TAU
	var first := m.vertices.size()
	var prev := PackedVector3Array()
	for i in 19:
		var u := (i - 9) / 9.0
		var x := .165 * u
		var y := .881 + arch * (1 - u * u) + .007 * sin(10 * u + phase)
		var z := -.17 - .033 * (1 - u * u)
		var h := .061 + .043 * (1 - u * u)
		var section := PackedVector3Array([
			Vector3(x, y - h, z - .014), Vector3(x, y - h, z + .012),
			Vector3(x, y - h + .008, z + .019), Vector3(x, y - .019, z + .019),
			Vector3(x, y - .006, z + .015), Vector3(x, y, z + .006),
			Vector3(x, y, z - .008), Vector3(x, y - .009, z - .02),
			Vector3(x, y - h + .01, z - .02)])
		_sweep(m, prev, section, wood, i == 18, 6)
		prev = section
	m.finish_stock(first, Vector3(0, .88, -.19), Vector3(.33, .1, .04), wood)
	# Two shaped halves leave a real pierced opening with a visible inner edge.
	for side: float in SIDES:
		var last := PackedVector3Array()
		first = m.vertices.size()
		for i in 21:
			var t := i / 20.0
			var width := .061 + .022 * cos(t * TAU + .52) + .015 * sin(t * 3 * PI)
			var hole := .018 * sqrt(maxf(0, 1 - ((i - 13) * .25) ** 2))
			var z := -.134 - .065 * t + .012 * sin(t * PI)
			var y := .449 + t * (.34 + arch)
			var outer := Vector3(side * width, y, z)
			var inner := Vector3(side * hole, y, z)
			var depth := Vector3.BACK * .013
			var ring := PackedVector3Array([inner + depth, outer + depth, outer - depth, inner - depth])
			if side < 0:
				ring.reverse()
			if i > 0:
				for j in 4:
					if j == 0 and (i < 10 or i > 17):
						continue
					m.quad(last[j - 1], last[j], ring[j], ring[j - 1], wood)
			last = ring
		m.finish_stock(first, Vector3(side * .04, .68, -.16), Vector3(.08, .41, .026), wood)
