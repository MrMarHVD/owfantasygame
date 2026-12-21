class_name ElectrocutionFX
extends Node3D
## Residual current follows the animated victim. The status owns its lifetime,
## so refreshing the shock excites the existing paths without stacking lights.

const STATUS := &"Electrocution"
const Ribbons := preload("res://scripts/magic/lightning_ribbons.gd")

var _sheet: CharacterSheet
var _fighter: Combatant
var _model: Node3D
var _rig: Skeleton3D
var _left: Skeleton3D
var _right: Skeleton3D
var _eyes: Camera3D
var _arcs := Ribbons.new()
var _light := OmniLight3D.new()
var _rng := RandomNumberGenerator.new()
var _age := 0.0
var _next := 0.0
var _contact: Vector3
var _surge := 0.0
var _scale := 1.0
var _path := 0


static func apply(body: Node3D, sheet: CharacterSheet, contact: Vector3) -> void:
	if not sheet.tags.has_tag(&"shocked") or sheet.get_stat(&"hp") <= 0.0:
		return
	var effect := body.get_node_or_null(NodePath(STATUS)) as ElectrocutionFX
	if not effect:
		effect = ElectrocutionFX.new()
		effect.name = STATUS
		effect._sheet = sheet
		body.add_child(effect)
	effect._contact = effect.to_local(contact)
	effect._surge = 1.0
	effect._next = 0.0


func _ready() -> void:
	var body := get_parent()
	_fighter = body.get_node_or_null("Combatant")
	_model = body.get_node_or_null("Model")
	_rig = body.get_node_or_null("Model/Skeleton3D")
	_eyes = body.get_node_or_null("CameraRig/Pitch/Eyes")
	if body is Aptyne:
		_left = _model.get_node("Arm_L")
		_right = _model.get_node("Arm_R")
	elif body is HerdAnimal and _model is AnimalModel:
		_rig = _model._rig
		_scale = clampf(body.strike_height, 0.65, 1.2)
	elif body is RedDragon:
		_scale = 3.0
	_light.light_color = Color("819cff")
	_light.omni_range = 1.38 * _scale
	_light.light_energy = 0.0
	add_child(_light)
	add_child(_arcs)


func _process(delta: float) -> void:
	if not is_instance_valid(_sheet) or not _sheet.tags.has_tag(&"shocked") \
			or _sheet.get_stat(&"hp") <= 0.0 or (_fighter and _fighter.action == &"death"):
		queue_free()
		return
	_age += delta
	_surge *= exp(-10.0 * delta)
	_next -= delta
	if _next > 0.0:
		return
	var camera := get_viewport().get_camera_3d()
	var far := camera and camera.global_position.distance_squared_to(global_position) > 625.0
	_next = fmod(_next, 1.0 / 30.0) + (1.0 / 15.0 if far else 1.0 / 30.0)
	var first_person := _eyes and _eyes == camera
	_arcs.clear_arcs()
	_path = 0
	if get_parent() is RedDragon:
		_dragon()
	elif get_parent() is HerdAnimal and _rig:
		_animal()
	else:
		_humanoid(first_person)
	if _surge > 0.05 and not first_person:
		_arcs.add_flare(_contact, 0.16 * _scale, 0.56 * _surge)
	_arcs.finish_arcs()
	_light.position = _contact
	var glint := pow(0.5 + 0.5 * sin(41.0 * _age + sin(25.0 * _age)), 4.0)
	_light.light_energy = (0.13 + 0.28 * glint + 0.36 * _surge) * _scale


## Use posed joints, including the separate sleeves of the hovering mage.
## Unrigged targets fall back to the same tracks in standing model space.
func _joint(rig: Skeleton3D, bone: String, fallback: Vector3) -> Vector3:
	if rig:
		var index := rig.find_bone(bone)
		if index >= 0:
			return to_local(rig.to_global(rig.get_bone_global_pose(index).origin))
	return _model.transform * fallback if _model else fallback


func _humanoid(first_person: bool) -> void:
	var basis_local := _model.basis if _model else Basis.IDENTITY
	var chest := _joint(_rig, "UpperChest", Vector3(0, 1.45, 0))
	var hips := _joint(_rig, "Hips", Vector3(0, 0.99, 0))
	var head := _joint(_rig, "Head", Vector3(0, 1.68, 0))
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var label := "Left" if i == 0 else "Right"
		var arm := _left if i == 0 else _right
		var shoulder := _joint(arm if arm else _rig, "Shoulder" if arm else label + "UpperArm", Vector3(0.22 * side, 1.46, 0))
		var elbow := _joint(arm if arm else _rig, "Elbow" if arm else label + "LowerArm", Vector3(0.31 * side, 1.22, 0))
		var wrist := _joint(arm if arm else _rig, "Wrist" if arm else label + "Hand", Vector3(0.35 * side, 0.97, 0.1))
		var knee := _joint(_rig, label + "LowerLeg", Vector3(0.13 * side, 0.56, 0.03))
		var foot := _joint(_rig, label + "Foot", Vector3(0.16 * side, 0.13, 0.0))
		var out := basis_local.x * side
		var front := basis_local.z * sin(5.5 * _age + i * 2.3)
		var pauldron := shoulder + out * 0.09 + front * 0.09
		var belt := hips + out * 0.18 + front * 0.11
		if not first_person:
			_trace([head + out * 0.14, pauldron, chest + out * 0.19 + front * 0.12, belt])
		_trace([pauldron, elbow + out * 0.07 + front * 0.06, wrist + front * 0.06 + out * 0.035])
		_trace([belt, knee + out * 0.08 + front * 0.075, foot + out * 0.055])
		if not first_person:
			var surface := basis_local.z * side
			_trace([shoulder + surface * 0.11, chest + surface * 0.18,
					chest.lerp(hips, 0.55) + surface * 0.16 - out * 0.08, hips + surface * 0.14])


func _animal() -> void:
	var radius: float = AnimalFall.PROFILES[_rig.get_parent().name].radius
	var head := _joint(_rig, "Head", Vector3.ZERO)
	var spine := _joint(_rig, "Body", Vector3.ZERO)
	var tail := _joint(_rig, "Tail", Vector3.ZERO)
	for side in [-1.0, 1.0]:
		var out: Vector3 = _model.basis.x * side * radius
		var flank := spine + out
		_trace([head + out * 0.56, flank, tail + out * 0.65])
		var suffix := "L" if side > 0.0 else "R"
		for name_part in ["Front", "Hind"]:
			var name_base: String = name_part + suffix
			if _rig.find_bone(name_base) < 0:
				name_base = ("Arm" if name_part == "Front" else "Hip") + suffix
			var upper := _joint(_rig, name_base, spine) + out * 0.55
			var knee := _joint(_rig, ("Knee" if name_part == "Front" else "Hock") + suffix, upper)
			if name_part == "Front" and _rig.find_bone("Elbow" + suffix) >= 0:
				knee = _joint(_rig, "Elbow" + suffix, upper)
			_trace([flank, upper, knee + out * 0.29])


func _dragon() -> void:
	# Spread from the struck scale along the curvature of the thorax.
	var normal := RedDragon.CHEST.direction_to(_contact)
	var axis := normal.cross(Vector3.UP).normalized()
	if axis.is_zero_approx():
		axis = Vector3.RIGHT
	for i in 6:
		var angle := i * TAU / 6.0 + sin(_age * 3.0 + i) * 0.32
		var tangent := axis * cos(angle) + axis.cross(normal) * sin(angle)
		_trace([_contact, _contact + tangent * 0.48 + normal * 0.09,
				_contact + tangent * 1.1 - normal * 0.32])


func _jitter(amount: float) -> Vector3:
	return Vector3(_rng.randf() - 0.5, _rng.randf() - 0.5, _rng.randf() - 0.5) * amount


## Independent restrike clocks let one path die down as another brightens.
## Each fork grows out of an existing point before it fades to a hairline.
func _trace(anchors: PackedVector3Array) -> void:
	_path += 1
	var beat := _age * (8.0 + _path * 0.47) + _path * 0.61
	_rng.seed = hash([get_instance_id(), _path, floori(beat)])
	var energy := (0.22 + 0.56 * exp(-3.2 * fposmod(beat, 1.0)) + _surge * 0.18) * _rng.randf_range(0.7, 1.0)
	var points := PackedVector3Array([anchors[0]])
	for i in range(1, anchors.size()):
		var start := anchors[i - 1]
		var end := anchors[i]
		var span := minf(0.55 * _scale, start.distance_to(end))
		var bend := _jitter(span * 0.34)
		for j in range(1, 8):
			var t := j * 0.125
			points.append(start.lerp(end, t) + bend * sin(PI * t) + _jitter(span * 0.11))
		points.append(end)
	var width := 0.008 * sqrt(_scale)
	_arcs.add_arc(points, width, energy)
	var knot := points[_rng.randi_range(2, points.size() - 3)]
	var tip := knot + _jitter(0.31 * _scale)
	_arcs.add_arc([knot, knot.lerp(tip, 0.33) + _jitter(0.058 * _scale),
			knot.lerp(tip, 0.69) + _jitter(0.039 * _scale), tip], width * 0.62, energy * 0.7, true)
	_arcs.add_flare(knot, 0.072 * _scale, energy * 0.52)
	var life := fposmod(beat, 1.0)
	var spark := knot + (tip - knot) * life + Vector3.DOWN * 0.055 * life * life
	_arcs.add_arc([spark, spark + (tip - knot) * 0.08], width * 0.65, energy * (1.0 - life))
