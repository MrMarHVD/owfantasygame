class_name GrassMeshBuilder
extends RefCounted
## Builds grass patch meshes: many thin, curved blades spread over a small
## disc, plus a few taller seed-head stalks and low broadleaf weed leaves. The
## shader decides per instance whether stalks and weeds are shown, so one mesh
## covers plain meadow, seeding grass and weedy patches.
##
## Vertex data read by `assets/shaders/grass.gdshader`:
##   UV.y     0 at the blade root, 1 at the tip (wind, shading)
##   UV.x     0 / 1 across the blade
##   UV2.x    signed half-width at this vertex (shader widens blades with distance)
##   TANGENT  blade side direction (the widening axis)
##   COLOR.r  per-blade random value
##   COLOR.g  blade type: TYPE_GRASS, TYPE_STALK or TYPE_WEED
##   COLOR.b  blade root distance from the patch centre (0..1)

const TYPE_GRASS := 0.0
const TYPE_STALK := 0.5
const TYPE_WEED := 1.0


## Blade counts and sizes for one patch mesh.
class PatchSettings:
	var grass_blades := 32
	var grass_segments := 3
	var stalks := 2
	var stalk_segments := 5
	var weed_leaves := 4
	var patch_radius := 0.28
	## Full blade width at the root, in metres.
	var blade_width := Vector2(0.008, 0.016)
	var blade_height := Vector2(0.16, 0.48)
	var stalk_height := Vector2(0.5, 0.78)
	var seed_value := 1


class _Arrays:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func add(position: Vector3, normal: Vector3, side: Vector3, uv: Vector2, half_width: float, color: Color) -> void:
		vertices.append(position)
		normals.append(normal)
		tangents.append_array([side.x, side.y, side.z, 1.0])
		uvs.append(uv)
		uv2s.append(Vector2(half_width, 0.0))
		colors.append(color)


static func build_patch(settings: PatchSettings) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = settings.seed_value
	var arrays := _Arrays.new()

	for blade in settings.grass_blades:
		var root := _random_root(rng, settings.patch_radius)
		var height := lerpf(settings.blade_height.x, settings.blade_height.y, pow(rng.randf(), 0.8))
		# Blades near the patch centre are a little taller (natural tuft shape).
		height *= lerpf(1.1, 0.8, root.length() / settings.patch_radius)
		var width := rng.randf_range(settings.blade_width.x, settings.blade_width.y)
		var lean := rng.randf_range(0.08, 0.55)
		var profile := func(t: float) -> float: return 1.0 - pow(t, 1.6) * 0.92
		# Short blades need less curvature detail: one segment fewer.
		var segments := settings.grass_segments
		if height < settings.blade_height.y * 0.55:
			segments = maxi(2, segments - 1)
		_add_blade(arrays, rng, root, height, width, lean, segments, TYPE_GRASS, settings.patch_radius, profile)

	for stalk in settings.stalks:
		var root := _random_root(rng, settings.patch_radius * 0.8)
		var height := rng.randf_range(settings.stalk_height.x, settings.stalk_height.y)
		# Thin stem with a narrow seed head over the top fifth.
		var profile := func(t: float) -> float:
			if t < 0.78:
				return 0.35
			return 0.35 + 1.4 * sin(PI * (t - 0.78) / 0.22)
		_add_blade(arrays, rng, root, height, 0.012, rng.randf_range(0.05, 0.2), settings.stalk_segments, TYPE_STALK, settings.patch_radius, profile)

	# Weed rosette: wide, short, almost horizontal oval leaves around one point.
	var weed_center := _random_root(rng, settings.patch_radius * 0.6)
	var weed_angle := rng.randf() * TAU
	for leaf in settings.weed_leaves:
		weed_angle += TAU / settings.weed_leaves + rng.randf_range(-0.4, 0.4)
		var direction := Vector3(cos(weed_angle), 0.0, sin(weed_angle))
		var profile := func(t: float) -> float: return 0.25 + 0.75 * sin(PI * minf(t * 0.9 + 0.1, 1.0))
		_add_leaf(arrays, rng, weed_center, direction, rng.randf_range(0.07, 0.12), rng.randf_range(0.035, 0.05), settings.patch_radius, profile)

	var mesh_arrays := []
	mesh_arrays.resize(Mesh.ARRAY_MAX)
	mesh_arrays[Mesh.ARRAY_VERTEX] = arrays.vertices
	mesh_arrays[Mesh.ARRAY_NORMAL] = arrays.normals
	mesh_arrays[Mesh.ARRAY_TANGENT] = arrays.tangents
	mesh_arrays[Mesh.ARRAY_TEX_UV] = arrays.uvs
	mesh_arrays[Mesh.ARRAY_TEX_UV2] = arrays.uv2s
	mesh_arrays[Mesh.ARRAY_COLOR] = arrays.colors
	mesh_arrays[Mesh.ARRAY_INDEX] = arrays.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays)
	return mesh


static func _random_root(rng: RandomNumberGenerator, radius: float) -> Vector3:
	var angle := rng.randf() * TAU
	var distance := sqrt(rng.randf()) * radius
	return Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)


## One upright blade along a quadratic lean curve. `width_profile(t)` scales
## the root width along the blade; the last level is a single tip vertex.
static func _add_blade(arrays: _Arrays, rng: RandomNumberGenerator, root: Vector3, height: float, width: float,
		lean: float, segments: int, type: float, patch_radius: float, width_profile: Callable) -> void:
	# Lean mostly outward from the patch centre, with random spread.
	var outward := Vector3(root.x, 0.0, root.z)
	var lean_direction := Vector3(cos(rng.randf() * TAU), 0.0, sin(rng.randf() * TAU))
	if outward.length() > 0.01:
		lean_direction = outward.normalized().rotated(Vector3.UP, rng.randf_range(-0.9, 0.9))
	# Blade faces roughly across its lean (as real blades fold), with jitter.
	var side := lean_direction.cross(Vector3.UP).normalized().rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
	var lean_amount := lean * height
	var color := Color(rng.randf(), type, root.length() / patch_radius, 1.0)
	var first := arrays.vertices.size()
	for level in segments + 1:
		var t := float(level) / segments
		var center := root + Vector3.UP * (t * height) + lean_direction * (lean_amount * t * t)
		var tangent := (Vector3.UP * height + lean_direction * (2.0 * lean_amount * t)).normalized()
		var face_normal := side.cross(tangent).normalized()
		if face_normal.dot(lean_direction) < 0.0:
			face_normal = -face_normal
		if level == segments:
			arrays.add(center, face_normal, side, Vector2(0.5, t), 0.0, color)
			continue
		var half_width := width * 0.5 * float(width_profile.call(t))
		# Rounded normals: edges tilt outward so a flat blade shades like a
		# shallow cylinder (soft terminator instead of a hard flat facet).
		arrays.add(center - side * half_width, (face_normal - side * 0.6).normalized(), side, Vector2(0.0, t), -half_width, color)
		arrays.add(center + side * half_width, (face_normal + side * 0.6).normalized(), side, Vector2(1.0, t), half_width, color)
	_strip_indices(arrays, first, segments)


## One low broad leaf lying almost flat, rising slightly then drooping.
static func _add_leaf(arrays: _Arrays, rng: RandomNumberGenerator, root: Vector3, direction: Vector3, length: float,
		width: float, patch_radius: float, width_profile: Callable) -> void:
	var side := direction.cross(Vector3.UP).normalized()
	var color := Color(rng.randf(), TYPE_WEED, root.length() / patch_radius, 1.0)
	var segments := 3
	var rise := rng.randf_range(0.02, 0.05)
	var first := arrays.vertices.size()
	for level in segments + 1:
		var t := float(level) / segments
		var center := root + direction * (length * t) + Vector3.UP * (rise * sin(PI * t * 0.8) + 0.005)
		var normal := (Vector3.UP + direction * (0.4 - 0.8 * t)).normalized()
		if level == segments:
			arrays.add(center, normal, side, Vector2(0.5, t), 0.0, color)
			continue
		var half_width := width * 0.5 * float(width_profile.call(t))
		arrays.add(center - side * half_width, (normal - side * 0.3).normalized(), side, Vector2(0.0, t), -half_width, color)
		arrays.add(center + side * half_width, (normal + side * 0.3).normalized(), side, Vector2(1.0, t), half_width, color)
	_strip_indices(arrays, first, segments)


static func _strip_indices(arrays: _Arrays, first: int, segments: int) -> void:
	for level in segments - 1:
		var bottom_left := first + level * 2
		arrays.indices.append_array([bottom_left, bottom_left + 2, bottom_left + 1, bottom_left + 1, bottom_left + 2, bottom_left + 3])
	var last_left := first + (segments - 1) * 2
	arrays.indices.append_array([last_left, last_left + 2, last_left + 1])
