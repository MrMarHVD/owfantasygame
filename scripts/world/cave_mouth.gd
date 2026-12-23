class_name CaveMouth
extends RefCounted
## One continuous rock throat. The outer cap spans the terrain cut and
## shares its lip with the gallery. All coordinates are relative to the mouth.

const DROP := 10.0
const LENGTH := 24.0
const WIDTH := 2.5 # Half-width at the chamber join.
const HEIGHT := 3.8
const SIDES := 8
const SPAN := 10
const LAST := SIDES * 2 + SPAN

static var _stone: ShaderMaterial
static var _moss: ShaderMaterial
static var _plants := {}
var _rng := RandomNumberGenerator.new()
var _ground := WorldGen.HeightSampler.new()
var _origin: Vector3
var _shell := SurfaceTool.new()
var _cap := SurfaceTool.new()
var _descent := SurfaceTool.new()
var _beds := SurfaceTool.new()
var _scree := SurfaceTool.new()
var _ferns: Array[Transform3D] = []
var _tilt: float


static func build(parent: Node3D, site_seed: int, den: bool) -> void:
	var cave := CaveMouth.new()
	cave.generate(parent.global_position, site_seed)
	cave.install(parent, den)


static func _rock(exterior: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	if exterior:
		mat.shader = preload("res://assets/shaders/rock.gdshader")
		mat.set_shader_parameter("moss_amount", 0.74)
		mat.set_shader_parameter("tint", Color(0.95, 0.93, 0.86))
	else:
		mat.shader = preload("res://assets/shaders/cave_rock.gdshader")
	mat.set_shader_parameter("rock_albedo", preload("res://assets/textures/vegetation/mossy_rock_diff_2k.jpg"))
	mat.set_shader_parameter("rock_normal", preload("res://assets/textures/vegetation/mossy_rock_nor_gl_2k.jpg"))
	mat.set_shader_parameter("rock_roughness", preload("res://assets/textures/vegetation/mossy_rock_rough_2k.jpg"))
	return mat


## Each job has its own sampler, random stream and SurfaceTools. Leave
## material caches, mesh uploads and physics bodies on the main thread.
func generate(origin: Vector3, site_seed: int) -> void:
	_rng.seed = hash([site_seed, "throat"])
	_origin = origin
	_generate_throat()
	_generate_ramp(_descent)
	_finish(_descent)
	_finish(_scree)


## The Highroad stair shares the entrance but adds its own masonry and scree.
func _generate_throat() -> void:
	_tilt = _rng.randf_range(-0.24, 0.24)
	_beds.begin(Mesh.PRIMITIVE_TRIANGLES)
	_scree.begin(Mesh.PRIMITIVE_TRIANGLES)
	_scree.set_color(Color(0.85, 0, 0))
	_shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell.set_color(Color(0.88, 0, 0))
	var lip := _tunnel(_shell)
	_cap.begin(Mesh.PRIMITIVE_TRIANGLES)
	_outcrop(_cap, lip)
	_finish(_shell)
	_finish(_cap)
	_finish(_beds)


static func _finish(surface: SurfaceTool) -> void:
	surface.generate_normals()
	surface.index()


func _ramp(parent: Node3D) -> void:
	_attach(parent, "Descent", _descent, _stone, 1)


func install(parent: Node3D, den: bool) -> void:
	if not _stone:
		_stone = _rock(false)
		_moss = _rock(true)
		_plants = ForestFlora.new().build_clumps()
	_attach(parent, "Throat", _shell, _stone, 2)
	_attach(parent, "Outcrop", _cap, _moss, 2)
	_attach(parent, "Bedding", _beds, _moss, 2)
	_ramp(parent)
	_attach(parent, "Talus", _scree, _stone, 0)
	_plant(parent)
	if den:
		# Subsurface spill just inside the opening. The first torch is deep
		# underground, so the forest stays dark even at night.
		var glow := OmniLight3D.new()
		glow.name = "OreicGlow"
		glow.position = Vector3(0.64, 0.68, -1.85)
		glow.light_color = Color("7763ff")
		glow.light_energy = 1.45
		glow.omni_range = 5.8
		glow.distance_fade_enabled = true
		glow.distance_fade_begin = 45.0
		parent.add_child(glow)


static func _attach(parent: Node3D, label: String, surface: SurfaceTool, material: Material, layer: int) -> void:
	var mesh := surface.commit()
	mesh.surface_set_material(0, material)
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	parent.add_child(view)
	if layer == 0:
		view.visibility_range_end = 44.0
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	view.add_child(body)
	body.add_child(shape)
	if label in ["Descent", "Throat"]:
		preload("res://scripts/world/underground_blast.gd").install(view, [body])


static func _bridge(s: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array) -> void:
	for i in a.size() - 1:
		s.add_vertex(a[i])
		s.add_vertex(a[i + 1])
		s.add_vertex(b[i])
		s.add_vertex(b[i])
		s.add_vertex(a[i + 1])
		s.add_vertex(b[i + 1])


func _height(x: float, z: float) -> float:
	return _ground.get_height(_origin.x + x, _origin.z + z) - _origin.y


## Keep feet on a single plane. The apron meets original terrain outside
## the cut. Its lip finishes just below the soil to avoid a visible step.
func _generate_ramp(floor_mesh: SurfaceTool) -> void:
	floor_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	floor_mesh.set_color(Color(0.82, 0, 0))
	var prev := PackedVector3Array()
	for step in range(-int(LENGTH * 2), 7):
		var z := step * 0.5
		if z > 0 and step % 2:
			continue
		var row := PackedVector3Array()
		for i in range(-8, 9):
			var x := i * 0.5
			var y: float = minf(z, 0.0) * DROP / LENGTH
			if z == 2.0:
				y = _height(x, z) + 0.04
			elif z == 3.0:
				y = _height(x, z) - 0.14
			row.append(Vector3(x, y, z))
		if not prev.is_empty():
			_bridge(floor_mesh, prev, row)
		prev = row


## Offset the walls in broad folds, with harder broken seams on each fold.
## Collapse the displacement at the last ring to meet the chamber exactly.
func _tunnel(surface: SurfaceTool) -> PackedVector3Array:
	var prev := PackedVector3Array()
	var lip := PackedVector3Array()
	var phase := _rng.randf() * TAU
	for step in 41:
		var z := 0.09 if step == 0 else -LENGTH * step / 40.0
		var y := z * DROP / LENGTH
		var row := PackedVector3Array()
		var strength := smoothstep(0.0, 2.4, LENGTH + z)
		for i in LAST + 1:
			var j := mini(i, LAST - i)
			var side := -1.0 if i < LAST / 2 else 1.0
			var u := clampf((i - SIDES) / float(SPAN), 0.0, 1.0)
			var v := minf(1.0, float(j) / SIDES)
			var corner := smoothstep(0.65, 1.0, v) * smoothstep(0.23, 0.0, minf(u, 1.0 - u))
			var wave := sin(z * 0.83 + phase + i * 0.53)
			var relief := strength * (0.16 * wave + _rng.randf_range(-0.13, 0.13) - corner * 0.25)
			var x := lerpf(-WIDTH, WIDTH, u) + side * relief
			var h := lerpf(-0.3 * strength, HEIGHT, v) + v * relief
			# Erosion along the crown opens pockets where shorter straws survive.
			h += strength * sin(u * PI) * smoothstep(0.15, 1.0, wave) * 0.24
			row.append(Vector3(x, y + h, z))
		if step == 0:
			lip = row
		else:
			_bridge(surface, prev, row)
		prev = row
		if step < 39 and step % 2 == 0:
			for side: int in [-1, 1]:
				var size := _rng.randf_range(0.09, 0.35)
				var base := Vector3(side * (1.82 + size), y, z)
				_slab(_scree, base, Vector3(size, size * 0.83, size * 1.12))
				for chip in 2:
					var p := Vector3(side * _rng.randf_range(0.78, 2.0), y, z)
					_slab(_scree, p, Vector3(1, 0.51, 1.3) * _rng.randf_range(0.024, 0.10))
	_straws()
	return lip


## Thin calcite deposits in a few damp ceiling joints. Keep the central
## passage clear for the player camera and the hovering Aptyne.
func _straws() -> void:
	_scree.set_color(Color(0.84, 1, 0))
	for joint in 3:
		var depth := _rng.randf_range(3.2, 7.1) + 6.0 * joint
		var side := -1.0 if _rng.randf() > 0.5 else 1.0
		for i in _rng.randi_range(3, 7):
			var z := -depth + _rng.randf_range(-0.47, 0.47)
			var x := _rng.randf_range(0.68, 1.8) * side
			var p := Vector3(x, z * DROP / LENGTH, z)
			var radius := _rng.randf_range(0.048, 0.17)
			var tip := _rng.randf_range(3.39, 3.81)
			var prev := PackedVector3Array()
			for h: float in [tip, tip + 0.23, 4.26]:
				var ring := PackedVector3Array()
				for j in 6:
					var radial := Vector3.RIGHT.rotated(Vector3.UP, -TAU * j / 6)
					var length := radius * 1.3 * (h - tip) + 0.01
					ring.append(p + Vector3.UP * h + radial * length * _rng.randf_range(0.81, 1.2))
				ring.append(ring[0])
				if not prev.is_empty():
					_bridge(_scree, prev, ring)
				prev = ring
	_scree.set_color(Color(0.85, 0, 0))


## A broken bedding plane gives the cap and the detached blocks the same
## tilt. The back of the cap dips into the hill once the gallery is buried.
func _outcrop(surface: SurfaceTool, lip: PackedVector3Array) -> void:
	var prev := lip
	var phase := _rng.randf() * TAU
	var summit := _rng.randf_range(5.3, 6.2)
	for step in range(1, 25):
		var z := 1.5 - 0.794 * maxi(0, step - 2)
		var front := 0.43 if step == 1 else 1.0
		var end := smoothstep(13.5, 15.8, -z)
		var width := 6.7 + 0.44 * sin(z * 0.81 + phase)
		var row := PackedVector3Array()
		for i in LAST + 1:
			var j := mini(i, LAST - i)
			var u := clampf((i - SIDES) / float(SPAN), 0.0, 1.0)
			var v := minf(1.0, float(j) / SIDES)
			var ledge := _rng.randf_range(-0.27, 0.27)
			var x := (u * 2.0 - 1.0) * (width - 2.1 * pow(v, 2.8)) + ledge
			var depth := z + _rng.randf_range(-0.3, 0.3)
			var ground := _height(x, depth)
			var crown := summit + 0.36 * sin(phase + x * 0.68 - z * 0.39) + x * _tilt
			var h := maxf(4.65 + z * 0.29, crown - absf(u - 0.5) * 1.34 - smoothstep(4.0, 15.0, -z) * 4.0)
			h = lerpf(maxf(ground + 0.85, h), maxf(ground - 1.4, -2.4), end)
			var y := lerpf(minf(ground - 1.0, -0.85), h, v) + ledge
			var p := lip[i].lerp(Vector3(x, y, depth), front)
			row.append(p)
			if step < 19 and j in [2, 5, 8, 10, 13] and _rng.randf() < 0.58:
				var radius := _rng.randf_range(0.65, 1.4)
				if step == 1:
					radius = minf(radius, maxf(absf(p.x) - 2.12, p.y - 3.56) * 0.83)
				if radius > 0.16:
					_slab(_beds, p, radius * Vector3(1.0, _rng.randf_range(0.4, 0.91), 1.16))
			if step > 2 and step < 18 and j >= 8 and _rng.randf() < 0.16:
				_fern(p)
		_bridge(surface, row, prev)
		prev = row
	# Small fans of rubble, with ferns rooted in the sheltered pockets.
	for side: int in [-1, 1]:
		for i in 35:
			var x := side * _rng.randf_range(2.4, 6.9)
			var z := _rng.randf_range(1.72, 3.64)
			var p := Vector3(x, _height(x, z), z)
			var r := _rng.randf_range(0.07, 0.43)
			_slab(_scree, p, Vector3(r, r * 0.72, r))
			if i % 2 == 0:
				_fern(p)


## Chipped cap and a slanted fracture. The long axes follow the joint
## direction even where the broken blocks have subsided into the scree.
func _slab(surface: SurfaceTool, p: Vector3, radii: Vector3) -> void:
	var detail := radii.x > 0.48
	var count := 8 if detail else 5
	var phase := _rng.randf_range(-0.22, 0.22)
	var rim := PackedVector3Array()
	for i in count:
		var a := TAU * i / count + phase
		var offset := Vector3(cos(a), 0.0, sin(a)) * radii * _rng.randf_range(0.8, 1.14)
		offset.y = offset.x * _tilt + _rng.randf_range(-0.14, 0.14) * radii.y
		rim.append(offset)
	var prev := PackedVector3Array()
	surface.set_smooth_group(-1)
	const BROKEN := [Vector2(0.69, -0.88), Vector2(1, -0.12), Vector2(0.93, 0.57), Vector2(0.71, 0.86)]
	const CHIP := [Vector2(1, -0.63), Vector2(0.73, 0.84)]
	for band: Vector2 in (BROKEN if detail else CHIP):
		var ring := PackedVector3Array()
		for point in rim:
			ring.append(p + point * band.x + Vector3.UP * band.y * radii.y)
		ring.append(ring[0])
		if not prev.is_empty():
			_bridge(surface, prev, ring)
		if band.y < -0.5 or band.y > 0.8:
			for i in count:
				surface.add_vertex(ring[i if band.y > 0.0 else i + 1])
				surface.add_vertex(ring[i + 1 if band.y > 0.0 else i])
				surface.add_vertex(p + Vector3.UP * radii.y * signf(band.y))
		prev = ring


func _fern(p: Vector3) -> void:
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.56, 1.16))
	_ferns.append(Transform3D(basis, p))


func _plant(parent: Node3D) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _plants.fern
	batch.instance_count = _ferns.size()
	for i in _ferns.size():
		batch.set_instance_transform(i, _ferns[i])
	var view := MultiMeshInstance3D.new()
	view.name = "Brake"
	view.multimesh = batch
	view.visibility_range_end = ForestFlora.DISTANCES.fern
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
