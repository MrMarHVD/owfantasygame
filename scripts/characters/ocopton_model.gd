class_name OcoptonModel
extends Node3D
## Animated version of the studio sculpt. The caster drives both gestures
## independently and queries the same moving palms for damage and effects.

const MODEL := "res://assets/models/characters/ocopton_game.glb"
const Arm := preload("res://scripts/characters/ocopton_arm.gd")
const FLOW := preload("res://assets/shaders/ocopton_flow.gdshader")
const MIST := preload("res://assets/shaders/ocopton_shroud.gdshader")
const EYES := preload("res://assets/shaders/ocopton_eyes.gdshader")
const HALO := preload("res://assets/shaders/magic/ocopton_palm.gdshader")
const NECK := Vector3(0, 1.8, .053)
const HAIR := &"Ocopton | windblown silver"
const TENDRILS := &"Ocopton | Shadow tendrils"
const SHROUD := &"Ocopton | Drifting shroud"

static var _scene: PackedScene
static var _materials: Dictionary[StandardMaterial3D, ShaderMaterial] = {}
static var _cloud: MultiMesh

var _left := Arm.new()
var _right := Arm.new()
var _flow: Array[GeometryInstance3D] = []
var _head: Array[MeshInstance3D] = []
var _actor: CharacterBody3D
var _iris: StandardMaterial3D
var _glow := MeshInstance3D.new()
var _eye_light := OmniLight3D.new()
var _halo := MultiMeshInstance3D.new()
var _spark := OmniLight3D.new()
var _clock := 0.0
var _wind := Vector3.ZERO
var _pitch := 0.0
var _heading := 0.0
var _lead := 0.0
var _mid := YawFollower.new()
var _tip := YawFollower.new()


## Track a moving shoulder with a damped torsion spring. The offset is
## relative to the body, while velocity is in the world frame. Sample
## the driver at the middle of the interval so a turn at 30 Hz and
## the same turn at 120 Hz produce similar drape and follow-through.
class YawFollower:
	var offset := 0.0
	var speed := 0.0

	func advance(step: float, dt: float, frequency: float, damping: float) -> void:
		var decay := frequency * damping
		var wave := sqrt(frequency * frequency - decay * decay)
		var envelope := exp(-decay * dt)
		var c := cos(wave * dt)
		var s := sin(wave * dt) / wave
		var x := offset - step * .5
		offset = envelope * (x * c + (speed + decay * x) * s) - step * .5
		speed = envelope * (speed * c - (decay * speed + frequency * frequency * x) * s)


func _follow_turn(delta: float) -> void:
	var heading := atan2(global_basis.z.x, global_basis.z.z)
	var step := angle_difference(_heading, heading)
	_heading = heading
	# Spawn, teleport and editor scrubbing carry no angular impulse.
	if delta <= 0.0 or delta > .25 or absf(step) > 1.45:
		_mid.offset = 0.0
		_mid.speed = 0.0
		_tip.offset = 0.0
		_tip.speed = 0.0
		return
	_mid.advance(step, delta, 20.0, .81)
	_tip.advance(step, delta, 8.2, .69)


func setup() -> void:
	if not _scene:
		_scene = load(MODEL)
	_actor = get_parent() as CharacterBody3D
	var body := _scene.instantiate() as Node3D
	body.name = "Character"
	add_child(body)
	_clock = float(hash(global_position) % 16384) / 512.0
	_left.setup(self, body, true)
	_right.setup(self, body, false)
	var smoke := body.get_node(NodePath(SHROUD)) as MeshInstance3D
	var vapour := (smoke.mesh.surface_get_material(0) as StandardMaterial3D).albedo_texture
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.name == &"Noctilucent iris":
			_iris = part.mesh.surface_get_material(0).duplicate()
			part.material_override = _iris
			var glow := QuadMesh.new()
			glow.size = Vector2(.188, .108)
			glow.material = ShaderMaterial.new()
			glow.material.shader = EYES
			_glow.mesh = glow
			_glow.position = Vector3(0, 1.914, .175)
			_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.add_child(_glow)
		if part.name == HAIR or part.get_aabb().position.y > 1.67:
			_head.append(part)
			if part.name != HAIR:
				continue
		if part.name == TENDRILS:
			_shed_smoke(part, vapour)
		if part.name in [SHROUD, TENDRILS]:
			part.extra_cull_margin = 1.22
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			part.extra_cull_margin = .90
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i) as StandardMaterial3D
			if not _materials.has(source):
				_materials[source] = _flow_surface(source, part.name, vapour)
			part.set_surface_override_material(i, _materials[source])
		_flow.append(part)
	_eye_light.omni_range = .33
	_eye_light.light_color = Color("487eff")
	_eye_light.distance_fade_enabled = true
	_eye_light.distance_fade_begin = 9
	_eye_light.distance_fade_length = 6
	add_child(_eye_light)
	_setup_hand_light()
	pose(0.0, &"", 0.0, &"", 0.0, 0.0, 0.0)


## Sample the sculpt's actual filaments once. Each instance follows its
## attachment in the shader and sheds an expanding cloud into the wind.
func _shed_smoke(core: MeshInstance3D, vapour: Texture2D) -> void:
	if not _cloud:
		_cloud = MultiMesh.new()
		_cloud.transform_format = MultiMesh.TRANSFORM_3D
		_cloud.use_custom_data = true
		_cloud.mesh = QuadMesh.new()
		_cloud.mesh.size = Vector2.ONE
		_cloud.instance_count = 168
		_cloud.custom_aabb = core.get_aabb().grow(1.47)
		var points: PackedVector3Array = core.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in _cloud.instance_count:
			var p := points[floori(i * float(points.size()) / _cloud.instance_count)]
			_cloud.set_instance_transform(i, Transform3D.IDENTITY)
			_cloud.set_instance_custom_data(i, Color(p.x, p.y, p.z, fmod(i * .618034, 1.)))
	var cloud := MultiMeshInstance3D.new()
	cloud.name = "Drifting ink"
	cloud.multimesh = _cloud
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.material_override = ShaderMaterial.new()
	cloud.material_override.shader = MIST
	cloud.material_override.set_shader_parameter(&"vapour", vapour)
	cloud.material_override.set_shader_parameter(&"billows", true)
	core.add_child(cloud)
	_flow.append(cloud)


static func _flow_surface(source: StandardMaterial3D, part: StringName, vapour: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.resource_name = source.resource_name
	if part in [SHROUD, TENDRILS]:
		mat.shader = MIST
		mat.set_shader_parameter(&"vapour", vapour)
		mat.set_shader_parameter(&"spine", part == TENDRILS)
		mat.render_priority = -2 if part == TENDRILS else -1
		return mat
	mat.shader = FLOW
	mat.set_shader_parameter(&"weave", source.albedo_texture)
	mat.set_shader_parameter(&"relief", source.normal_texture)
	mat.set_shader_parameter(&"dye", source.albedo_color)
	mat.set_shader_parameter(&"roughness", source.roughness)
	mat.set_shader_parameter(&"metal", source.metallic)
	mat.set_shader_parameter(&"specular", source.metallic_specular)
	mat.set_shader_parameter(&"strands", part == HAIR)
	mat.set_shader_parameter(&"tassels", part in [&"Ocopton | Blackened bronze",
			&"Ocopton | Midnight spinel", &"Ocopton | Worn vermeil", &"Ocopton | Pale electrum"])
	return mat


func palm(left: bool) -> Vector3:
	var socket := _left.socket if left else _right.socket
	return socket.to_global(Vector3.BACK * .045)


func _setup_hand_light() -> void:
	var motes := MultiMesh.new()
	motes.transform_format = MultiMesh.TRANSFORM_3D
	motes.mesh = QuadMesh.new()
	motes.instance_count = 45
	for i in motes.instance_count:
		motes.set_instance_transform(i, Transform3D.IDENTITY)
	_halo.multimesh = motes
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.material_override = ShaderMaterial.new()
	_halo.material_override.shader = HALO
	_halo.position.z = .045
	_left.socket.add_child(_halo)
	_spark.omni_range = 1.52
	_spark.distance_fade_enabled = true
	_spark.distance_fade_begin = 15
	_spark.distance_fade_length = 8
	_halo.add_child(_spark)


func pose(delta: float, left_spell: StringName, left_charge: float,
		right_spell: StringName, right_charge: float, aim_pitch: float, fall: float,
		strike: StringName = &"", gesture := Vector2.ZERO, steering := 0.0) -> void:
	_clock += delta
	var alive := 1.0 - fall
	var intensity := maxf(maxf(left_charge, right_charge), gesture.x + gesture.y) * alive
	# Retain the world-space drift of the cloak through changes of heading.
	var pressure := GarmentWind.velocity_at(global_position, _clock)
	if _actor:
		pressure -= _actor.velocity.slide(Vector3.UP)
	_wind = _wind.lerp(pressure.limit_length(6.0), 1.0 - exp(-4.7 * delta))
	var local := global_basis.inverse() * _wind
	var air := Vector4(local.x, local.y, local.z, _clock)
	_follow_turn(delta)
	# Look into the turn before the body finishes banking. Keep the gaze
	# steady during casts and let the neck absorb some of the torso roll.
	var rest := (1.0 - intensity) * alive
	var scan := .136 * sin(_clock * .91 + .42 * sin(_clock * .55)) + .064 * sin(_clock * 1.67)
	var look := (scan + clampf(steering * .091, -.48, .48)) * rest
	_lead = lerpf(_lead, look, 1.0 - exp(-16.0 * delta))
	var yaw := _lead * alive - rotation.y * (gesture.x + gesture.y) * .73
	var inertia := Vector4(.76 * tanh(_mid.offset / .76), 1.24 * tanh(_tip.offset / 1.24),
			clampf(_mid.speed / 6.2, -1.0, 1.0), yaw)
	var pulse := Vector2(intensity, fall)
	for part in _flow:
		part.set_instance_shader_parameter(&"air", air)
		part.set_instance_shader_parameter(&"pulse", pulse)
		part.set_instance_shader_parameter(&"inertia", inertia)

	_pitch = lerpf(_pitch, clampf(aim_pitch, -.5, .52), 1.0 - exp(-12.0 * delta))
	var nod := (-_pitch * .65 - rotation.x * .74 + .041 * sin(_clock * 1.73)) * alive
	var tilt := .038 * cos(1.38 * _clock) * rest - .56 * rotation.z * alive
	var turn := Basis.from_euler(Vector3(nod + .21 * fall, yaw, tilt))
	var gaze := Transform3D(turn, NECK - turn * NECK)
	for part in _head:
		part.transform = gaze
	_eye_light.position = gaze * Vector3(0, 1.914, .228)
	var flicker := .85 + .1 * sin(_clock * 5.7) + .05 * cos(_clock * 11.3)
	_iris.emission_energy_multiplier = (39.0 * flicker + intensity * 21.0) * alive
	_glow.set_instance_shader_parameter(&"energy", (flicker + .31 * intensity) * alive)
	_eye_light.light_energy = (.135 * flicker + .14 * intensity) * alive

	_left.pose(delta, _clock, left_spell, left_charge, _pitch, local, fall, strike, gesture, inertia)
	_right.pose(delta, _clock, right_spell, right_charge, _pitch, local, fall, strike, gesture, inertia)
	_halo.visible = left_charge > 0.0 and alive > 0.0
	if _halo.visible:
		var tint := Color("b960ff") if left_spell == &"mass_wither" else Color("8a8eff")
		_halo.material_override.set_shader_parameter(&"tint", tint)
		_halo.material_override.set_shader_parameter(&"intensity", left_charge * alive)
		_spark.light_color = tint
		_spark.light_energy = (.22 + .73 * left_charge) * alive * flicker
