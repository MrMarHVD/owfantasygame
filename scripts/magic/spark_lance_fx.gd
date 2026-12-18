class_name SparkLanceFX
extends Node3D
## One ribbon mesh for the main stroke, forks and grounding arcs.
## The rotating palm cage reuses the same shader at a smaller scale.

const ARC := preload("res://assets/shaders/magic/spark_lance.gdshader")
const LIFE := 0.65
var _age := 0.0
var _palm := false
var _light := OmniLight3D.new()
var _material := ShaderMaterial.new()
var _arcs := MeshInstance3D.new()


class Arcs:
	var points := PackedVector3Array()
	var tangents := PackedVector3Array()
	var coords := PackedVector2Array()
	var profile := PackedVector2Array()
	var indices := PackedInt32Array()
	var rng := RandomNumberGenerator.new()

	## Displace only inside the bolt so its tips meet their targets.
	func wire(start: Vector3, finish: Vector3, width: float, roughness: float, taper := false) -> void:
		var length := start.distance_to(finish)
		if length < 0.001:
			return
		var steps := clampi(ceili(length / (width * 0.95)), 5, 192)
		var line := PackedVector3Array()
		for i in steps + 1:
			var t := float(i) / steps
			var scatter := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
			line.append(start.lerp(finish, t) + scatter * roughness * sin(t * PI))
		strip(line, width, roughness * 0.55, taper)

	func strip(line: PackedVector3Array, width: float, jitter: float, taper := false) -> void:
		var last := line.size() - 1
		for i in line.size():
			var t := float(i) / last
			var axis := line[maxi(i - 1, 0)].direction_to(line[mini(i + 1, last)])
			var n := points.size()
			for side in [-1.0, 1.0]:
				points.append(line[i])
				tangents.append(axis)
				coords.append(Vector2(side, t))
				profile.append(Vector2(width * (1.0 - 0.96 * t if taper else 1.0), sin(t * PI) * jitter))
			if i < last:
				indices.append_array([n, n+1, n+2, n+2, n+1, n+3])

	func flare(at: Vector3, normal: Vector3, size: float) -> void:
		var basis := Basis(Quaternion(Vector3.UP, normal))
		for i in 9:
			var angle := (i + rng.randf() * 0.6) * TAU / 9
			var ray := Vector3(cos(angle), rng.randf_range(0.0, 0.45), sin(angle))
			wire(at, at + basis * ray * size * rng.randf_range(0.4, 1.0), 0.062, 0.055, true)

	func bake() -> ArrayMesh:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = points
		data[Mesh.ARRAY_NORMAL] = tangents
		data[Mesh.ARRAY_TEX_UV] = coords
		data[Mesh.ARRAY_TEX_UV2] = profile
		data[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		return mesh


static func hand() -> Node3D:
	var effect := SparkLanceFX.new()
	effect.name = "PalmSpark"
	effect._palm = true
	var arcs := Arcs.new()
	# Opposing filaments coil between a shared pair of charged poles.
	for i in 4:
		var line := PackedVector3Array()
		for j in 15:
			var t := j / 14.0
			var theta := i * PI * 0.5 + t * PI
			var radius := sin(t * PI) * 0.048
			line.append(Vector3(radius * cos(theta), (t - 0.5) * 0.126, radius * sin(theta)))
		arcs.strip(line, 0.016, 0.011)
	arcs.wire(Vector3.DOWN * 0.063, Vector3.UP * 0.063, 0.028, 0.008)
	effect._finish(arcs)
	return effect


static func strike(origin: Vector3, end: Vector3, hits: PackedVector3Array, normal: Vector3) -> Node3D:
	var effect := SparkLanceFX.new()
	effect.name = "SparkLance"
	effect.top_level = true
	effect.position = origin
	var arcs := Arcs.new()
	var span := end - origin
	var axis := span.normalized() if span.length_squared() > 0.0001 else Vector3.UP
	arcs.wire(Vector3.ZERO, span, 0.138, 0.045)
	# Side branches bow away from the core and reconverge in short runs.
	var side := axis.cross(Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP).normalized()
	for i in mini(15, floori(span.length() / 1.3)):
		var t := (i + 0.2) * 1.3
		var offset := side.rotated(axis, arcs.rng.randf() * TAU) * arcs.rng.randf_range(0.13, 0.4)
		var elbow := axis * (t + 0.4) + offset
		arcs.wire(axis * t, elbow, 0.05, 0.046)
		arcs.wire(elbow, axis * (t + 1.0), 0.04, 0.038, true)
	for i in mini(8, hits.size()):
		arcs.flare(hits[i] - origin, -axis, 0.52)
	if not normal.is_zero_approx():
		arcs.flare(span + normal * 0.035, normal, 0.72)
		effect._sparks(span + normal * 0.04, normal)
	elif not hits.is_empty():
		effect._sparks(hits[0] - origin, -axis)
	# A single local flash at first contact also lights the nearby ground.
	if not hits.is_empty():
		effect._light.position = hits[0] - origin - axis * 0.22
	elif not normal.is_zero_approx():
		effect._light.position = span + normal * 0.26
	else:
		effect._light.position = axis * minf(1.7, span.length())
	effect._finish(arcs)
	return effect


func _finish(arcs: Arcs) -> void:
	_light.light_color = Color("ffe485")
	_light.omni_range = 1.3 if _palm else 4.8
	_light.light_energy = 0.38 if _palm else 6.0
	add_child(_light)
	_material.shader = ARC
	_material.set_shader_parameter("palm", _palm)
	if not arcs.points.is_empty():
		_arcs.mesh = arcs.bake()
	_arcs.material_override = _material
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arcs.extra_cull_margin = 0.25
	add_child(_arcs)


func _sparks(point: Vector3, normal: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color(5.0, 3.7, 0.77)
	var fleck := BoxMesh.new()
	fleck.size = Vector3(0.009, 0.08, 0.009)
	fleck.material = material
	var sparks := CPUParticles3D.new()
	sparks.mesh = fleck
	sparks.position = point
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.amount = 26
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.lifetime = 0.52
	sparks.lifetime_randomness = 0.5
	sparks.direction = normal
	sparks.spread = 83.0
	sparks.gravity = Vector3.DOWN * 9.8
	sparks.initial_velocity_min = 1.8
	sparks.initial_velocity_max = 5.0
	sparks.particle_flag_align_y = true
	sparks.color_ramp = Gradient.new()
	sparks.color_ramp.colors = PackedColorArray([Color.WHITE, Color(1, 0.27, 0.05, 0)])
	add_child(sparks)


func _process(delta: float) -> void:
	_age += delta
	_material.set_shader_parameter("age", _age)
	if _palm:
		_arcs.rotation.y = _age * 3.2
		_light.light_energy = (0.38 + 0.08 * sin(_age * 29.0)) * scale.x
	else:
		_light.light_energy = 6.0 * exp(-18.0 * _age) + 1.8 * exp(-60.0 * absf(_age - 0.12))
		if _age >= LIFE:
			queue_free()
