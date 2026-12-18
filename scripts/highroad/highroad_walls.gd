class_name HighroadWalls
extends Node3D
## Loose courses of stone follow the grade. Each run is one opaque surface
## with a separate, shorter visibility range for the tangled growth.

# Side, first station, last station, courses, intact coping.
const RUNS := [
	[-1, 242, 251, 3, false], [-1, 253, 268, 5, false], [-1, 268, 282, 6, true],
	[1, 196, 210.8, 5, false], [1, 213.2, 226, 6, true],
	[-1, 140, 144, 3, false], [-1, 146, 152, 4, false], [-1, 155, 158, 2, false],
	[-1, 69, 74.55, 5, true], [-1, 75.45, 86, 5, true], [-1, 86, 95, 3, false],
	[1, 69, 74.55, 5, true], [1, 75.45, 82, 5, true], [1, 85, 91, 4, false]
]
const SIDES := [-1.0, 1.0]

var _rng := RandomNumberGenerator.new()
var _stone := ShaderMaterial.new()
var _detail := CityPaint.material()
var _light := StandardMaterial3D.new()
var _blocks: CityMesh
var _vines: CityMesh


func build() -> void:
	_rng.seed = HighroadPlan.SEED ^ 0x76cb
	_stone.shader = preload("res://assets/shaders/highroad_walls.gdshader")
	_stone.set_shader_parameter("stone", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
	_stone.set_shader_parameter("normal_map", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
	_stone.set_shader_parameter("rough", preload("res://assets/textures/terrain/mossy_rock_rough_2k.jpg"))
	_stone.set_shader_parameter("grass", preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg"))
	_light.albedo_color = Color("ffad57")
	_light.emission_enabled = true
	_light.emission = Color("ff9c37")
	_light.emission_energy_multiplier = 4.5
	for segment in RUNS:
		_run(segment[0], segment[1], segment[2], segment[3], segment[4])
	_shrine()
	for side: float in SIDES:
		_beacon(side)
	_blocks = null
	_vines = null


static func _bed(z: float, side: float) -> Vector3:
	var offset := 3.92 + 0.14 * sin(0.45 * z) + 0.08 * sin(0.78 * z)
	var x := HighroadPlan.road_x(z) + side * offset
	return Vector3(x, HighroadPlan.height(x, z), z)


## Local +Z is the face seen from the lane, X runs along the beds.
static func _face(a: Vector3, b: Vector3, side: float) -> Basis:
	var along := (b - a).slide(Vector3.UP).normalized() * side
	return Basis(along, Vector3.UP, along.cross(Vector3.UP))


func _run(side: float, lo: float, hi: float, count: int, dressed: bool) -> void:
	_blocks = CityMesh.new()
	_vines = CityMesh.new()
	var course := -0.22
	var tops := PackedFloat32Array()
	var setback := 0.0 if dressed else minf((hi - lo) * .08, .35)
	for row in range(count + 1):
		var coping := row == count
		var thickness := _rng.randf_range(0.19, 0.284) if row else 0.38
		if coping:
			thickness = 0.128
		var width := 0.78 if coping else 0.74 - row * 0.027
		var z := lo
		# Fall away at the ends of a broken wall. Narrow the upper courses
		# progressively so each broken edge still bears on the block below.
		var trim := row * setback
		z += trim
		var end := hi - trim
		var a := _bed(z, side)
		while z < end - 0.001:
			var length := _rng.randf_range(.39, .91) * (1.27 if coping else 1.0)
			if end - z < length + .29:
				length = end - z
			var b := _bed(z + length, side)
			var axes := _face(a, b, side)
			var center := a.lerp(b, .5) + Vector3.UP * (course + thickness * .5)
			var span := absf((b - a).dot(axes.x))
			var rise := (b.y - a.y) * side / span
			var size := Vector3(span + .018, thickness + .016, width + _rng.randf_range(-.06, .06))
			_block(Transform3D(axes, center), size, rise, row == 0, coping)
			z += length
			a = b
		course += thickness
		tops.append(course)
	var steps := ceili((hi - lo) / 1.6)
	for i in steps:
		var a := _bed(lerpf(lo, hi, float(i) / steps), side)
		var b := _bed(lerpf(lo, hi, float(i + 1) / steps), side)
		var axes := _face(a, b, side)
		var center := _bed((a.z + b.z) * .5, side)
		var depth := minf(center.z - lo, hi - center.z)
		var last_row := count if dressed else mini(count, floori(depth / setback))
		var height := tops[last_row]
		_blocks.collider(center + Vector3.UP * (height * .5 - .08),
				Vector3(absf((b-a).dot(axes.x)) + .04, height + .16, .65), axes)
		if last_row == count and (i % 3 == 1 or _rng.randf() < .37):
			_climber(Transform3D(axes, center), height)
		else:
			_sprays(Transform3D(axes, center), height)
		if not dressed or _rng.randf() < .28:
			_scree(center, axes)
	var label := ("West" if side < 0.0 else "East") + str(int(lo))
	_batch(_blocks, label, _stone, 96.0)
	_batch(_vines, label + "Ivy", _detail, 48.0)


func _batch(mesh: CityMesh, label: String, mat: Material, reach: float) -> void:
	var instance := mesh.instantiate(self, label, mat)
	instance.visibility_range_end = reach
	instance.visibility_range_end_margin = 3.0
	var leaves := instance.get_node_or_null("Foliage") as MeshInstance3D
	if leaves:
		leaves.visibility_range_end = reach
		leaves.visibility_range_end_margin = 3.0
		leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Eight fractured corners, a rough outer face and two separate chipped
## bevels. Sloping the beds keeps the mortar line closed over a rise.
func _block(frame: Transform3D, size: Vector3, rise: float, damp: bool, cap: bool) -> void:
	var x := .5 * size.x
	var y := .5 * size.y
	var z := .5 * size.z
	var w := minf(.103, minf(x, z) * .42)
	var tint := Color(_rng.randf_range(.12, .94), .98, .84 if damp else .07)
	var joint := Color(tint.r, .68 if cap else .38, tint.b)
	var ring := PackedVector3Array()
	for corner: Vector2 in [Vector2(-x, -z), Vector2(x, -z), Vector2(x, z), Vector2(-x, z)]:
		var h := Vector3(corner.x, 0, corner.y)
		var trim_x := h - Vector3.RIGHT * signf(h.x) * _rng.randf_range(.24, 1.0) * w
		var trim_z := h - Vector3.BACK * signf(h.z) * _rng.randf_range(.24, 1.0) * w
		var reverse := h.x * h.z > 0.0
		ring.append(trim_z if reverse else trim_x)
		ring.append(trim_x if reverse else trim_z)
	var prev := PackedVector3Array()
	for level in 4:
		var inner := level == 0 or level == 3
		var direction := -1.0 if level < 2 else 1.0
		var row := PackedVector3Array()
		for p in ring:
			var chip := minf(y * .39, w * .47) * _rng.randf_range(.4, 1.28)
			var edge := p - p.normalized() * chip if inner else p
			edge.y = edge.x * rise + direction * (y - (.0 if inner else chip))
			edge += Vector3(_rng.randf_range(-.013,.013), _rng.randf_range(-.01,.01), _rng.randf_range(-.013,.013))
			row.append(frame * edge)
		for j in 8:
			if level > 0:
				_blocks._face(prev[j-1], row[j-1], row[j], prev[j], tint if level == 2 else joint)
			if level == 0:
				_blocks._triangle(row[j-1], row[j], frame * (Vector3.DOWN * y), joint)
			elif level == 3:
				_blocks._triangle(row[j], row[j-1], frame * (Vector3.UP * y), tint if cap else joint)
		prev = row


func _scree(center: Vector3, axes: Basis) -> void:
	for i in _rng.randi_range(2, 5):
		var point := center + axes * Vector3(_rng.randf_range(-.67,.67), 0, _rng.randf_range(.38,.89))
		point.y = HighroadPlan.height(point.x, point.z)
		var scale_factor := _rng.randf_range(.08,.28)
		var tilt := axes * Basis.from_euler(Vector3(.26, _rng.randf_range(-1.2,1.2), _rng.randf_range(-.5,.5)))
		_block(Transform3D(tilt, point), Vector3(1.6,.78,1.0) * scale_factor, .0, true, true)


func _leaf(root: Vector3, stem: Vector3, half_width: float, plant: StringName) -> void:
	var right := stem.cross(Vector3.BACK).normalized()
	right = right.rotated(stem.normalized(), _rng.randf_range(-.72, .72)) * half_width
	var tip := root + stem
	_vines.card(root - right, root + right, tip + right, tip - right, plant)


func _climber(frame: Transform3D, height: float) -> void:
	_vines.frame = frame
	var phase := _rng.randf_range(0.0, TAU)
	var root := Vector3(.16 * sin(phase), -.09, .375)
	var crown := root
	var steps := ceili(height * 7.0)
	for j in steps:
		var t := float(j+1) / steps
		var node := Vector3(.17 * sin(phase + t * 5.0), height * t + .045, .378 + .027 * cos(9.0*t))
		_vines.cylinder(crown, node, .021 - t*.01, .016 - t*.008, &"bark", 5)
		var fork := Vector3(.28 if j%2 else -.28, _rng.randf_range(-.04,.22), .057)
		_leaf(node, fork, .14, &"sprig")
		_leaf(node, Vector3(-fork.x*.56, -.11, .08), .084, &"bramble")
		crown = node
	# The runner crosses the cap and puts out several pendent shoots.
	var over := crown - Vector3.BACK * .64
	_vines.cylinder(crown, over, .012, .005, &"bark", 4)
	for j in 4:
		var node := crown.lerp(over, .26*j)
		_leaf(node, Vector3(.24, .08, -.07), .13, &"bramble")
		_leaf(node, Vector3(-.24, .13, .03), .13, &"sprig")
	for side: float in SIDES:
		var node := crown
		var drop := _rng.randf_range(.24, .86) * height
		for j in 6:
			var t := (j + 1) / 6.0
			var tip := crown + Vector3(side * (.42*sqrt(t) + .043*sin(phase + t*10.0)), -drop*t*t, .05)
			_vines.cylinder(node, tip, .009, .006, &"bark", 4)
			_leaf(tip, Vector3(.15 if j%2 else -.15, -.15, .042), .107, &"bramble")
			node = tip
	if _rng.randf() < .43:
		_sprays(frame, height)


func _sprays(frame: Transform3D, height: float) -> void:
	_vines.frame = frame
	var root := Vector3(_rng.randf_range(-.43,.43), -.04, _rng.randf_range(.44,.63))
	for i in 10:
		var angle := TAU * i / 10
		var stem := Vector3(.29*cos(angle), _rng.randf_range(.17,.42), .19*sin(angle) + .12)
		_leaf(root, stem, .076 if i%2 else .108, &"fern" if i%2 else &"plantain")
	var hue := &"lavender" if _rng.randf() > .36 else &"white"
	for j in _rng.randi_range(2,4):
		var stem := Vector3(_rng.randf_range(-.21,.21), minf(height, _rng.randf_range(.37,.74)), .14)
		_vines.cylinder(root, root + stem, .006, .002, &"leaf_dark", 4)
		_leaf(root + stem * .28, Vector3(.12, .17, .07), .081, &"sorrel")
		for k in 5:
			var flower := root + stem * (1.0 - .058*k)
			var out := Vector3(sin(k*2.4), .5, cos(k*2.4))
			_vines.cylinder(flower, flower + out * .031, .003, .018, hue, 6)


func _site(z: float, side: float) -> Transform3D:
	return Transform3D(_face(_bed(z-.5, side), _bed(z+.5, side), side), _bed(z, side))


func _lamp(frame: Transform3D, pos: Vector3) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = frame * pos
	lamp.light_color = Color("ffb35e")
	lamp.light_energy = 1.45
	lamp.omni_range = 3.6
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 16.0
	lamp.distance_fade_length = 10.0
	add_child(lamp)


func _beacon(side: float) -> void:
	var pier := CityMesh.new()
	pier.frame = _site(75, side)
	pier.collider(Vector3(0,.81,0), Vector3(.79,1.96,.79))
	pier.box(Vector3.ZERO, Vector3(.93,.43,.93), &"mortar")
	for i in 5:
		pier.box(Vector3.UP * (.35 + .27*i), Vector3(.71,.262,.71), &"limestone" if i%2 else &"sand")
	for i in 3:
		var breadth := .755 + i * .092
		pier.box(Vector3.UP * (1.6 + i*.094), Vector3(breadth,.094,breadth), &"trim" if i%2 else &"sand")
	pier.cylinder(Vector3.UP*1.79, Vector3.UP*1.96, .36, .233, &"slate", 8)
	pier.cylinder(Vector3.UP*1.96, Vector3.UP*2.0, .24, .24, &"gold", 8)
	for i in 8:
		var post := Vector3(cos(i*PI/4), 0, sin(i*PI/4)) * .209
		pier.cylinder(post + Vector3.UP*2, post + Vector3.UP*2.46, .019,.019, &"iron", 5)
	pier.cylinder(Vector3.UP*2.42, Vector3.UP*2.49, .26, .327, &"iron", 8)
	pier.cylinder(Vector3.UP*2.49, Vector3.UP*2.78, .344, .06, &"slate_blue", 8)
	pier.ball(Vector3.UP*2.81, Vector3.ONE*.073, &"gold")
	pier.cylinder(Vector3.UP*2.83, Vector3.UP*3.04, .056,.0, &"gold")
	var panes := CityMesh.new()
	panes.frame = pier.frame
	panes.cylinder(Vector3.UP*1.99, Vector3.UP*2.43, .202,.202, &"white", 8)
	_batch(pier, "Gatepost", _detail, 116)
	_batch(panes, "Beacon", _light, 116)
	_lamp(pier.frame, Vector3(0,2.24,.35))


## A sun carved into a roofed niche, with an offering of beeswax tapers.
func _shrine() -> void:
	var altar := CityMesh.new()
	altar.frame = _site(212, 1)
	altar.collider(Vector3(0,1.13,0), Vector3(1.81,2.63,.93))
	altar.box(Vector3.ZERO, Vector3(2.14,.38,1.28), &"mortar")
	altar.box(Vector3(0,.46,0), Vector3(1.8,.54,.91), &"sand")
	altar.box(Vector3(0,.78,.023), Vector3(2,.135,1.13), &"trim")
	altar.box(Vector3(0,1.52,-.21), Vector3(1.8,1.35,.52), &"limestone")
	altar.tri(Vector3(-.9,2.19,.05), Vector3(.9,2.19,.05), Vector3(0,2.88,.05), &"sand")
	altar.tri(Vector3(.9,2.19,-.47), Vector3(-.9,2.19,-.47), Vector3(0,2.88,-.47), &"sand")
	for side: float in SIDES:
		var foot := Vector3(side*.737,.84,.29)
		altar.cylinder(foot, foot+Vector3.UP*.18, .181,.131, &"sand", 8)
		altar.cylinder(foot+Vector3.UP*.165, foot+Vector3.UP*1.17, .125,.097, &"cream", 12)
		altar.cylinder(foot+Vector3.UP*1.17, foot+Vector3.UP*1.28, .112,.17, &"sand", 8)
		altar.box(foot+Vector3.UP*1.305, Vector3(.352,.086,.352), &"trim")
		var tilt := Basis(Vector3.BACK, -side*.65)
		altar.box(Vector3(side*.56,2.55,0), Vector3(1.51,.146,1.27), &"trim", tilt)
		for i in 8:
			var p := Vector3(side*.52,2.656,0) + tilt * Vector3(side*(i-3.5)*.189,0,0)
			altar.box(p, Vector3(.21,.084,1.36), &"slate" if i%2 else &"slate_blue", tilt)
		altar.cylinder(Vector3(side*1.15,2.22,-.72), Vector3(side*1.15,2.22,.72), .056,.056, &"gold")
	altar.cylinder(Vector3(0,3.064,-.737), Vector3(0,3.064,.737), .087,.087, &"slate_light")
	var hub := Vector3(0,1.68,.068)
	altar.cylinder(hub-Vector3.BACK*.026, hub+Vector3.BACK*.032, .578,.554, &"trim", 32)
	altar.cylinder(hub+Vector3.BACK*.03, hub+Vector3.BACK*.06, .514,.504, &"navy", 32)
	for i in 16:
		var radial := Vector3(cos(i*PI/8),sin(i*PI/8),0)
		var tangent := radial.cross(Vector3.BACK) * .044
		var tip := hub + radial * (.34 if i%2 else .47) + Vector3.BACK*.068
		var root := hub + radial * .107 + Vector3.BACK*.068
		var spine := root + Vector3.BACK*.072
		altar.tri(root+tangent,tip,spine,&"gold")
		altar.tri(spine,tip,root-tangent,&"gold")
	altar.ball(hub+Vector3.BACK*.078, Vector3(.166,.166,.108), &"gold", 16)
	var flames := CityMesh.new()
	flames.frame = altar.frame
	for i in 11:
		var base := Vector3(.082*(i-5) + _rng.randf_range(-.008,.008), .84, _rng.randf_range(.16,.47))
		var wick := base + Vector3.UP*_rng.randf_range(.065,.227)
		altar.cylinder(base, wick, .031,.028, &"linen", 8)
		flames.ball(wick+Vector3.UP*.036, Vector3(.014,.031,.014), &"white", 6, 4)
	_vines = altar
	for side: float in SIDES:
		_climber(altar.frame.translated_local(Vector3(side*.93,0,.118)), .84)
	_batch(altar, "SunShrine", _detail, 98)
	_batch(flames, "Offerings", _light, 54)
	_lamp(altar.frame, Vector3(0,1.21,.573))
