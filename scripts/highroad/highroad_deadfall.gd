extends RefCounted
## Broken, partly buried boughs. Sample several points across each fall so
## a trunk can bridge a shallow hollow without hanging off a rock shelf.

const SINK_RANGE := Vector2(44, 62)
const WOOD := preload("res://assets/shaders/highroad_deadfall.gdshader")
const Surface := TreeGenerator.SurfaceArrays
var _rng := RandomNumberGenerator.new()
var _wood: Surface
var _feet: PackedVector4Array
var _exclusion: RefCounted


func build(host: Node3D, feet: PackedVector4Array, exclusion: RefCounted = null) -> void:
	_exclusion = exclusion
	_feet = feet
	var material := ShaderMaterial.new()
	material.shader = WOOD
	material.set_shader_parameter("sink_range", SINK_RANGE)
	material.set_shader_parameter("bark", preload("res://assets/textures/vegetation/Bark007_1K-JPG_Color.jpg"))
	material.set_shader_parameter("relief", preload("res://assets/textures/vegetation/Bark007_1K-JPG_NormalGL.jpg"))
	material.set_shader_parameter("moss", preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg"))
	for z in range(91, 300, 23):
		_rng.seed = HighroadPlan.SEED + 341 * z
		_wood = Surface.new()
		for i in 4:
			var side := -1.0 if _rng.randf() < .5 else 1.0
			var station := z + i * 5.75 + _rng.randf_range(.5, 5.)
			for attempt in 5:
				var x := HighroadPlan.road_x(station) + side * _rng.randf_range(5.18, 9.2)
				if _fall(x, station):
					break
		if _wood.vertices.is_empty():
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _wood.to_mesh_arrays())
		mesh.surface_set_material(0, material)
		var branch := MeshInstance3D.new()
		branch.name = "Deadfall%d" % z
		branch.mesh = mesh
		branch.visibility_range_end = SINK_RANGE.y + mesh.get_aabb().size.length() * .5
		host.add_child(branch)
	_exclusion = null


func _fall(x: float, z: float) -> bool:
	if HighroadPlan.canopy(x, z) < .16:
		return false
	var radius := _rng.randf_range(.06, .21)
	var half := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(.65, 1.74)
	var center := Vector3(x, 0, z)
	for foot in _feet:
		if absf(foot.z - z) < 3.0:
			var gap := Vector2(x - foot.x, z - foot.z).length()
			if gap < foot.w + half.length() + .16:
				return false
	var a := center - half
	var b := center + half
	a.y = HighroadTerrain.visual_height(a.x, a.z) + radius * .66
	b.y = HighroadTerrain.visual_height(b.x, b.z) + radius * .41
	if absf(a.y - b.y) > .65 * half.length():
		return false
	for i in 7:
		var p := a.lerp(b, i / 6.0)
		var height := p.y - HighroadTerrain.visual_height(p.x, p.z)
		if absf(p.x - HighroadPlan.road_x(p.z)) < 4.78:
			return false
		if _exclusion and _exclusion.blocked(p, radius):
			return false
		if not _exclusion and HighroadRocks.occupied(p.x, p.z):
			return false
		if height < -.2 * radius or height > radius + .06:
			return false
	if _exclusion:
		# Reserve the fallen trunk for later passes of ground cover.
		var contacts := PackedVector4Array()
		var steps := ceili(a.distance_to(b) / radius)
		for i in steps + 1:
			var point := a.lerp(b, float(i) / steps)
			contacts.append(Vector4(point.x, point.y, point.z, radius))
		_exclusion.add_roots(contacts)
	var wet := HighroadPlan.moisture(x, z)
	var axis := a.direction_to(b)
	var flank := axis.cross(Vector3.UP).normalized()
	_bough(a, b, radius, radius * .54, wet, 16)
	for i in 5:
		var start := a.lerp(b, _rng.randf_range(.19, .94))
		var direction := flank.rotated(axis, _rng.randf_range(.25, PI - .25))
		var tip := start + (direction + axis * .62) * radius * _rng.randf_range(1.4, 3.3)
		_bough(start, tip, radius * .28, radius * .12, wet, 7)
		if i % 2:
			_bough(start.lerp(tip, .66), tip + axis * radius, radius * .1, .006, wet, 5)
	if wet > .44 and radius > .10:
		if flank.x * (x - HighroadPlan.road_x(z)) > 0:
			flank = -flank
		for i in _rng.randi_range(3, 7):
			var t := _rng.randf_range(.18, .69)
			var pos := a.lerp(b, t) + (flank * (.73 - .42 * t) + Vector3.UP * _rng.randf_range(.04, .63)) * radius
			_bracket(pos, flank, radius * _rng.randf_range(.38, .71))
	return true


func _bough(a: Vector3, b: Vector3, thick: float, thin: float, wet: float, sides: int) -> void:
	var axis := a.direction_to(b)
	var flank := axis.cross(Vector3.UP).normalized()
	var steps := 6 if sides > 8 else 2
	var stride := sides + 1
	var start := _wood.vertices.size()
	var phase := _rng.randf() * TAU
	for row in steps + 1:
		var t := float(row) / steps
		var center := a.lerp(b, t) + flank * sin(t * PI) * thick * .32
		for j in stride:
			var angle := (j % sides) * TAU / sides
			var n := flank.rotated(axis, angle)
			var r := lerpf(thick, thin, t) * (1.0 + .10 * sin(5.0 * angle + t + phase))
			var point := center + n * r
			if row == 0 or row == steps:
				point += axis * r * (.18 * sin(angle * 7.0 + phase) + .35 * sin(angle * 4.0))
			var uv := Vector2(float(j) / sides * thick * TAU, t * a.distance_to(b))
			var ao := clampf(.66 + n.y * .4, .18, 1.)
			var k := _wood.add_vertex(point, n, axis.cross(n), uv, Vector2(0, wet), Color(ao, ao, ao))
			if row and j:
				_wood.indices.append_array([k-stride-1, k-1, k, k-stride-1, k, k-stride])
	# Duplicate the splintered edges so exposed end grain has a flat normal.
	for row in [0, steps]:
		var normal := axis if row else -axis
		var core := a if not row else b
		var grain := Vector2(1, wet)
		var hub := _wood.add_vertex(core, normal, flank, Vector2.ZERO, grain, Color(.36, .24, .14))
		for j in stride:
			var p := _wood.vertices[start + row * stride + j]
			var uv := Vector2.RIGHT.rotated(TAU * j / sides)
			var k := _wood.add_vertex(p, normal, flank, uv, grain, Color(.22, .105, .048))
			if j:
				_wood.indices.append_array([hub, k, k-1] if row else [hub, k-1, k])


## Thin overlapping turkey-tail shelves with a dark heart and pale rim.
func _bracket(origin: Vector3, forward: Vector3, size: float) -> void:
	const TONES := [Color(.09,.029,.014), Color(.30,.12,.037), Color(.17,.051,.021), Color(.73,.49,.23)]
	for row in 4:
		var radius: float = [.08, .68, .88, 1.0][row]
		for j in 12:
			var angle := lerpf(-1.45, 1.45, j / 11.0)
			var axis := forward.rotated(Vector3.UP, angle)
			var point := axis * radius * (1.0 + .07 * sin(angle * 8.0))
			point.y = sin(radius * PI) * .12 + .04 * cos(angle * 6.)
			var k := _wood.add_vertex(origin + point * size, Vector3.UP, forward,
					Vector2(radius, angle), Vector2(2,0), TONES[row])
			if row and j:
				_wood.indices.append_array([k-13, k-1, k, k-13, k, k-12])
