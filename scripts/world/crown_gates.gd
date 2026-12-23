extends RefCounted
## Local +Z runs from sand to promenade, +X towards decreasing survey angles.
## Keep the through route level. Four stairwells open off its +X wall.

const Finish := preload("res://scripts/world/crown_materials.gd")
const Fire := preload("res://scripts/world/oreic_torch.gd")
const ARCH := 21
const SPRING := 2.7
const STEP := TAU / 384.0
const UP := Vector3.UP
const OUT := Vector3.BACK
const SIDES := [-1.0, 1.0]

var _shell := CityMesh.new()
var _stone := CityMesh.new()
var _metal := CityMesh.new()
var _rng := RandomNumberGenerator.new()


static func build(parent: Node3D) -> void:
	var vault := Node3D.new()
	vault.name = "Vault"
	var common := new()
	common._rng.seed = 0x401F
	common._barrel()
	common._install(vault)
	for i in 8:
		var a := i * TAU / 8
		var gate := Node3D.new()
		gate.name = "Gate%d" % i
		gate.position = Vector3(256 * cos(a), 20, 192 * sin(a))
		gate.basis = Basis(UP, PI * 0.5 - a)
		parent.add_child(gate)
		gate.add_child(vault.duplicate() if i < 7 else vault)
		var sector := new()
		sector._rng.seed = WorldGen.chunk_seed(Vector2i(i, 0), 0x40AD)
		sector._podium(gate, a, i % 2 == 0)
		sector._install(gate)
		for j in 10:
			var light := Fire.new()
			gate.add_child(light)
			light.install(Vector3(4.15 if j % 2 else -4.15, 2.48, 10 + 12 * j),
					sector._rng.randf() * 40.0, true)


func _install(parent: Node3D) -> void:
	var shell := _shell.instantiate(parent, "Masonry", Finish.stone(Color("c9bcb0")))
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = shell.mesh.create_trimesh_shape()
	body.add_child(shape)
	shell.add_child(body)
	_stone.instantiate(parent, "Ashlar", Finish.stone())
	_metal.instantiate(parent, "Bronze", Finish.gold())


## Oblique gate planes follow the tangent of the oval. The vault itself
## stays radial so the diagonal routes are straight, too.
func _podium(gate: Node3D, a: float, stair: bool) -> void:
	var radius := 192 + 64 * sin(a) * sin(a)
	var tilt := 64 * sin(a) * cos(a)
	_portal(0, tilt / radius)
	_portal(128, tilt / (radius + 128))
	_vault(0, 6, tilt / radius, 0, stair)
	_vault(122, 128, 0, tilt / (radius + 128), false)
	# Trim exactly at the jambs and at the upper landing. The remaining
	# points share the seating mesh's 384 subdivisions.
	var left := Vector3(-5, 0, -5 * tilt / radius)
	var right := -left
	# Follow the widening seating wedges except where the rectangular
	# stairwell must stay parallel to the gate.
	var spread := 0.0 if stair else 5.0 * 8.0 / radius
	_deck(left, right, left + OUT*8 + Vector3.LEFT*spread, right + OUT*8 + Vector3.RIGHT*spread)
	for side: float in SIDES:
		var prev := left if side < 0 else right
		var back := prev + OUT*8 + Vector3.RIGHT*spread*side
		if stair and side > 0:
			_stair()
			for j in 4:
				var x := 8.0 + 3 * j
				var p := Vector3(x, 0, (448 - radius) * (sqrt(1 - x * x / (radius * radius)) - 1))
				var q := Vector3(x, 0, (456 - radius) * (sqrt(1 - x * x / pow(radius + 8, 2)) - 1) + 8)
				_wall(prev, p)
				_deck(prev, p, Vector3(prev.x, 0, 2.5), Vector3(x, 0, 2.5))
				_deck(Vector3(prev.x, 0, 5.5), Vector3(x, 0, 5.5), back, q)
				prev = p
				back = q
		for j in range(1, 25):
			# Overlap the sector ends by 5 mm. Independent gate transforms
			# otherwise leave a sub-millimetre physics seam under the aisle.
			var angle := a - (j * STEP + (.000012 if j == 24 else 0.0)) * side
			var p := gate.transform.inverse() * Vector3(256 * cos(angle), 20, 192 * sin(angle))
			var q := p + gate.basis.inverse() * Vector3(8 * cos(angle), 0, 8 * sin(angle))
			if (p.x - prev.x) * side < 1:
				continue
			if side > 0:
				_wall(prev, p)
				_deck(prev, p, back, q)
			else:
				_wall(p, prev)
				_deck(p, prev, q, back)
			prev = p
			back = q


func _deck(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var h := 6 * UP
	_shell.quad(a + h, c + h, d + h, b + h, &"white")


func _wall(a: Vector3, b: Vector3) -> void:
	var top := UP * 6
	_shell.quad(b, a, a + top, b + top, &"limestone")
	var n := UP.cross(b - a).normalized()
	# Raised plinth, worn drip course, overhanging cornice.
	var profile := [Vector2(.29, 0), Vector2(.29, .53), Vector2(.16, .66),
			Vector2(.16, .79), Vector2(.04, .82), Vector2(.04, 5.24),
			Vector2(.18, 5.29), Vector2(.18, 5.44), Vector2(.32, 5.64),
			Vector2(.36, 5.83), Vector2(.29, 6), Vector2(0, 6)]
	for j in profile.size() - 1:
		var p: Vector3 = n * profile[j].x + UP * profile[j].y
		var q: Vector3 = n * profile[j+1].x + UP * profile[j+1].y
		_stone.quad(b+p, a+p, a+q, b+q, &"white" if j > 4 else &"curb")
	# Recessed horizontal joints and staggered, individually battered edges.
	for row in 5:
		var y := .82 + .884 * row
		var split := _rng.randf_range(.25, .42) if row % 2 else _rng.randf_range(.55, .76)
		var mid := a.lerp(b, split)
		_block(a + UP*y, mid + UP*y, UP*.884, n, .10)
		_block(mid + UP*y, b + UP*y, UP*.884, n, .10)


func _block(a: Vector3, b: Vector3, rise: Vector3, n: Vector3, depth: float) -> void:
	var u := a.direction_to(b)
	var v := rise.normalized()
	var edge := n * _rng.randf_range(depth * .79, depth)
	var lo := _rng.randf_range(.012, .059)
	var hi := _rng.randf_range(.012, .035)
	var p := a + edge + (u + v) * lo
	var q := b + edge + (v - u) * hi
	var r := b + rise + edge - (u + v) * lo
	var s := a + rise + edge + (u - v) * hi
	var color := Color.WHITE.darkened(_rng.randf_range(.00, .16))
	_stone._face(q, p, s, r, color)
	_stone._face(b, a, p, q, color)
	_stone._face(a, a+rise, s, p, color)
	_stone._face(a+rise, b+rise, r, s, color)
	_stone._face(b+rise, b, q, r, color)


func _stair() -> void:
	# A smooth physical ramp through the nosings keeps the camera steady.
	var foot := Vector3(5, 0, 2.5)
	var run := Vector3(12, 6, 0)
	var width := OUT * 3
	# Let the landing start just under the last visible tread. Jolt can
	# otherwise miss a vertical ray on the exact join of two large faces.
	_shell.quad(foot, foot+width, foot+width+run, foot+run, &"mortar")
	_stone.collider(Vector3(17, 5.95, 4), Vector3(.08, .10, 3))
	for j in 36:
		var p := foot + run * (j / 36.0)
		_stone.box(p + Vector3(.156, .045, 1.5), Vector3(.354, .244, 3), &"white")
	for side: float in SIDES:
		var p := Vector3(5, 0, 4 + side*1.5)
		var end := p + Vector3(12, 6, 0)
		if side < 0:
			_shell.tri(p, end, p + UP*6, &"white")
		else:
			_shell.tri(p, p + UP*6, end, &"white")
		var lip := Vector3(11, 6.29, 4 + side*1.62)
		_stone.box(lip, Vector3(12, .58, .24), &"limestone")
		_stone.box(lip + UP*.32, Vector3(12, .095, .3), &"white")
		_stone.collider(lip, Vector3(12, .7, .24))
		var jamb := Vector3(4.95, 1.35, 4 + side*1.68)
		_stone.box(jamb, Vector3(.36, 2.7, .32), &"white")
		for y: float in [.23, 2.49]:
			_stone.box(Vector3(jamb.x, y, jamb.z), Vector3(.48, .42, .4), &"cream")
		var grip := p + Vector3(.12, .96, -side*.19)
		_metal.cylinder(grip, grip + run, .047, .047, &"gold", 8)
		for j in 7:
			var joint := grip + run * (j/6.0)
			_metal.cylinder(joint - UP*.98, joint, .032, .032, &"iron", 8)
			_metal.ball(joint, Vector3.ONE*.069, &"gold")
	_stone.box(Vector3(4.95, 2.8, 4), Vector3(.46, .34, 3.81), &"cream")
	_metal.box(Vector3(4.7, 2.71, 4), Vector3(.05, .053, 3.71), &"gold")
	_shell.quad(Vector3(5, SPRING, 5.5), Vector3(5, SPRING, 2.5),
			Vector3(5, 6, 2.5), Vector3(5, 6, 5.5), &"white")


func _curve(i: int, margin: float = 0) -> Vector3:
	var a := PI * i / ARCH
	return Vector3(cos(a) * (5 + margin), SPRING + sin(a) * (2.55 + margin), 0)


func _vault(lo: float, hi: float, slope0: float = 0, slope1: float = 0, stair := false) -> void:
	for j in ARCH:
		var p := _curve(j)
		var q := _curve(j+1)
		_shell.quad(p + OUT*(lo + p.x*slope0), p + OUT*(hi + p.x*slope1),
				q + OUT*(hi + q.x*slope1), q + OUT*(lo + q.x*slope0), &"cream")
	for side: float in SIDES:
		var a := Vector3(side*5, 0, lo + side*5*slope0)
		var b := Vector3(side*5, 0, hi + side*5*slope1)
		if stair and side > 0:
			_side_wall(a, Vector3(5, 0, 2.5))
			_side_wall(Vector3(5, 0, 5.5), b)
		elif side > 0:
			_side_wall(a, b)
		else:
			_side_wall(b, a)


func _side_wall(a: Vector3, b: Vector3) -> void:
	_shell.quad(a, b, b + UP*SPRING, a + UP*SPRING, &"cream")
	var along := a.direction_to(b)
	var n := along.cross(UP)
	for j in 4:
		var p := a + UP*(.675*j)
		var left := a.distance_to(b)
		while left > .001:
			var w := _rng.randf_range(1.02, 2.26)
			if left - w < .7:
				w = left
			var q := p + along * w
			_block(q, p, UP*.675, n, .085)
			left -= w
			p = q


func _barrel() -> void:
	_vault(6, 122)
	for j in 10:
		var z := 10.0 + 12 * j
		for side: float in SIDES:
			var p := Vector3(side * 4.9, 0, z)
			_stone.box(p + UP*1.33, Vector3(.29, 2.66, .61), &"white")
			_stone.box(p + UP*.24, Vector3(.46, .48, .81), &"curb")
			_stone.box(p + UP*2.59, Vector3(.51, .22, .85), &"marble")
			_stone.collider(p + UP*1.35, Vector3(.41, 2.7, .7))
			if side == (1.0 if j % 2 else -1.0):
				_sconce(p, side)
		for k in ARCH:
			var a := _curve(k, -.2) + OUT*(z-.3)
			var b := _curve(k+1, -.2) + OUT*(z-.3)
			var c := _curve(k+1, .04) + OUT*(z-.3)
			var d := _curve(k, .04) + OUT*(z-.3)
			_prism(a, d, c, b, .6, &"white")
	# Broad paving settles into the sand at each end of the hall.
	var z := 1.2
	while z < 126:
		var end := z + _rng.randf_range(.89, 1.64)
		var x := -5.0
		while x < 4.999:
			var edge := x + _rng.randf_range(1.2, 2.3)
			if edge > 4.36:
				edge = 5.0
			_block(Vector3(x, 0, z), Vector3(edge, 0, z), OUT*(end-z), UP, .033)
			x = edge
		z = end


func _sconce(p: Vector3, side: float) -> void:
	var base := p + Vector3(-side*.75, 2.28, 0)
	_metal.beam(p + UP*1.74, base - UP*.14, .075, .075, &"iron")
	_metal.beam(p + UP*2.17, base - UP*.11, .08, .08, &"iron")
	_metal.lathe(base, [Vector2(0, -.28), Vector2(.06, -.24), Vector2(.08, -.16),
			Vector2(.29, -.04), Vector2(.31, .04), Vector2(.26, .04), Vector2(0, -.09)],
			&"iron", 12, {1:&"gold", 3:&"gold"})
	for j in 8:
		var v := OUT.rotated(UP, j * TAU / 8)
		_metal.cylinder(base + v*.28, base + v*.32 + UP*.12, .036, .01, &"gold", 5)


func _prism(a: Vector3, b: Vector3, c: Vector3, d: Vector3, depth: float, tint: StringName) -> void:
	var e := OUT * depth
	_stone.quad(d, c, b, a, tint)
	_stone.quad(a+e, b+e, c+e, d+e, tint)
	_stone.quad(a, b, b+e, a+e, tint)
	_stone.quad(b, c, c+e, b+e, tint)
	_stone.quad(c, d, d+e, c+e, tint)
	_stone.quad(d, a, a+e, d+e, tint)


func _portal(depth: float, tilt: float) -> void:
	var exterior := depth > 0
	var sign_z := 1.0 if exterior else -1.0
	var pose := Transform3D(Basis(Vector3(1, 0, tilt) * sign_z, UP, OUT * sign_z), OUT * depth)
	_shell.frame = pose
	_stone.frame = pose
	_metal.frame = pose
	for i in ARCH:
		var a := _curve(i)
		var b := _curve(i+1)
		_shell.quad(a, Vector3(a.x, 6, 0), Vector3(b.x, 6, 0), b, &"white")
		var c := _curve(i, .81)
		var d := _curve(i+1, .81)
		var setback := _rng.randf_range(.52, .61)
		_prism(a.lerp(b, .014), c.lerp(d, .014), d.lerp(c, .014), b.lerp(a, .014),
				setback, &"white" if i % 3 else &"marble")
		_metal.cylinder(_curve(i, .13) + OUT*.59, _curve(i+1, .13) + OUT*.59,
				.058, .058, &"gold", 8)
		_prism(c, _curve(i, .96), _curve(i+1, .96), d, .43, &"cream")
	for side: float in SIDES:
		var p := Vector3(5.56*side, 0, .28)
		_stone.box(p + UP*1.35, Vector3(1.12, 2.7, .61), &"limestone")
		_stone.box(p + UP*.27, Vector3(1.33, .54, .97), &"white")
		_stone.box(p + UP*2.58, Vector3(1.41, .24, .94), &"white")
		for j in 4:
			var flute := p + Vector3(.245*j - .37, .55, .29)
			_stone.cylinder(flute, flute + UP*1.91, .116, .102, &"white", 9)
		for y: float in [.56, 2.44]:
			_metal.box(p + UP*y, Vector3(1.18, .078, .86), &"gold")
		# Collider boxes stay orthogonal even on the skew jambs.
		var center := pose * (p + UP*1.35)
		_stone.solids.append(Transform3D(Basis.from_scale(Vector3(1.18, 2.7, .85)), center))
	if exterior:
		# The tympanum sits behind the upper arch of the outer gallery.
		var hub := Vector3(0, 6.15, -.37)
		_shell.box(Vector3(0, 6.10, -.185), Vector3(10.38, .20, .37), &"cream")
		for j in 24:
			var a := Vector3(cos(PI*j/24), sin(PI*j/24), 0)
			var b := Vector3(cos(PI*(j+1)/24), sin(PI*(j+1)/24), 0)
			_shell.tri(hub, hub + a*5.18, hub + b*5.18, &"cream")
			_prism(hub + a*4.66, hub + a*5.1, hub + b*5.1, hub + b*4.66, .12, &"white")
		for j in 17:
			var v := Vector3(cos(PI*j/16), sin(PI*j/16), 0)
			var start := hub + v*1.55 + OUT*.045
			_metal.cylinder(start, start + v*(2.96 if j % 2 else 2.45), .126, .02, &"gold", 6)
		_lion(UP*6.79 + OUT*.51, 1.58)
	else:
		_lion(UP*5.84 + OUT*.7, 1.0)
	_shell.frame = Transform3D.IDENTITY
	_stone.frame = Transform3D.IDENTITY
	_metal.frame = Transform3D.IDENTITY


## Chased bronze lion mask. Layer the locks behind the ears, then model
## the eye sockets, divided muzzle and folded brow proud of the keystone.
func _lion(p: Vector3, size: float) -> void:
	var old := _metal.frame
	_metal.frame = old.translated_local(p).scaled_local(Vector3.ONE*size)
	_metal.cylinder(OUT*-.48, OUT*.06, .82, .9, &"iron", 28)
	for j in 24:
		var angle := TAU*j/24
		var v := Vector3(cos(angle), sin(angle), 0)
		var length := 1.08 if j % 2 else 1.21
		var tip := v*length + Vector3(-v.y, v.x, 0)*.13
		_metal.cylinder(v*.66 + OUT*.17, tip, .166, .027, &"gold", 6)
	_metal.ball(OUT*.19, Vector3(.61, .76, .32), &"gold", 16, 10)
	for side: float in SIDES:
		_metal.ball(Vector3(side*.56, .48, .21), Vector3(.19, .22, .12), &"gold")
		_metal.ball(Vector3(side*.265, .105, .47), Vector3(.154, .072, .057), &"shadow")
		_metal.ball(Vector3(side*.245, .105, .52), Vector3(.065, .05, .044), &"white")
		_metal.cylinder(Vector3(side*.09, .19, .5), Vector3(side*.49, .34, .43),
				.099, .065, &"gold")
		_metal.ball(Vector3(side*.169, -.29, .55), Vector3(.22, .18, .17), &"gold")
		_metal.cylinder(Vector3(side*.24, -.39, .596), Vector3(side*.19, -.62, .57),
				.06, .008, &"white", 6)
	_metal.ball(Vector3(0, -.465, .42), Vector3(.275, .17, .11), &"shadow")
	_metal.cylinder(Vector3(0, .22, .435), Vector3(0, -.17, .626), .122, .186, &"gold")
	_metal.ball(Vector3(0, -.18, .737), Vector3(.175, .099, .076), &"iron")
	_metal.frame = old
