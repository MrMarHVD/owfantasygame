extends RefCounted
## Moss-covered, split windfalls use Highroad's bark, end grain and wear.
## The inner, damp flank carries colonies following the cracks along the log.
const Wood := preload("res://scripts/highroad/highroad_deadfall.gd")
const Caps := preload("res://scripts/world/groves/petalfall_caps.gd")
const Pulse := preload("res://scripts/world/groves/petalfall_pulse.gd")
const Surface := TreeGenerator.SurfaceArrays
const SIDES := 32
const SHELF_ANGLES := [0.0, -.38, .4, -.21, -.51, .32]
const SHELF_OFFSETS := [.0, .29, .46, -.43, .71, -.36]
var _rng := RandomNumberGenerator.new()
var _bark := ShaderMaterial.new()
var _petals := StandardMaterial3D.new()
var _fallen := Surface.new()


func build(root: Node3D, land: RefCounted) -> void:
	_rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 842173)
	_bark.shader = preload("res://assets/groves/petalfall_wood.gdshader")
	_bark.set_shader_parameter("split", preload("res://assets/textures/highroad_village/rough_wood_diff_1k.jpg"))
	_bark.set_shader_parameter("bark", preload("res://assets/textures/vegetation/Bark007_1K-JPG_Color.jpg"))
	_bark.set_shader_parameter("relief", preload("res://assets/textures/vegetation/Bark007_1K-JPG_NormalGL.jpg"))
	_bark.set_shader_parameter("moss", preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg"))
	_petals.vertex_color_use_as_albedo = true
	_petals.cull_mode = BaseMaterial3D.CULL_DISABLED
	_petals.roughness = .56
	_fallen = Surface.new()
	_log(root, land, 18, 1, .43, .85)
	_log(root, land, -12, -1, .39, 1.22)
	for z: float in [9, -2, -23, -29, -45, 35, 48]:
		_log(root, land, z, -1 if _rng.randf() > .55 else 1, _rng.randf_range(.18, .31), _rng.randf_range(0, 7))
	var litter := MeshInstance3D.new()
	litter.name = "ShedPetals"
	litter.mesh = _mesh(_fallen)
	litter.material_override = _petals
	litter.visibility_range_end = 40
	root.add_child(litter)


func _log(root: Node3D, land: RefCounted, z: float, side: float, radius: float, phase: float) -> void:
	var hero := radius > .32
	var source := Wood.new()
	source._rng.seed = _rng.randi()
	source._wood = Surface.new()
	var direction := Vector3(side, 0, -.97 if hero else _rng.randf_range(-1, .5)).normalized()
	var flank := direction.cross(Vector3.UP) * side
	var x: float = land.path_x(z) + side * (1.7 if hero else _rng.randf_range(2.6, 6.2))
	var a := Vector3(x, 0, z) - flank * radius * 1.13 - direction * radius * .66
	var b := a + direction * radius * _rng.randf_range(9, 12)
	a.y = land.height(a.x, a.z) + radius * .36
	b.y = land.height(b.x, b.z) + radius * .27
	source._bough(a, b, radius, radius * .65, .96, SIDES)
	for i in 15:
		var point := a.lerp(b, i / 14.0)
		point += flank * side * sin(i * PI / 14.0) * radius * .32
		land.reserve_wood(point.x, point.z, radius * 1.03)
		if i == 11:
			# The large caps grow at the opposite end of the windfall.
			land.fallen_logs.append(Vector2(point.x, point.z))
	_fracture(source, a, b, radius, flank, direction)
	_moss(source._wood, side, hero)
	var pulse := Pulse.new()
	pulse.name = "Windfall%d" % int(z)
	root.add_child(pulse)
	var body := MeshInstance3D.new()
	body.name = "SplitBark"
	body.mesh = _mesh(source._wood)
	body.material_override = _bark
	body.visibility_range_end = 82
	pulse.add_child(body)
	var solid := StaticBody3D.new()
	solid.collision_layer = 2
	solid.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = body.mesh.create_trimesh_shape()
	solid.add_child(shape)
	pulse.add_child(solid)
	var cap := _colony(pulse, source._wood, flank, side, radius, a.distance_to(b), phase)
	land.fungi.append(Vector2(cap.x, cap.z))
	for j in 56:
		var point := a.lerp(b, _rng.randf()) + flank * _rng.randf_range(radius, radius + 1.17)
		point.y = land.height(point.x, point.z) + .009
		_petal(_fallen, point, _rng.randf() * TAU, _rng.randf_range(.026, .058))


func _fracture(source: Wood, a: Vector3, b: Vector3, radius: float, flank: Vector3, direction: Vector3) -> void:
	var axis := a.direction_to(b)
	# Expose a broken cambium rim and a deep hollow instead of a sawn disc.
	var wood := source._wood
	var stride := SIDES + 1
	var hull_indices := 6 * 6 * SIDES
	wood.indices = wood.indices.slice(0, hull_indices) + wood.indices.slice(hull_indices + 3 * SIDES)
	var old_state := _rng.state
	var frame := axis.cross(Vector3.UP).normalized()
	var ring := PackedFloat32Array()
	for j in SIDES:
		var theta := TAU * j / SIDES
		var radial := frame.rotated(axis, theta)
		var depth := -.23 + .25 * sin(3 * theta) + .31 * cos(theta) + _rng.randf_range(-.41, .31)
		if j % 9 == 0:
			depth += .45
		ring.append(depth)
		var edge := a + radius * (radial * (1.0 + .08 * sin(5 * theta)) + axis * depth)
		wood.vertices[j] = edge
	wood.vertices[SIDES] = wood.vertices[0]
	for row in 7:
		for j in stride:
			var theta := TAU * j / SIDES
			var radial := frame.rotated(axis, theta)
			var fall: float = [1.0, .89, .81, .74, .59, .36, .0][row]
			var inward: float = [0, .07, .13, .28, .61, 1.08, 1.46][row]
			var shade: float = [.19,.39,.52,.23,.09,.031,.01][row]
			var depth := ring[j % SIDES] * fall + inward
			var collapse := .11 * sin(6 * theta) + .08 * sin(11 * theta) + .11 * cos(2 * theta)
			var p := a + radius * (radial * fall * (1.0 + collapse) + axis * depth)
			if row == 0:
				p = wood.vertices[j]
			var n := (-axis * fall - radial * inward).normalized()
			var grain := Vector2(theta * .37, .32 * depth)
			var color := Color(.79,.45,.23) * shade * (.7 + .28 * sin(17 * theta))
			var k := wood.add_vertex(p, n, axis.cross(radial), grain, Vector2(1,0), color)
			if row and j:
				wood.indices.append_array([k-stride-1,k-1,k,k-stride-1,k,k-stride])
	# Shingles cling to the upper bark and break away in long narrow strips.
	for i in 52:
		var t := _rng.randf_range(.01, .80)
		var tilt := _rng.randf_range(.16, 2.35)
		var side := signf(direction.x)
		var ray := flank * cos(tilt) + Vector3.UP * sin(tilt)
		var width := _rng.randf_range(.032, .15) * radius
		var p := _seat(wood, t, side, tilt) - ray * width * .4
		var q := _seat(wood, t + _rng.randf_range(.058, .179), side, tilt + .13)
		source._bough(p, q, width, width * .62, .91, 7)
	_rng.state = old_state
	# Short broken branch collars.
	for j in 4:
		var start := a.lerp(b, _rng.randf_range(.2, .88))
		var ray := (Vector3.UP - flank * _rng.randf_range(.09, 2.0) + direction * .65).normalized()
		var end := start + ray * radius * _rng.randf_range(1.25, 1.6)
		source._bough(start, end, radius * .23, radius * .13, .79, 10)


## Highroad boughs have six axial intervals and a duplicated seam. Sample
## the actual bark triangles so neither hollow flutes nor broken ends leave
## a gap under the short stalks.
func _seat(wood: Surface, t: float, side: float, angle: float) -> Vector3:
	var around := fposmod(-angle if side > 0 else PI + angle, TAU) * SIDES / TAU
	var row := t * 6.0
	var stride := SIDES + 1
	var i := floori(row) * stride + floori(around)
	var u := around - floorf(around)
	var v := row - floorf(row)
	var a := wood.vertices[i]
	var d := wood.vertices[i + stride + 1]
	if u < v:
		return a * (1.0 - v) + d * u + wood.vertices[i + stride] * (v - u)
	return a * (1.0 - u) + d * v + wood.vertices[i + 1] * (u - v)


func _colony(pulse: Pulse, wood: Surface, flank: Vector3, side: float, radius: float, length: float, phase: float) -> Vector3:
	var hero := radius > .32
	var caps := Caps.new()
	var perch := Vector3.ZERO
	var last := Vector3.ZERO
	var previous_tilt := .67
	for j in 5:
		var t := .078 + j * .161
		var thick := radius * (1.0 - t * .35)
		var tilt := .81 if j == 0 else _rng.randf_range(.36, 1.2)
		if hero and j > 0:
			_filaments(wood, caps.tissue, t, j * .43, side, previous_tilt, tilt)
		previous_tilt = tilt
		for k in (6 if hero else 3):
			var angle: float = tilt + SHELF_ANGLES[k]
			var along: float = SHELF_OFFSETS[k]
			var ray := flank * cos(angle) + Vector3.UP * sin(angle)
			var size := thick * (.51 if k == 0 else _rng.randf_range(.165, .305))
			var foot := _seat(wood, t + along * thick / length, side, angle) - ray * size * .09
			var top := caps.oyster(foot, flank.rotated(Vector3.UP, along * .45), size,
					j * .43 + k * .076, _rng.randf() * TAU, hero and j < 3)
			if j == 0 and k == 0:
				perch = top
			elif j == 4 and k == 0:
				last = top
			elif _rng.randf() < .19:
				_petal(_fallen, top, _rng.randf() * TAU, .043)
	var drift := Surface.new()
	_petal(drift, Vector3.ZERO, .43, .073)
	var mesh := _mesh(drift)
	mesh.surface_set_material(0, _petals)
	pulse.plant(_mesh(caps.tissue), mesh, perch, last, phase)
	return perch


## Sparse strands of mycelium curl over the bark between the fans.
func _filaments(wood: Surface, tissue: Surface, t: float, delay: float,
		side: float, start: float, end: float) -> void:
	for strand in 3:
		for i in 31:
			var f := i / 30.0
			var u := t - (1.0 - f) * .161
			var a := lerpf(start, end, smoothstep(.0, 1.0, f))
			a += sin(PI * f) * ((strand - 1) * .17 + .038 * sin(i * .86 + strand * 5.0))
			var n := wood.normals[roundi(fposmod(-a if side > 0 else PI + a, TAU) * SIDES / TAU)]
			var age := delay - .43 * (1.0 - f)
			var mask := Vector2(age, .35 + .23 * sin(i * .72))
			for edge in [-1.0, 1.0]:
				var p := _seat(wood, u, side, a + edge * .005) + .002 * n
				var k := tissue.add_vertex(p, n, Vector3.RIGHT, Vector2(f, 0.0), mask, Color(.17, .15, .071))
				if i and edge > 0:
					tissue.indices.append_array([k-3, k-1, k, k-3, k, k-2])


func _mesh(surface: Surface) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.to_mesh_arrays())
	return mesh


func _petal(surface: Surface, center: Vector3, spin: float, size: float) -> void:
	for i in 7:
		var t := i / 6.0
		var width := .42 * pow(sin(t * PI) + .001, .58) * (.53 + .93 * t)
		var shade := Color(.24, .043, .41).lerp(Color(.86, .38, .94), t)
		for j in range(-2, 3):
			var p := Vector3(width * j * .5, (t - .43) ** 2 * .73 + absf(j) * .065, t - .48)
			var pos := center + p.rotated(Vector3.UP, spin) * size
			var k := surface.add_vertex(pos, Vector3.UP, Vector3.RIGHT, Vector2.ZERO, Vector2.ZERO, shade)
			if i and j > -2:
				surface.indices.append_array([k-6, k-1, k, k-6, k, k-5])


## Velvet pads in bark creases, with taller lance leaves on the damp crest.
func _moss(wood: Surface, side: float, hero: bool) -> void:
	var state := _rng.state
	for i in (110 if hero else 22):
		var t := _rng.randf_range(.005, .97)
		var angle := _rng.randf_range(1.04, 2.35)
		var tall := _rng.randf() < .15
		var count := 14 if tall else 25
		for j in count:
			var pos := _seat(wood, clampf(t + _rng.randfn(0, .012), .0, .99), side, angle + _rng.randfn(0, .08))
			var forward := Vector3.FORWARD.rotated(Vector3.UP, TAU * j / count)
			var across := forward.cross(Vector3.UP)
			var height := _rng.randf_range(.068,.18) if tall else _rng.randf_range(.023,.064)
			var width := height * (.102 if tall else .19)
			var green := Color(.144, .218, .037) * _rng.randf_range(.52, 1.35)
			for row in 4:
				var u := row / 3.0
				var center := pos + Vector3.UP * (sin(u * 2.19) * height - .012) + forward * height * u * u
				var normal := (Vector3.UP * u - forward * cos(u * 2.19)).normalized()
				for edge: int in [-1,1]:
					var point := center + across * width * edge * sin(PI * (.94 * u + .035))
					var shade := green * (.16 + u)
					var k := _fallen.add_vertex(point, normal, across, Vector2.ZERO, Vector2.ZERO, shade)
					if row and edge > 0:
						_fallen.indices.append_array([k-3, k-1, k, k-3, k, k-2])
	_rng.state = state
