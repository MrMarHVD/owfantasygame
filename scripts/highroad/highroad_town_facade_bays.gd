extends RefCounted
## The gables and returns seen across the road and flanking the gate. All
## dressings are in the local +Z frame of the wall they actually attach to.

const STOREY := CityHouse.STOREY
const STONES := [&"cream", &"limestone", &"trim", &"limestone", &"sand"]


static func build(host: Node3D, lots: Array, finish: Material) -> void:
	var gate := CityMesh.new()
	var street := CityMesh.new()
	for lot: Dictionary in lots:
		var frame: Transform3D = lot.frame
		var p := frame.origin
		var forecourt := p.z > 46 and absf(p.x) < 18
		if not forecourt and (p.z < 10 or absf(p.x) > 7):
			continue
		var m := gate if forecourt else street
		var h: float = lot.floors * STOREY
		var rng := RandomNumberGenerator.new()
		rng.seed = int(lot.seed) ^ 0x70A71
		# Follow the slopes and hips selected by CityRoof.build.
		var across: bool = lot.style == 2 or (lot.style == 3 and rng.randf() < 0.35)
		var hipped: bool = lot.style == 1 or (lot.style == 0 and rng.randf() < 0.75)
		var side := signf(p.x)
		m.frame = frame.translated_local(Vector3(side * lot.width * 0.5, 0, -lot.depth * 0.5))
		m.frame = m.frame.rotated_local(Vector3.UP, side * PI * 0.5)
		_return_wall(m, lot, false, rng)
		if across or hipped:
			_gutter(m, lot.depth, h, 0.13, side, true)
		# Suspend a guild lantern from the corner beside the rose trellis.
		if not forecourt and p.x > 0 and lot.style == 1:
			m.frame = m.frame.translated_local(Vector3(-lot.depth * .5 + .44, 3.08, .018))
			CityProps._lantern(m)
		if forecourt:
			m.frame = frame.translated_local(Vector3(0, 0, -lot.depth)).rotated_local(Vector3.UP, PI)
			_return_wall(m, lot, true, rng)
			if not across or hipped:
				_gutter(m, lot.width, h, 0.26, -side, false)
		elif not across and lot.style != 0:
			m.frame = frame
			_gutter(m, lot.width, h, 0.26, side, false)
	# Group fine work by sightline. At roofline distances only the base
	# silhouette is needed. No extra collision proxies in narrow alleys.
	for m: CityMesh in [gate, street]:
		if m.vertices.is_empty():
			continue
		var node := m.instantiate(host, "GateBays" if m == gate else "StreetBays", finish)
		node.visibility_range_end = 56.0 if m == gate else 45.0
		node.visibility_range_end_margin = 4.0


static func _return_wall(m: CityMesh, lot: Dictionary, back: bool, rng: RandomNumberGenerator) -> void:
	var frame := m.frame
	var span: float = lot.width if back else lot.depth
	var count := ceili(span / 0.87)
	for i in count:
		var x := span * ((i + 0.5) / count - 0.5)
		var lip := rng.randf_range(0.13, 0.176)
		var stone: StringName = STONES[rng.randi() % STONES.size()]
		var width := span / count - rng.randf_range(0.012, 0.024)
		m.box(Vector3(x, 0.077, lip * 0.5), Vector3(width, 0.31, lip), stone)
		var edge := Vector3.RIGHT * width * 0.5
		var a := Vector3(x, 0.232, lip)
		var b := Vector3(x, 0.261, 0.111)
		m.quad(a - edge, a + edge, b + edge, b - edge, &"sand")
	# Forged wall anchors mark the ends of the joists below the upper floor.
	for s: float in [-1, 1]:
		var p := Vector3(s * (span * 0.5 - 0.86), STOREY - 0.44, 0.051)
		var angle := 0.21 * s if back else 0.6
		m.box(p, Vector3(0.044, 0.47, 0.032), &"iron", Basis(Vector3.BACK, angle))
		m.box(p, Vector3(0.28, 0.032, 0.028), &"iron", Basis(Vector3.BACK, angle))
		m.cylinder(p + Vector3.FORWARD * .03, p + Vector3.BACK * .05, .067, .041, &"iron", 7)
	var bays := 2 if back else 1
	for i in bays:
		var x := (i - 0.5) * span * 0.46 if back else 0.0
		for level in lot.floors:
			m.frame = frame.translated_local(Vector3(x, level * STOREY, 0))
			_service_bay(m, rng, level)
	m.frame = frame


## Build over the small service arch. Radial voussoirs splay out from
## the glass into a raised drip hood with a protruding centre key.
static func _service_bay(m: CityMesh, rng: RandomNumberGenerator, level: int) -> void:
	var center := Vector3(0, 2.24, 0)
	for i in 11:
		var edge := PI / 11.0
		var a := Vector3.RIGHT.rotated(Vector3.BACK, i * edge + .008)
		var b := Vector3.RIGHT.rotated(Vector3.BACK, (i + 1) * edge - .008)
		var face := center + Vector3.BACK * (.24 if i == 5 else rng.randf_range(.171, .19))
		var r := .646 if i == 5 else .588
		var stone: StringName = STONES[rng.randi() % STONES.size()]
		var pa := face + a * .426
		var pb := face + b * .426
		var qa := face + a * r
		var qb := face + b * r
		m.quad(pa, qa, qb, pb, stone)
		m.quad(pa, pb, center + b * .401, center + a * .401, &"sand")
		m.quad(qa, center + a * r, center + b * r, qb, &"cream")
		m.quad(pa, center + a * .401, center + a * r, qa, &"sand")
		m.quad(qb, center + b * r, center + b * .401, pb, &"sand")
	for s: float in [-1, 1]:
		var x := .50 * s
		m.box(Vector3(x, 1.64, .137), Vector3(.147, 1.22, .084), &"limestone")
		m.box(Vector3(x, 2.216, .136), Vector3(.233, .085, .221), &"trim")
		m.box(Vector3(x, 1.097, .136), Vector3(.205, .13, .18), &"cream")
		# Diamond panes sit behind the oak transom. Each diagonal ends
		# exactly on the glazing edge so no cames cross the stone.
		for j in range(-2, 5):
			var y := 1.035 + 0.30 * j
			var lo := maxf(0, 1.035 - y)
			var hi := minf(.82, 2.24 - y)
			CityDoors._strip(m, Vector2((lo - .41) * s, y + lo),
					Vector2((hi - .41) * s, y + hi), .012, .053 + s * .001, &"shadow")
		# Leaded fan above the oak transom.
		for j in 2:
			var angle := (j + 1) * PI / 6.0
			var tip := Vector2(.396 * s * cos(angle), 2.24 + .396 * sin(angle))
			CityDoors._strip(m, Vector2(0, 2.24), tip, .021, .067, &"wood")
		var pin := Vector3(x, 1.34, .186)
		m.box(pin, Vector3(.071, .43, .019), &"cream")
		m.box(pin + Vector3.UP * .43, Vector3(.071, .42, .019), &"cream")
		if level == 0 and rng.randf() < .36:
			continue
		var hinge := m.frame
		# Leave some shutters ajar by rotating about the hinge, not the centre.
		var angle := rng.randf_range(-.03, .34) + (.53 if rng.randf() < .16 else 0.0)
		var pivot := Vector3(s * .64, 1.635, .236)
		m.frame = hinge.translated_local(pivot).rotated_local(Vector3.UP, -s * angle)
		m.frame = m.frame.translated_local(-pivot)
		CityDoors._shutter(m, s, 1.635, 1.18, 3)
		m.frame = hinge
		for y: float in [1.185, 2.085]:
			m.box(Vector3(s * .596, y, .216), Vector3(.168, .049, .041), &"iron")
			m.cylinder(Vector3(s * .64, y - .052, .244), Vector3(s * .64, y + .052, .244), .019, .019, &"iron", 6)
	m.box(Vector3(0, 1.003, .219), Vector3(1.30, .058, .10), &"trim")
	m.box(Vector3(0, .935, .176), Vector3(1.25, .063, .117), &"sand")
	if level > 0:
		for x: float in [-.44, .44]:
			m.beam(Vector3(x, .67, .029), Vector3(x, .921, .203), .133, .103, &"limestone")


## Rolled dark metal channel, saddles and a flared rainwater head. Pipe
## offsets follow the stone stringcourses down to a scupper at the plinth.
static func _gutter(m: CityMesh, span: float, h: float, eave: float, side: float, pipe: bool) -> void:
	var end := Vector3.RIGHT * (span * .5 + .08)
	var a := Vector3(0, h + .115, eave + .014)
	var b := Vector3(0, h + .019, eave + .081)
	var c := Vector3(0, h + .025, eave + .152)
	var d := Vector3(0, h + .128, eave + .197)
	m.quad(a - end, a + end, b + end, b - end, &"iron")
	m.quad(b - end, b + end, c + end, c - end, &"iron")
	m.quad(c - end, c + end, d + end, d - end, &"iron")
	m.cylinder(d - end, d + end, .021, .021, &"iron", 6)
	var ties := ceili(span / .93)
	for j in ties:
		var p := Vector3.RIGHT * span * ((j + .5) / ties - .5)
		m.beam(p + Vector3(0, h - .117, .05), p + c, .042, .033, &"iron")
		m.beam(p + c, p + d, .046, .033, &"iron")
	if not pipe:
		return
	var x := side * (span * .5 - .28)
	var head := Vector3(x, h, eave + .12)
	var neck := Vector3(x, h - .31, .173)
	m.cylinder(neck, head, .063, .163, &"iron", 9)
	m.cylinder(head - Vector3.UP * .047, head, .166, .176, &"slate", 9)
	var boot := Vector3(x, .42, .173)
	m.cylinder(boot, neck, .062, .058, &"iron", 9)
	for j in ceili(h / 1.75):
		var p := Vector3(x, .54 + j * STOREY * .5, .173)
		m.box(p, Vector3(.153, .058, .265), &"iron")
		m.cylinder(p - Vector3.UP * .043, p + Vector3.UP * .043, .076, .074, &"slate", 9)
		m.cylinder(p + Vector3.UP * .034, p + Vector3.UP * .047, .079, .079, &"gold", 9)
	var mouth := Vector3(x, .202, .40)
	m.cylinder(boot, mouth, .065, .091, &"iron", 9)
	var out := boot.direction_to(mouth)
	m.cylinder(mouth, mouth + out * .011, .094, .092, &"slate", 9)
	m.cylinder(mouth + out * .011, mouth + out * .015, .075, .075, &"shadow", 9)
	m.box(Vector3(x, -.01, .411), Vector3(.33, .153, .62), &"sand")
	for s: float in [-1, 1]:
		m.box(Vector3(x + .14 * s, .078, .413), Vector3(.057, .063, .62), &"limestone")
