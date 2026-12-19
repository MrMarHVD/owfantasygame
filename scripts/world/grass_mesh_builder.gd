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
##   UV2.y    stiffness of short meadow blades in gusts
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

	func add(position: Vector3, normal: Vector3, side: Vector3, uv: Vector2, half_width: float,
			color: Color, stiffness := 0.0) -> void:
		vertices.append(position)
		normals.append(normal)
		tangents.append_array([side.x, side.y, side.z, 1.0])
		uvs.append(uv)
		uv2s.append(Vector2(half_width, stiffness))
		colors.append(color)


## Open ground has compact fine fescue, drooping bentgrass and taller
## wild oats. Each profile grows from several crowns, with younger upright
## leaves sheltered in the middle. Detail 0/1 share the exact same tips.
static func meadow_patch(kind: String, detail := 0, automatic_lod := true) -> ArrayMesh:
	var arrays := _Arrays.new()
	_meadow_geometry(arrays, kind, detail)
	var lods := {}
	# Static Highroad batches use screen size. GrassField streams the
	# three meshes explicitly so tiles can also thin by instance rank.
	if detail == 0 and automatic_lod:
		var close := arrays.indices
		for level in [1, 2]:
			arrays.indices = PackedInt32Array()
			_meadow_geometry(arrays, kind, level)
			lods[.010 if level == 1 else .028] = arrays.indices
		arrays.indices = close
	return _mesh(arrays, lods)


static func _meadow_geometry(arrays: _Arrays, kind: String, detail: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var blades := 26
	var length := Vector2(.21, .43)
	var width := Vector2(.010, .016)
	var curl := Vector2(.58, 1.97)
	var radius := .103
	match kind:
		"fescue":
			blades = 36
			length = Vector2(.13, .32)
			width = Vector2(.005, .009)
			curl = Vector2(.24, 1.16)
			radius = .073
		"oat":
			blades = 22
			length = Vector2(.23, .5)
			width = Vector2(.009, .016)
			curl = Vector2(.41, 1.44)
		"bent":
			pass
		_:
			push_error("Unknown meadow grass " + kind)
			return

	# Straightened LODs lose more leaf area when the profile curls.
	var middle_width := 1.43 if kind == "bent" else (1.38 if kind == "oat" else 1.33)
	var far_count := 7 if kind == "oat" else 9
	var crowns := [Vector3.ZERO, Vector3.RIGHT * radius, Vector3(-.6, 0, .62) * radius]
	for blade in blades:
		var age := sqrt(rng.randf())
		var direction := Vector3.RIGHT.rotated(Vector3.UP, blade * 2.4 + rng.randf_range(-.32, .32))
		var root: Vector3 = crowns[blade % crowns.size()] + direction * (.037 * age)
		var size := rng.randf_range(length.x, length.y) * (1.12 - .33 * age)
		var breadth := rng.randf_range(width.x, width.y)
		var arc := lerpf(curl.x, curl.y, age) * rng.randf_range(.8, 1.11)
		var pigment := Color(rng.randf(), TYPE_GRASS, age, 1.0)
		var sections := 3 if kind == "fescue" else 4
		if detail == 1:
			sections = 1
			breadth *= middle_width
		elif detail == 2:
			if blade >= far_count:
				break
			sections = 1
			breadth *= 1.38 * blades / far_count
		_arc_blade(arrays, root, direction, size, breadth, arc, pigment, sections)

	if kind == "oat":
		for i in 2:
			if detail == 2 and i == 1:
				break
			_oat_stem(arrays, crowns[i], .66 - .12 * i, i * 2.07, detail)
	elif detail != 2:
		for i in 3:
			var direction := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
			var profile := func(t: float) -> float: return .12 + .88 * sin(PI * t * .87)
			_add_leaf(arrays, rng, crowns[1], direction, .095, .028, radius, profile)


## Circular arcs hold their length even where the old outer leaves turn
## downwards. Rotate the blade around its tangent as the leaf unfurls.
static func _arc_blade(arrays: _Arrays, root: Vector3, direction: Vector3, length: float,
		width: float, arc: float, pigment: Color, sections: int) -> void:
	var first := arrays.vertices.size()
	var side := direction.cross(Vector3.UP)
	var stiffness := .68 - .52 * smoothstep(.12, .43, length)
	for i in sections + 1:
		var t := float(i) / sections
		var angle := t * arc
		var center := root + (direction * (1.0 - cos(angle)) + Vector3.UP * sin(angle)) * (length / arc)
		var tangent := direction * sin(angle) + Vector3.UP * cos(angle)
		var across := side.rotated(tangent, (pigment.r - .5) * (1.86 * t - .38))
		var normal := across.cross(tangent)
		if i == sections:
			arrays.add(center, normal, across, Vector2(.5, t), 0.0, pigment, stiffness)
			continue
		var half_width := width * .5 * (1.0 - t * t)
		for s: float in [-1.0, 1.0]:
			var n := (normal + across * s * .54).normalized()
			arrays.add(center + across * s * half_width, n, across, Vector2(.5 + .5 * s, t), s * half_width, pigment, stiffness)
	_strip_indices(arrays, first, sections)


## The loose oat panicle carries alternating pendant spikelets. Attach
## them at the stem's existing wind samples to keep the joints together.
static func _oat_stem(arrays: _Arrays, root: Vector3, height: float, angle: float, detail: int) -> void:
	var first := arrays.vertices.size()
	var direction := Vector3.RIGHT.rotated(Vector3.UP, angle)
	var side := direction.cross(Vector3.UP)
	var color := Color(.44 + .18 * angle, TYPE_STALK, .68, 1.0)
	var nodes := [0.0, .4, .74, .83, .91, 1.0] if detail == 0 else [0.0, .74, .88, 1.0]
	if detail == 2:
		nodes = [0.0, .87, 1.0]
	for t: float in nodes:
		var point := root + Vector3.UP * t * height + direction * (.115 * t * t)
		if t == 1.0:
			arrays.add(point, direction, side, Vector2(.5, t), 0.0, color)
			continue
		var half_width := .0019 if t < .8 else (.003 if detail == 0 else .009)
		arrays.add(point - side * half_width, direction, side, Vector2(0, t), -half_width, color)
		arrays.add(point + side * half_width, direction, side, Vector2(1, t), half_width, color)
	_strip_indices(arrays, first, nodes.size() - 1)
	if detail > 0:
		return
	for i in 6:
		var joint := first + 4 + (i / 2) * 2
		var point := (arrays.vertices[joint] + arrays.vertices[joint + 1]) * .5
		var branch := direction.rotated(Vector3.UP, 2.4 * i)
		var across := branch.cross(Vector3.UP)
		var end := point + branch * (.045 - .004 * i)
		var uv := arrays.uvs[joint].y
		var start := arrays.vertices.size()
		arrays.add(point, branch, across, Vector2(.5, uv), 0, color)
		for s: float in [-1.0, 1.0]:
			arrays.add(end + across * s * .004, branch, across, Vector2(.5 + .5 * s, uv + .025), s * .004, color)
		arrays.add(end + branch * .008 + Vector3.DOWN * .035, branch, across, Vector2(.5, uv + .04), 0, color)
		arrays.indices.append_array([start, start + 1, start + 2, start + 1, start + 3, start + 2])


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
		var profile := func(t: float) -> float: return 1.0 - pow(t, 1.425) * 0.92
		# Short blades need less curvature detail: one segment fewer.
		var segments := settings.grass_segments
		if segments > 2 and height < settings.blade_height.y * 0.55:
			segments -= 1
		_add_blade(arrays, rng, root, height, width, lean, segments, TYPE_GRASS, settings.patch_radius, profile)

	for stalk in settings.stalks:
		var root := _random_root(rng, settings.patch_radius * 0.8)
		var height := rng.randf_range(settings.stalk_height.x, settings.stalk_height.y)
		# Reserve the penultimate ring for the head even on a coarse stalk.
		var profile := func(t: float) -> float: return 1.2 if t > 0.80 else 0.32
		_add_blade(arrays, rng, root, height, 0.012, rng.randf_range(0.05, 0.2), settings.stalk_segments, TYPE_STALK, settings.patch_radius, profile)

	# Weed rosette: wide, short, almost horizontal oval leaves around one point.
	var weed_center := _random_root(rng, settings.patch_radius * 0.6)
	var weed_angle := rng.randf() * TAU
	for leaf in settings.weed_leaves:
		weed_angle += TAU / settings.weed_leaves + rng.randf_range(-0.4, 0.4)
		var direction := Vector3(cos(weed_angle), 0.0, sin(weed_angle))
		var profile := func(t: float) -> float: return 0.1 + 0.89 * sin(PI * t * 0.84)
		_add_leaf(arrays, rng, weed_center, direction, rng.randf_range(0.07, 0.12), rng.randf_range(0.035, 0.05), settings.patch_radius, profile)

	return _mesh(arrays)


static func _mesh(arrays: _Arrays, lods := {}) -> ArrayMesh:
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
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays, [], lods)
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
	# Curl toward the light, with the outer third relaxing over the tuft.
	# Use the existing seed so no later clump or LOD changes position.
	var turn := (color.r - 0.5) * (0.96 if type == TYPE_GRASS else 0.33)
	var arch := 0.42 * lean_amount if type == TYPE_GRASS else 0.0
	var first := arrays.vertices.size()
	for level in segments + 1:
		var t := float(level) / segments
		if type == TYPE_STALK and segments >= 3 and level < segments:
			t = 0.88 if level == segments - 1 else 0.74 * level / (segments - 2)
		var center := root + Vector3.UP * (t * height + arch * t * (1.0 - t)) + lean_direction * (lean_amount * t * t)
		var tangent := (Vector3.UP * (height + arch * (1.0 - 2.0 * t)) + lean_direction * (2.0 * lean_amount * t)).normalized()
		var across := side.rotated(Vector3.UP, turn * t)
		var face_normal := across.cross(tangent).normalized()
		if face_normal.dot(lean_direction) < 0.0:
			face_normal = -face_normal
		if level == segments:
			arrays.add(center, face_normal, across, Vector2(0.5, t), 0.0, color)
			continue
		var half_width := width * 0.5 * float(width_profile.call(t))
		# Rounded normals: edges tilt outward so a flat blade shades like a
		# shallow cylinder (soft terminator instead of a hard flat facet).
		arrays.add(center - across * half_width, (face_normal - across * 0.6).normalized(), across, Vector2(0.0, t), -half_width, color)
		arrays.add(center + across * half_width, (face_normal + across * 0.6).normalized(), across, Vector2(1.0, t), half_width, color)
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
		var slope := rise * PI * 0.8 * cos(PI * t * 0.8) / length
		var normal := (Vector3.UP - direction * slope).normalized()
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
