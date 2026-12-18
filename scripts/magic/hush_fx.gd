class_name HushFX
extends Node3D
## The same animated waveform floats over the palm and folds into silence
## above a victim. The contact echo follows the actual plane of the hit.

const GLYPH := preload("res://assets/shaders/magic/hush.gdshader")
const HUSHED := preload("res://data/effects/hushed.tres")
enum Mode { PALM, SEAL, WAVE, ECHO }

var _age := 0.0
var _materials: Array[ShaderMaterial] = []
var _light: OmniLight3D
var _target: Combatant


static func hand() -> Node3D:
	var palm := HushFX.new()
	palm.name = "HushInHand"
	palm._glyph(Mode.PALM, 0.23)
	palm._illuminate(0.90)
	return palm


static func seal(target: Combatant) -> void:
	var body := target.get_parent()
	if body.has_node("HushSeal"):
		return
	var mark := HushFX.new()
	mark.name = "HushSeal"
	mark._target = target
	mark.position.y = body.strike_height + 0.59 if body is HerdAnimal else 2.10
	mark._glyph(Mode.SEAL, 0.38)
	body.add_child(mark)


static func wave(parent: Node, origin: Vector3, point: Vector3, normal: Vector3) -> void:
	var front := HushFX.new()
	front.name = "HushWave"
	front.top_level = true
	front.position = point
	var reach := origin.distance_to(point)
	if reach > 0.05:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = QuadMesh.new()
		batch.instance_count = 5
		for i in batch.instance_count:
			batch.set_instance_transform(i, Transform3D.IDENTITY)
		var node := MultiMeshInstance3D.new()
		node.multimesh = batch
		node.basis = Basis(Quaternion(Vector3.BACK, point.direction_to(origin)))
		node.custom_aabb = AABB(Vector3(-0.5, -0.5, -0.05), Vector3(1, 1, reach + 0.1))
		front._attach(node, Mode.WAVE).set_shader_parameter("reach", reach)
	if not normal.is_zero_approx():
		var echo := front._glyph(Mode.ECHO, 2.0)
		echo.basis = Basis(Quaternion(Vector3.BACK, normal.normalized()))
		echo.position = normal * 0.018
		front._illuminate(2.4)
		front._light.position = normal * 0.28
	parent.add_child(front)


func _illuminate(radius: float) -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color("34edff")
	_light.omni_range = radius
	add_child(_light)


func _glyph(mode: Mode, diameter: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * diameter
	var node := MeshInstance3D.new()
	node.mesh = quad
	_attach(node, mode)
	return node


func _attach(node: GeometryInstance3D, mode: Mode) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GLYPH
	material.set_shader_parameter("mode", mode)
	_materials.append(material)
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return material


func _process(delta: float) -> void:
	_age += delta
	for material in _materials:
		material.set_shader_parameter("age", _age)
	if _target:
		var status := _target.sheet.effects.find_effect(HUSHED)
		if not status or _target.action == &"death":
			queue_free()
			return
		_materials[0].set_shader_parameter("remaining", status.remaining_time)
	elif top_level:
		if _light:
			_light.light_energy = 4.0 * exp(-10.0 * _age)
		if _age >= 0.55:
			queue_free()
	else:
		_light.light_energy = (0.47 + 0.11 * sin(_age * 5.8)) * scale.x
