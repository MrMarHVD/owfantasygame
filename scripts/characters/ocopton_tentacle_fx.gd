extends MeshInstance3D
## The black core, trailing strands and the victim's coils are one continuous
## stroke. The warning stays on the floor while the root follows the shoulder.

const SHADOW := preload("res://assets/shaders/magic/ocopton_lash.gdshader")
const MARK := preload("res://assets/shaders/magic/ocopton_cut.gdshader")
const ROWS := 104
const WARNING_COLOR := Color("ff5831")
const LASH_COLOR := Color("a86aff")

static var _strands: ArrayMesh
var _lash := ShaderMaterial.new()
var _ink := ShaderMaterial.new()
var _mark := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _wind: AudioStreamPlayer3D
var _kind: StringName


func _ready() -> void:
	top_level = true
	# The shader's reach and the warning vertices are in world axes.
	# Discard the facing inherited when the caster entered the scene.
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _strands:
		_strands = _build()
	mesh = _strands
	custom_aabb = AABB(Vector3.ONE * -11.0, Vector3.ONE * 22.0)
	_lash.shader = SHADOW
	_lash.set_shader_parameter(&"vapour", preload("res://assets/shaders/daylight_noise.tres"))
	material_override = _lash
	_mark.top_level = true
	# Each cast places a new, stationary warning, even when the previous
	# one was on the other side of the caster.
	_mark.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink.shader = MARK
	_mark.material_override = _ink
	add_child(_mark)
	_mark.global_transform = Transform3D.IDENTITY
	_light.omni_range = 2.85
	add_child(_light)
	hide()


func tell(kind: StringName, start: Vector3, end: Vector3, width: float) -> void:
	_kind = kind
	show()
	_lash.set_shader_parameter(&"bind", kind == &"bind")
	_lash.set_shader_parameter(&"slash", kind == &"cleave")
	# Sample the floor across the stripe, including the rounded ends.
	# Keep UVs in metres so the shader can trace the actual hit radius.
	var line := (end - start).slide(Vector3.UP)
	var axis := line.normalized() if line.length_squared() > .001 else Vector3.BACK
	var side := axis.cross(Vector3.UP)
	_lash.set_shader_parameter(&"axis", -axis if kind == &"cleave" else side)
	var extent := line.length() + 2.0 * width
	var count := ceili(extent / .28)
	var columns := 5
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = SpellDelivery.WORLD
	_mark.global_position = (start + end) * .5 - Vector3.UP
	for i in count + 1:
		var z := extent * i / float(count) - width
		var base := start.lerp(end, clampf(z / maxf(.001, line.length()), 0.0, 1.0))
		base += axis * (z - clampf(z, 0.0, line.length()))
		for j in columns:
			var x := lerpf(-width, width, float(j) / (columns - 1))
			var p := base + side * x
			query.from = p
			query.to = p - Vector3.UP * 4.0
			var hit := space.intersect_ray(query)
			var point: Vector3 = hit.get("position", p - Vector3.UP)
			vertices.append(point + Vector3.UP * .047 - _mark.global_position)
			uvs.append(Vector2(x, z))
			if i < count and j < columns - 1:
				var k := i * columns + j
				var next := k + columns
				indices.append_array([k, k + 1, next, next, k + 1, next + 1])
	_mark.mesh = _surface(vertices, uvs, indices)
	_ink.set_shader_parameter(&"size", Vector2(width, line.length()))
	_wind = SpellAudio._source(self, SpellAudio.CAST[&"hush"], Vector3.ZERO, 3.0, 26.0)
	_wind.pitch_scale = .73


func pose(origin: Vector3, tip: Vector3, age: float, charge: float, sweep: float, recovery: float, bound: bool) -> void:
	global_position = origin
	var recoil := smoothstep(.06, 1.0, recovery)
	_lash.set_shader_parameter(&"reach", tip - origin)
	_lash.set_shader_parameter(&"age", age)
	_lash.set_shader_parameter(&"growth", smoothstep(.0, .6, charge) * (1.0 - recoil))
	_lash.set_shader_parameter(&"lunge", smoothstep(.61, 1.0, charge) * (1.0 - recoil))
	_lash.set_shader_parameter(&"coil", (1.0 - recoil) * smoothstep(0., .85, sweep) if bound else 0.0)
	_mark.visible = sweep < 1.0
	_ink.set_shader_parameter(&"charge", charge)
	_ink.set_shader_parameter(&"sweep", sweep)
	_light.light_color = WARNING_COLOR.lerp(LASH_COLOR, smoothstep(.90, 1.0, charge))
	_light.global_position = tip.lerp(_mark.global_position + Vector3.UP * .32, 1.0 - smoothstep(.88, 1.0, charge))
	_light.light_energy = (1.0 - recoil) * (.35 + .5 * charge + .19 * sin(age * 21.0)
			+ 1.55 * smoothstep(.89, 1.0, charge) * (1.0 - .79 * smoothstep(.8, 1.0, sweep)))


func whip() -> void:
	var snap := SpellAudio._source(self, SpellAudio.CAST[&"spark_lance"], Vector3.ZERO, 3.0, 27.0)
	snap.pitch_scale = 1.38 if _kind == &"impale" else .95


func miss(point: Vector3, wall: bool) -> void:
	if wall:
		contact(point, true)
	else:
		# The blade trails off with a breath rather than a physical impact.
		var tail := SpellAudio._source(self, SpellAudio.IMPACT[&"hush"], point, 2.0, 14.0, true)
		tail.pitch_scale = .72
		tail.volume_db = -8.0


func contact(point: Vector3, blocked: bool) -> void:
	var id := &"brace" if blocked else (&"hush" if _kind == &"bind" else &"spark_lance")
	var sound := SpellAudio._source(self, SpellAudio.IMPACT[id], point, 4.0, 34.0, true)
	sound.pitch_scale = 1.15 if blocked else .68
	# World-space fallout outlives a parry or the final frame of retraction.
	var sparks := CPUParticles3D.new()
	sparks.top_level = true
	sparks.position = point
	sparks.amount = 22 if blocked else 36
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.lifetime = .39
	sparks.direction = Vector3.UP
	sparks.spread = 140.0
	sparks.initial_velocity_min = 1.4
	sparks.initial_velocity_max = 4.6
	sparks.gravity = Vector3.DOWN * (8.0 if blocked else 2.0)
	sparks.scale_amount_min = .2
	sparks.scale_amount_max = 1.0
	sparks.angular_velocity_min = -430
	sparks.angular_velocity_max = 430
	var flake := QuadMesh.new()
	flake.size = Vector2(.017, .075)
	var glint := StandardMaterial3D.new()
	glint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glint.vertex_color_use_as_albedo = true
	glint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake.material = glint
	sparks.mesh = flake
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, .24, 1.0])
	fade.colors = PackedColorArray([Color(3.0, 2.7, 2.0), Color("ffb360") if blocked else Color("b55bff"), Color(0.0, 0.0, .03, 0.0)])
	sparks.color_ramp = fade
	sparks.finished.connect(sparks.queue_free)
	var flash := OmniLight3D.new()
	flash.light_color = fade.colors[1]
	flash.omni_range = 2.6
	flash.light_energy = 3.1
	sparks.add_child(flash)
	get_parent().add_child(sparks)
	sparks.create_tween().tween_property(flash, "light_energy", 0.0, .21)
	sparks.restart()


func finish() -> void:
	_mark.hide()
	if is_instance_valid(_wind):
		_wind.stop()
		_wind.queue_free()
	hide()


static func _build() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	# Connected tube, vapour ribbons and wire-thin threads. UV.y is distance
	# along the stem, with UV.x wrapping the core or crossing the ribbons.
	for strip in 15:
		var sides := 12 if strip == 0 else 1
		for i in ROWS + 1:
			for j in sides + 1:
				var k := vertices.size()
				vertices.append(Vector3(strip, 0, 0))
				uvs.append(Vector2(float(j) / sides, float(i) / ROWS))
				if i < ROWS and j < sides:
					var a := k + sides + 1
					indices.append_array([k, k + 1, a, a, k + 1, a + 1])
	return _surface(vertices, uvs, indices)


static func _surface(vertices: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
