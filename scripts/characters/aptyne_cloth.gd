class_name AptyneCloth
extends RefCounted
## The gown, embroidery and loose belt share a continuous deformation field.
## Only the per-instance motion parameters change during play.

const CLOTH := preload("res://assets/shaders/aptyne_cloth.gdshader")
const ROBE_PARTS := ["Eclipse vestments", "Cincture and tassels", "Couched thread", "Sun rays and thorns"]
static var _materials: Dictionary[StandardMaterial3D, ShaderMaterial] = {}

var _parts: Array[MeshInstance3D] = []
var _drift := Vector2.ZERO
var _twist := 0.0
var _flare := 0.0
var _previous_clock := -1.0


func setup(model: Node3D) -> void:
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
		part.extra_cull_margin = 0.38


func pose(clock: float, motion: Vector3, turn: float, charge: float, release: float, fall: float) -> void:
	var delta := clampf(clock - _previous_clock, 0.0, 0.1) if _previous_clock >= 0.0 else 0.0
	_previous_clock = clock
	# Let the train coast through changes of direction and settle after stops.
	var tail := -Vector2(motion.x, motion.z).limit_length(5.0) * 0.043
	_drift = _drift.lerp(tail, 1.0 - exp(-5.8 * delta))
	_twist = lerpf(_twist, clampf(-turn * 0.083, -0.36, 0.36), 1.0 - exp(-6.7 * delta))
	_flare = lerpf(_flare, release, 1.0 - exp(-11.0 * delta))
	var alive := 1.0 - fall
	var flow := Vector4(_drift.x * alive, _drift.y * alive, _twist * alive, clock)
	var cast := Vector4(charge, _flare, 1.0, _drift.length() / 0.215) * alive
	for part in _parts:
		part.set_instance_shader_parameter(&"cloth_flow", flow)
		part.set_instance_shader_parameter(&"cloth_cast", cast)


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
