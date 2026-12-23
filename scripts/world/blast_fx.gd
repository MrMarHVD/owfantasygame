extends Node3D
## Short-lived pressure, combustion and ejecta at a resolved hit. Persistent
## fires and physical debris have separate lifetimes and budgets.

const CLOUD := preload("res://assets/shaders/blast_cloud.gdshader")
const WAVE := preload("res://assets/shaders/blast_wave.gdshader")
const ACTIVE := &"blast_effects"
const LIMIT := 8
## Radial dust, narrow jets and incandescent chips scale independently.
## Lift is the throw perpendicular to the surface, in blast radii.
const RESPONSE := {
	&"earth": {color = Color("886445"), dust = 18, jets = 12, lift = .91, sparks = 27},
	&"sand": {color = Color("d8bd88"), dust = 28, jets = 19, lift = .76, sparks = 17},
	&"stone": {color = Color("aba59b"), dust = 19, jets = 9, lift = .65, sparks = 82},
	&"plaster": {color = Color("d8c6aa"), dust = 27, jets = 7, lift = .45, sparks = 23},
	&"wood": {color = Color("b17e52"), dust = 10, jets = 8, lift = .73, sparks = 36},
	&"ice": {color = Color("c1e6f1"), dust = 16, jets = 16, lift = 1.09, sparks = 0},
	&"glass": {color = Color("c6d6d8"), dust = 4, jets = 5, lift = .58, sparks = 0},
	&"metal": {color = Color("777471"), dust = 6, jets = 3, lift = .48, sparks = 145},
	&"foliage": {color = Color("7a8246"), dust = 6, jets = 4, lift = .45, sparks = 9},
	&"cloth": {color = Color("bda38a"), dust = 3, jets = 2, lift = .32, sparks = 6},
	&"water": {color = Color("cce9ee"), dust = 12, jets = 26, lift = 1.64, sparks = 0},
	&"air": {color = Color("9f9b91"), dust = 0, jets = 0, lift = .0, sparks = 47},
}

static var _shell: SphereMesh
static var _card: QuadMesh
static var _spark: SphereMesh

var _light: OmniLight3D
var _wave: MeshInstance3D
var _plume: MultiMeshInstance3D
var _radius: float
var _elapsed := 0.0
var _fiery: bool
var _cold: bool


static func burst(host: Node3D, point: Vector3, normal: Vector3, radius: float,
		material: StringName, fiery: bool, tint := Color.TRANSPARENT) -> void:
	if radius <= 0.0 or not host.is_inside_tree():
		return
	var camera := host.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(point) > 90.0:
		return
	var live := host.get_tree().get_nodes_in_group(ACTIVE)
	if live.size() >= LIMIT:
		live[0].remove_from_group(ACTIVE)
		live[0].hide()
		live[0].queue_free()
	var blast := new()
	blast.name = "Blast"
	blast.top_level = true
	blast.position = point
	blast._radius = radius
	blast._cold = material in [&"water", &"ice", &"glass"]
	blast._fiery = fiery and not blast._cold
	host.add_child(blast)
	blast.add_to_group(ACTIVE)
	var axis := Vector3.UP if normal.is_zero_approx() else normal.normalized()
	if material == &"leaves":
		material = &"foliage"
	var response: Dictionary = RESPONSE.get(material, RESPONSE[&"earth"])
	blast._flash(axis)
	blast._cloud(axis, material, response, tint)
	if response.sparks > 0:
		blast._sparks(axis, material, response.sparks)


## Masonry sheds powder across the footprint as the shell breaks apart.
## A single batch covers all storeys without extra lights or shock waves.
static func collapse(host: Node3D, frame: Transform3D, size: Vector3, tint := Color.TRANSPARENT) -> void:
	var center := frame * Vector3(0, size.y * .5, -size.z * .5)
	var camera := host.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(center) > 90.0:
		return
	var cloud := new()
	cloud.top_level = true
	cloud.position = center
	cloud._radius = 4.0
	host.add_child(cloud)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(center)
	var powder := _batch(64)
	for i in powder.instance_count:
		var along := rng.randf_range(-.5, .5)
		var side := .46 if i % 2 else -.46
		var offset := Vector3(side, rng.randf_range(-.46, .46), along)
		if i % 4 < 2:
			offset = Vector3(along, offset.y, side)
		offset = frame.basis * (offset * size)
		var drift := offset.normalized() * rng.randf_range(.24, .68)
		drift.y = rng.randf_range(.02, .17) - offset.y * .08
		powder.set_instance_transform(i, Transform3D(Basis.IDENTITY, offset / cloud._radius))
		powder.set_instance_custom_data(i, Color(drift.x, drift.y, drift.z, 2.0 + rng.randf()))
	cloud._install(powder, RESPONSE[&"stone"].color, tint)


func _flash(axis: Vector3) -> void:
	if not _shell:
		var surface := ShaderMaterial.new()
		surface.shader = WAVE
		# Refract opaque scenery before drawing smoke and sparks.
		surface.render_priority = -10
		_shell = SphereMesh.new()
		_shell.radius = 1.0
		_shell.height = 2.0
		_shell.radial_segments = 48
		_shell.rings = 24
		_shell.material = surface
	_wave = MeshInstance3D.new()
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.mesh = _shell
	_wave.scale = Vector3.ONE * _radius * .08
	add_child(_wave)
	_light = OmniLight3D.new()
	_light.light_color = Color("d7f7ff") if _cold else Color("fff1be")
	_light.position = axis * minf(_radius * .2, .7)
	_light.omni_range = _radius * 2.8
	_light.light_energy = 18.0
	add_child(_light)


static func _batch(count: int) -> MultiMesh:
	if not _card:
		var surface := ShaderMaterial.new()
		surface.shader = CLOUD
		surface.set_shader_parameter("turbulence", FireballFX.turbulence())
		_card = QuadMesh.new()
		_card.material = surface
	var clouds := MultiMesh.new()
	clouds.transform_format = MultiMesh.TRANSFORM_3D
	clouds.use_custom_data = true
	clouds.mesh = _card
	clouds.instance_count = count
	clouds.custom_aabb = AABB(-4 * Vector3.ONE, 8 * Vector3.ONE)
	return clouds


## INSTANCE_CUSTOM stores the direction and throw, then the layer index
## plus random phase. The shader expands each layer at its own speed.
func _cloud(axis: Vector3, material: StringName, response: Dictionary, tint: Color) -> void:
	var air := material == &"air"
	var clouds := _batch(response.dust + response.jets + (8 if air else 13))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([global_position, material, Engine.get_physics_frames()])
	var tangent := Basis(Quaternion(Vector3.UP, axis)) * Vector3.RIGHT
	var rotation := rng.randf_range(0, TAU)
	for i in clouds.instance_count:
		var layer := 0
		var radial := tangent.rotated(axis, rotation + 2.4 * i + rng.randf_range(-.22, .22))
		var end: Vector3
		if i < response.dust:
			layer = 1
			end = radial * rng.randf_range(.49, 1.03) + axis * rng.randf_range(.02, .14)
		elif i < response.dust + response.jets:
			layer = 3
			end = radial * rng.randf_range(.49, 1.15) + axis * response.lift * rng.randf_range(.5, 1.35)
		else:
			var height := rng.randf_range(-1.0 if air else .08, 1.0)
			end = (radial * sqrt(1.0 - height * height) + axis * height) * rng.randf_range(.19, .74)
		clouds.set_instance_transform(i, Transform3D.IDENTITY)
		clouds.set_instance_custom_data(i, Color(end.x, end.y, end.z, rng.randf() + layer))
	_install(clouds, response.color, tint)


func _install(clouds: MultiMesh, base: Color, tint: Color) -> void:
	_plume = MultiMeshInstance3D.new()
	_plume.multimesh = clouds
	_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plume.scale = Vector3.ONE * _radius
	add_child(_plume)
	# Ground-up material is paler than the intact face.
	var dust := base.lerp(tint.lightened(.14), .68) if tint.a > 0 else base
	_plume.set_instance_shader_parameter("sediment", dust)
	_plume.set_instance_shader_parameter("cold", _cold)
	_plume.set_instance_shader_parameter("fiery", _fiery)


func _sparks(axis: Vector3, material: StringName, count: int) -> void:
	if not _spark:
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.vertex_color_use_as_albedo = true
		glow.albedo_color = Color(15.0, 8.4, 2.85)
		glow.render_priority = 1
		_spark = SphereMesh.new()
		_spark.radius = 1
		_spark.height = 22
		_spark.radial_segments = 4
		_spark.rings = 2
		_spark.material = glow
	var sparks := CPUParticles3D.new()
	sparks.mesh = _spark
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.amount = count
	sparks.one_shot = true
	sparks.explosiveness = .94
	sparks.lifetime = .85 if _fiery or material == &"metal" else .52
	sparks.lifetime_randomness = .33
	sparks.direction = axis
	sparks.spread = 180 if material == &"air" else 88
	sparks.initial_velocity_min = _radius * 2.7
	sparks.initial_velocity_max = _radius * 7.0
	sparks.damping_min = _radius * 4.0
	sparks.damping_max = _radius * 8.0
	sparks.gravity = Vector3.DOWN * 9.8
	sparks.particle_flag_align_y = true
	sparks.scale_amount_min = .006
	sparks.scale_amount_max = .016
	sparks.color_ramp = Gradient.new()
	sparks.color_ramp.offsets = PackedFloat32Array([0., .42, 1.])
	sparks.color_ramp.colors = PackedColorArray([Color.WHITE, Color(1., .48, .21), Color(.48, .1, .01, 0.)])
	add_child(sparks)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 2.2:
		queue_free()
		return
	_plume.set_instance_shader_parameter("age", _elapsed)
	if _wave:
		var phase := minf(_elapsed / .21, 1.0)
		_wave.scale = Vector3.ONE * _radius * (.08 + phase * (1.72 - .65 * phase))
		_wave.set_instance_shader_parameter("strength", 1.0 - smoothstep(.38, 1.0, phase))
		if phase >= 1.0:
			_wave.queue_free()
			_wave = null
	if _light:
		_light.light_energy = 18.0 * exp((-8.0 if _fiery else -31.0) * _elapsed)
		_light.light_color = Color("d7f7ff") if _cold else Color("fff1be").lerp(Color("ff721d"), smoothstep(.02, .22, _elapsed))
		if _light.light_energy < .04:
			_light.queue_free()
			_light = null
