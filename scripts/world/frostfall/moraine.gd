extends RefCounted
## Sorted glacial debris. Large erratics shed fans of thin, dark splinters.
## Broken ice stays near the advancing snout, where the talus is youngest.

const Alpine := preload("res://scripts/world/alpine/stone.gd")
const GROUND := preload("res://assets/shaders/terrain_material.tres")
const FRACTURE := preload("res://assets/textures/highroad/fracture.png")
enum Kind { BOULDER, GRAVEL, ICE }

var _rng := RandomNumberGenerator.new()
var _land: RefCounted
var _placements := {}
var _body := preload("res://scripts/world/study_rubble.gd").new()


func build(root: Node3D, land: RefCounted) -> void:
	_land = land
	_rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 48239)
	_body.name = "Moraine"
	_body.collision_layer = 2
	root.add_child(_body)
	_place(Vector2(2.59, 41), .78, 1.06, -.45, false)
	_place(Vector2(2.29, 40.28), .49, .51, -.36, false)
	_place(Vector2(2.67, 41.66), .41, .36, .38, false)
	_fan(Vector2(2.59, 41), .76, false, 1)
	for i in 240:
		var p := Vector2(_rng.randf_range(-62, 62), _rng.randf_range(-27, 63))
		if p.distance_to(Vector2(0, 45)) < 7:
			continue
		# The two lateral moraines retain more of the large angular blocks.
		var side := smoothstep(10, 49, absf(p.x))
		var r := .21 + pow(_rng.randf(), 2) * (.97 + side * 2.6)
		_fan(p, r, false)
	for i in 52:
		var p := Vector2(_rng.randf_range(-39, 39), -19 + 24 * pow(_rng.randf(), 1.5))
		_fan(p, _rng.randf_range(.31, 1.38) * smoothstep(8, -21, p.y), true)
	# Thin trails of gravel between the larger deposits.
	for i in 580:
		var p := Vector2(_rng.randf_range(-55, 55), _rng.randf_range(-27, 63))
		for j in 9:
			var q := p + Vector2(_rng.randfn(0, .48), _rng.randfn(0, 1.3))
			var r := _rng.randf_range(.04, .16)
			_place(q, r, r * _rng.randf_range(.39, .92), TAU * _rng.randf(), false)
	# A low tread is scoured along the spine. Gravel collects on both
	# shoulders and in short bars parallel to the meltwater.
	for i in 1270:
		var z := _rng.randf_range(-26, 62)
		var bank := -1 if _rng.randf() < .5 else 1
		var x := bank * (1.48 + .32 * sin(z * .52) + _rng.randfn(0, .7))
		for j in 9:
			var q := Vector2(x + _rng.randfn(0, .28), z + _rng.randfn(0, .68))
			var r := _rng.randf_range(.032, .15) * smoothstep(.12, .85, absf(q.x))
			_place(q, r, r * _rng.randf_range(.32, .82), TAU * _rng.randf(), false)
	_emit()


func _fan(p: Vector2, size: float, ice: bool, start: int = 0) -> void:
	var angle := TAU * _rng.randf()
	var axis := Vector2.RIGHT.rotated(angle)
	for i in range(start, 9 if ice else 18):
		var r := size * _rng.randf_range(.72, 1.12) / (1 + .72 * i)
		var q := p + axis.rotated(_rng.randfn(0, 1.3)) * minf(i, 3) * size * _rng.randf_range(.53, 1.46)
		var h := r * (_rng.randf_range(.74, 1.94) if ice else _rng.randf_range(.39, 1.38))
		_place(q, r, h, -angle + _rng.randfn(0, .38), ice)


func _place(p: Vector2, r: float, h: float, angle: float, ice: bool) -> void:
	if absf(p.x) > 64 or p.y < -29 or p.y > 64 or r < .032:
		return
	if r > .15 and (absf(p.x) < 1.6 + r * 1.22 or p.distance_to(Vector2(2.2, 43.1)) < .82 + r):
		return
	if _land.channel(p.x, p.y) < .08 + r * .71:
		return
	var kind := Kind.ICE if ice else (Kind.BOULDER if r > .31 else Kind.GRAVEL)
	if kind == Kind.BOULDER and r >= .45:
		_land.erratics.append(Vector3(p.x, p.y, r))
	var at := Vector3(p.x, _land.height(p.x, p.y) - .05 * h, p.y)
	var basis := Basis(Vector3.UP, angle).scaled_local(Vector3(r, h, r * _rng.randf_range(.48, .97)))
	var variant := _rng.randi_range(0, 4)
	if kind != Kind.GRAVEL and r >= .65:
		variant += 5
	var key := kind * 10 + variant
	_placements.get_or_add(key, []).append(Transform3D(basis, at))


## Slice oblique planes through the silhouette, then recess a split partway
## up the face. The same cut continues through the bevel at the crown.
func _shape(kind: Kind, detailed: bool, material: ShaderMaterial) -> ArrayMesh:
	var sides := 26 if detailed else (6 if kind == Kind.GRAVEL else 12)
	var shell := Alpine.Shell.new(sides)
	var profile := [Vector2(.69, -.66), Vector2(1, .07), Vector2(.68, .74)]
	if detailed:
		profile = [Vector2(.67, -.85), Vector2(.98, -.17), Vector2(1, .14),
				Vector2(.94, .36), Vector2(.81, .41), Vector2(.96, .46),
				Vector2(.91, .72), Vector2(.86, .84), Vector2(.67, .91), Vector2(.39, .94)]
	elif kind != Kind.GRAVEL:
		profile = [Vector2(.67, -.85), Vector2(1, .06), Vector2(.87, .36),
				Vector2(.96, .46), Vector2(.87, .79), Vector2(.52, .94)]
	var planes: Array[Vector2] = []
	for i in 6:
		planes.append(Vector2.RIGHT.rotated(TAU * i / 6 + _rng.randf_range(-.27, .27))
				* _rng.randf_range(.93, 1.47))
	var tilt := _rng.randf_range(.18, .56)
	var tint := _rng.randf_range(.12, .69)
	for row: Vector2 in profile:
		for j in sides:
			var ray := Vector2.RIGHT.rotated(TAU * j / sides)
			var cut := .92
			for plane in planes:
				cut = maxf(cut, plane.dot(ray))
			var radius := row.x / cut + _rng.randf_range(-.046, .046)
			var v := ray * radius
			var y := row.y + tilt * v.x - .18 * v.y + _rng.randf_range(-.04, .04)
			var shade := .58 + .42 * smoothstep(-.1, .76, row.y)
			if is_equal_approx(row.y, .41):
				shade *= .57
			shell.add(Vector3(v.x + row.y * .14, y, v.y), Color(shade, tint, 1 if kind == Kind.ICE else smoothstep(0, .85, y)))
	return shell.finish(material)


func _emit() -> void:
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://assets/shaders/highroad_rocks.gdshader")
	stone.set_shader_parameter("stone", GROUND.get_shader_parameter("rock_albedo"))
	stone.set_shader_parameter("relief", GROUND.get_shader_parameter("rock_normal"))
	stone.set_shader_parameter("rough", GROUND.get_shader_parameter("rock_roughness"))
	var ice := ShaderMaterial.new()
	ice.shader = preload("res://assets/frostfall/ice.gdshader")
	ice.set_shader_parameter("noise_map", preload("res://assets/shaders/daylight_noise.tres"))
	ice.set_shader_parameter("fracture", FRACTURE)
	stone.set_shader_parameter("fracture", FRACTURE)
	stone.set_shader_parameter("macro_noise", GROUND.get_shader_parameter("macro_noise"))
	for key: int in _placements:
		var kind := floori(float(key) / 10)
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _shape(kind, key % 10 >= 5, ice if kind == Kind.ICE else stone)
		var sites: Array = _placements[key]
		batch.instance_count = sites.size()
		var vertices: PackedVector3Array = batch.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in sites.size():
			var t: Transform3D = sites[i]
			batch.set_instance_transform(i, t)
			if t.basis.y.length() > .37:
				var hull := ConvexPolygonShape3D.new()
				hull.points = Transform3D(t.basis, Vector3.ZERO) * vertices
				var solid := CollisionShape3D.new()
				solid.shape = hull
				solid.position = t.origin
				_body.add_rock(solid)
		var view := MultiMeshInstance3D.new()
		view.name = ["Erratics", "Shale", "CalvedIce"][kind] + str(key % 10)
		view.multimesh = batch
		if kind == Kind.GRAVEL:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(view)
	_placements.clear()
