class_name AptyneCloth
extends RefCounted
## The gown, embroidery and loose belt share a continuous deformation field.
## Only the per-instance motion parameters change during play.

const CLOTH := preload("res://assets/shaders/aptyne_cloth.gdshader")
const ROBE_PARTS := ["Eclipse vestments", "Cincture and tassels", "Couched thread", "Sun rays and thorns"]
static var _materials: Dictionary[StandardMaterial3D, ShaderMaterial] = {}

var _actor: Node3D
var _parts: Array[MeshInstance3D] = []
# These displacements stay in world XZ when the wearer changes heading.
var _knee := Vector2.ZERO
var _hem := Vector2.ZERO
var _hem_velocity := Vector2.ZERO
var _drift := Vector2.ZERO
var _twist := 0.0
var _flare := 0.0
var _previous_clock := -1.0


func setup(model: Node3D) -> void:
	_actor = model.get_parent_node_3d()
	for part_name in ROBE_PARTS:
		var part := model.get_node("Robe/" + part_name) as MeshInstance3D
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i) as StandardMaterial3D
			if not _materials.has(source):
				_materials[source] = _cloth_material(source)
			part.set_surface_override_material(i, _materials[source])
		_parts.append(part)
	for part_name in ["Skin", "Detail"]:
		_parts.append(model.get_node("Character/" + part_name) as MeshInstance3D)
	for part in _parts:
		part.extra_cull_margin = 0.69


func pose(clock: float, motion: Vector3, turn: float, charge: float, release: float, fall: float,
		seat := Vector2.ZERO) -> void:
	var delta := clampf(clock - _previous_clock, 0.0, 0.1) if _previous_clock >= 0.0 else 0.0
	_previous_clock = clock
	var facing := _actor.global_basis
	var air := GarmentWind.velocity_at(_actor.global_position, clock)
	var travel := facing * motion
	var trail := -Vector2(travel.x, travel.z).limit_length(4.2) * 0.071
	_drift = _drift.lerp(trail, 1.0 - exp(-6.0 * delta))
	_twist = lerpf(_twist, clampf(-turn * 0.108, -0.51, 0.51), 1.0 - exp(-6.7 * delta))
	_flare = lerpf(_flare, release, 1.0 - exp(-11.0 * delta))

	# The cloth feels wind as well as travel. The upper fabric takes up the
	# load first. The heavier embroidered edge follows it, then overshoots
	# as the fabric unloads. Substep the spring independently of render rate.
	var pressure := (trail + Vector2(air.x, air.z) * 0.044).limit_length(0.39)
	var steps := maxi(1, ceili(delta * 120.0))
	var dt := delta / steps
	var response := 1.0 - exp(-13.0 * dt)
	for i in steps:
		_knee = _knee.lerp(pressure, response)
		_hem_velocity += ((_knee - _hem) * 76.0 - _hem_velocity * 9.0) * dt
		_hem += _hem_velocity * dt

	var alive := (1.0 - fall) * (1.0 - seat.x)
	var drift := _local(_drift, facing) * alive
	var knee := _local(_knee, facing) * alive
	var hem := _local(_hem.limit_length(0.43), facing) * alive
	var flow := Vector4(drift.x, drift.y, _twist * alive, clock)
	var cast := Vector4(charge, _flare, 1.0, _drift.length() / 0.30) * alive
	var gust := Vector4(knee.x, knee.y, hem.x, hem.y)
	for part in _parts:
		part.set_instance_shader_parameter(&"cloth_flow", flow)
		part.set_instance_shader_parameter(&"cloth_cast", cast)
		part.set_instance_shader_parameter(&"cloth_gust", gust)
		part.set_instance_shader_parameter(&"cloth_seat", seat)


static func _local(world: Vector2, facing: Basis) -> Vector2:
	var local := facing.transposed() * Vector3(world.x, 0, world.y)
	return Vector2(local.x, local.z)


static func _cloth_material(source: StandardMaterial3D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CLOTH
	mat.resource_name = source.resource_name
	mat.set_shader_parameter(&"tassels", source.resource_name.ends_with(" rope"))
	mat.set_shader_parameter(&"dye", source.albedo_color)
	mat.set_shader_parameter(&"weave", source.albedo_texture)
	mat.set_shader_parameter(&"fibers", source.normal_texture)
	mat.set_shader_parameter(&"metallic", source.metallic)
	mat.set_shader_parameter(&"roughness", source.roughness)
	mat.set_shader_parameter(&"specular", source.metallic_specular)
	return mat
