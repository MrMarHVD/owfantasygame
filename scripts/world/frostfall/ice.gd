extends RefCounted
## A glacial tongue with a tunnel cut into the snout. The wall and the vault
## share their lip vertices, so the passage stays watertight under distortion.

const PORTAL := -7.0
const LIP := -32.0
const STEP := 1.91
const COLUMNS := 361
const FACE := 42
const VAULT := 30
const ROWS := 112

var _rng := RandomNumberGenerator.new()
var _fold := FastNoiseLite.new()
var _fault := FastNoiseLite.new()
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _light := PackedColorArray()
var _index := PackedInt32Array()


func build(root: Node3D, land: RefCounted) -> void:
	_rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 8534)
	_fold.seed = 1532
	_fold.frequency = 0.11
	_fold.fractal_octaves = 4
	_fault.noise_type = FastNoiseLite.TYPE_CELLULAR
	_fault.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	_fault.frequency = 0.13
	_fault.fractal_type = FastNoiseLite.FRACTAL_NONE
	_sheet()
	_survey(land)
	land.ice_top = _points.slice((VAULT + FACE) * COLUMNS)
	# Successive lines of seracs lean down-glacier. The foremost ice
	# breaks down into a talus of calved blocks beside the river.
	for line in 4:
		var x := -84.0
		while x < 84.0:
			var width := _rng.randf_range(4.8, 10.8)
			var z := -33.0 - line * 10.5 + _rng.randf_range(-2, 2) + 4 * sin(x * 0.17)
			var base := 2.0 * line if line > 0 else -1.0
			if line > 0 and absf(x - PORTAL) < 7.0 + width:
				base = 8.0
			var top := 16.0 + line * 3.45 + 3.9 * sin(x * 0.15 + line) + _rng.randf_range(-2, 3)
			if absf(x - PORTAL) > width * 1.25 + 5.3 or line > 0:
				_shard(Vector3(x, base, z), width, top - base, 19)
				if line == 0:
					land.seracs.append(Vector3(x, z, width))
					for k in 3:
						var q := x + width * _rng.randf_range(-0.86, 0.86)
						if absf(q - PORTAL) > 10:
							var r := width * _rng.randf_range(.37, .74)
							_shard(Vector3(q, base, z + width), r, top * _rng.randf_range(.31, .81), 12)
							if r > 1.0:
								land.seracs.append(Vector3(q, z + width, r))
			x += width * _rng.randf_range(.76, 1.42)
	for i in 375:
		var x := _rng.randf_range(-73, 73)
		if absf(x - PORTAL) < 6.5:
			continue
		var t := pow(_rng.randf(), 1.8)
		var z := -29.0 + 13 * t + 3.8 * sin(x * 0.17)
		var w := _rng.randf_range(.23, 3.25) * (1.0 - t * .74)
		var y: float = land.height(x, z)
		_shard(Vector3(x, y - w * .55, z), w, w * _rng.randf_range(.91, 1.94), 5)
		if w > 1.0:
			land.seracs.append(Vector3(x, z, w))
	var mesh := _mesh()
	var mat := ice_material()
	var ice := MeshInstance3D.new()
	ice.name = "Glacier"
	ice.mesh = mesh
	ice.material_override = mat
	root.add_child(ice)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.collision_layer = 2
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	ice.add_child(body)


## The travelling glacier uses the same folded cross sections and frost as
## the ice cave. A fresh builder makes each reusable, terrain-buried block.
static func serac(seed_value: int, height: float, material: ShaderMaterial) -> ArrayMesh:
	var ice := new()
	ice._rng.seed = seed_value
	ice._fold.seed = seed_value
	ice._fold.frequency = .11
	ice._fold.fractal_octaves = 4
	ice._shard(Vector3.DOWN * .72, 1.0, height + .72, 12)
	var mesh := ice._mesh()
	mesh.surface_set_material(0, material)
	return mesh


static func ice_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/frostfall/ice.gdshader")
	mat.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	mat.set_shader_parameter("noise_map", preload("res://assets/shaders/daylight_noise.tres"))
	return mat


func _mesh() -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _points
	data[Mesh.ARRAY_NORMAL] = _normals
	data[Mesh.ARRAY_COLOR] = _light
	data[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


## Trace the waterline on the face, following the tunnel where it cuts
## through. Scan from the lip to avoid submerged folds behind the wall.
func _survey(land: RefCounted) -> void:
	for col in COLUMNS:
		var i := VAULT * COLUMNS + col
		var a := _points[i]
		var d: float = a.y - land.level(a.z)
		var step := COLUMNS if d < 0 else -COLUMNS
		while i + step >= 0 and i + step < _points.size():
			i += step
			var b := _points[i]
			var e: float = b.y - land.level(b.z)
			if d * e <= 0:
				a = a.lerp(b, d / (d - e) if d != e else 0.0)
				break
			a = b
			d = e
		land.ice_sheet.append(a)


func _sheet() -> void:
	for row in range(-VAULT, ROWS + 1):
		var v := maxf(0, float(row) / FACE)
		var back := maxf(0, row - FACE) * STEP
		var depth := maxf(0, -float(row) / VAULT)
		for col in COLUMNS:
			var x := 0.5 * col - 90
			var offset := x - PORTAL
			var u := minf(1, absf(offset) / 5.0)
			var arch := 1.35 + 5.9 * pow(1.0 - u * u, .44) - 9.0 * smoothstep(4.8, 5.9, absf(offset))
			arch += .44 * sin(depth * 38.0 + .32 * x) + .25 * sin(depth * 24.1)
			var z := LIP - minf(1, v) * 6.0 - back - depth * 19
			var flank := smoothstep(5, 26, absf(offset))
			z += (3.6 * sin(x * .17) + 6.0 * _fold.get_noise_2d(x * .35, 0.0)) * flank
			var split := _fault.get_noise_2d(x + 2.9 * v + 0.5 * sin(x), z * .53)
			var crack := 1.0 - smoothstep(-1, -.78, split)
			var y := lerpf(arch, 17.0 + 2.7 * sin(x * .16), minf(v, 1)) + back * .37
			var grain := _fold.get_noise_3d(x, y, z)
			var ridge := _fold.get_noise_2d(x, z * 1.4)
			y += (7.9 * ridge - 5.8 * crack) * smoothstep(.32, 1, v)
			z += (3.8 * grain - 3.7 * crack + 1.6 * ridge) * (0.3 + 0.7 * smoothstep(.0, .45, v))
			y += 1.10 * grain + .22 * sin(2.6 * x + z) - depth * depth * 11.5
			x += .31 * grain + 2.1 * depth + .78 * sin(12 * depth) + .33 * sin(.39 * y)
			var exposure := (1.0 - .91 * smoothstep(0, .74, depth)) * (1.0 - .66 * crack)
			_points.push_back(Vector3(x, y, z))
			_light.push_back(Color(exposure, smoothstep(-.1, 1.02, v), 1.0 - smoothstep(0,.72,depth)))
	_grid(0, COLUMNS, VAULT + ROWS)


func _shard(origin: Vector3, radius: float, h: float, steps: int) -> void:
	var start := _points.size()
	var sides := 31 if steps > 5 else 10
	var phase := _rng.randf_range(-PI, PI)
	var yaw := _rng.randf_range(-.7, .7)
	var lean := Vector3(.47 * sin(origin.x * .14) + .26 * yaw, 0, _rng.randf_range(-.36, .13))
	var taper := _rng.randf_range(.07, .49)
	var slope := Vector2.from_angle(phase) * _rng.randf_range(.18, .78)
	var slender := _rng.randf_range(.62, 1.23)
	var color := _rng.randf_range(.42, .97)
	for row in steps + 1:
		var v := float(row) / steps
		var center := origin + h * v * (Vector3.UP + lean)
		var cap := smoothstep(.77, 1, v)
		for j in sides + 1:
			var angle := -float(j % sides) * TAU / sides + phase
			var d := Vector2.from_angle(angle)
			d /= pow(pow(absf(d.x), 4) + pow(absf(d.y), 4), .25)
			var bevel := .89 + .17 * sin(7 * angle + phase) + .11 * sin(3 * angle)
			var flake := _fold.get_noise_3d(origin.x + d.x * 14, v * h, origin.z + d.y * 14)
			var r := radius * (bevel + .37 * flake) * (1 - v * taper) * (1.0 - .16 * cap)
			var p := Vector2(d.x, d.y * slender).rotated(yaw) * r
			var rise := minf(radius, h * .36) * (d.dot(slope) + .52 * flake) * v
			_points.push_back(center + Vector3(p.x, rise, p.y))
			var exposure := .33 + .45 * v + .61 * (bevel - .65) + .40 * flake
			_light.push_back(Color(clampf(exposure, .18, 1), color * v, 1))
	_grid(start, sides + 1, steps)
	var peak := _points.size()
	_points.push_back(origin + h * (Vector3.UP + lean) + Vector3.UP * radius * .22)
	_light.push_back(Color(1, 1, 1))
	_normals.push_back(Vector3.UP)
	for j in sides:
		var last := peak - sides - 1 + j
		_index.append_array(PackedInt32Array([last + 1, last, peak]))


func _grid(start: int, width: int, rows: int) -> void:
	for row in rows + 1:
		for col in width:
			var i := start + row * width + col
			var dx := _points[i + int(col < width - 1)] - _points[i - int(col > 0)]
			var dy := _points[i + width * int(row < rows)] - _points[i - width * int(row > 0)]
			_normals.push_back(dx.cross(dy).normalized())
			if col < width - 1 and row < rows:
				_index.append_array(PackedInt32Array([i, i + width, i + 1, i + 1, i + width, i + width + 1]))
