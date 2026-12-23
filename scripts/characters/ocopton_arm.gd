extends RefCounted
## Fit one arm to the study's asymmetric rest pose. The hanging bell follows
## the wrist but keeps its own pitch so it still falls when a hand rises.

enum { ROOT, SHOULDER, ELBOW, WRIST, FINGERS, CUFF }
const BONES := ["Root", "Shoulder", "Elbow", "Wrist", "Fingers", "Cuff"]
const PARENTS := [-1, ROOT, SHOULDER, ELBOW, WRIST, ELBOW]
static var _weighted: Dictionary[Mesh, ArrayMesh] = {}

var rig := Skeleton3D.new()
var socket := Node3D.new()
var _side: float
var _shoulder: Vector3
var _elbow: Vector3
var _wrist: Vector3
var _knuckles: Vector3
var _charge := 0.0
var _gesture: StringName


func setup(model: Node3D, body: Node3D, left: bool) -> void:
	var label := "L" if left else "R"
	_side = 1.0 if left else -1.0
	# The left sleeve is down in the sculpt. The right hand is already
	# extended in front of the chest, with the thumb rolled upwards.
	_shoulder = Vector3(.236, 1.56, .014) if left else Vector3(-.232, 1.56, .015)
	_elbow = Vector3(.275, 1.314, .026) if left else Vector3(-.304, 1.437, .228)
	_wrist = Vector3(.337, 1.035, .137) if left else Vector3(-.253, 1.468, .512)
	_knuckles = Vector3(.349, .92, .201) if left else Vector3(-.234, 1.496, .614)
	rig.name = "Arm_" + label
	model.add_child(rig)
	var joints := [Vector3.ZERO, _shoulder, _elbow, _wrist, _knuckles, _wrist]
	for i in BONES.size():
		rig.add_bone(BONES[i])
		rig.set_bone_parent(i, PARENTS[i])
		var offset: Vector3 = joints[i] - joints[maxi(PARENTS[i], 0)]
		rig.set_bone_rest(i, Transform3D(Basis.IDENTITY, offset))
	rig.reset_bone_poses()
	socket.name = "Palm"
	rig.add_child(socket)
	var skin := rig.create_skin_from_rest_transforms()
	for prefix in ["Sleeve_", "Hand_", "Nails_"]:
		var part := body.get_node(prefix + label) as MeshInstance3D
		if not _weighted.has(part.mesh):
			_weighted[part.mesh] = _bind(part.mesh, prefix == "Sleeve_", left)
		part.reparent(rig, false)
		part.mesh = _weighted[part.mesh]
		part.skin = skin
		part.skeleton = ^".."
		part.extra_cull_margin = .65


func _bind(source: Mesh, sleeve: bool, left: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var palm := _wrist.direction_to(_knuckles)
	var span := _wrist.distance_to(_knuckles)
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(4 * vertices.size())
		weights.resize(4 * vertices.size())
		for i in vertices.size():
			var p := vertices[i]
			var j := i * 4
			if sleeve:
				# Project along each sleeve's cut. Pin its cap beneath the mantle.
				var upper := 1.0 - smoothstep(1.49, 1.59, p.y) if left else smoothstep(.02, .16, p.z)
				var lower := 1.0 - smoothstep(1.22, 1.41, p.y) if left else smoothstep(.14, .31, p.z)
				var drop := 1.0 - smoothstep(.98, 1.15, p.y) if left else 1.0 - smoothstep(1.23, 1.4, p.y)
				bones[j] = ROOT
				bones[j+1] = SHOULDER
				bones[j+2] = ELBOW
				bones[j+3] = CUFF
				weights[j] = 1.0 - upper
				weights[j+1] = upper * (1.0 - lower)
				weights[j+2] = upper * lower * (1.0 - drop)
				weights[j+3] = upper * lower * drop
			else:
				var along := (p - _wrist).dot(palm)
				var wrist := smoothstep(-.053, .027, along)
				var curl := smoothstep(span - .022, span + .031, along)
				bones[j] = ELBOW
				bones[j+1] = WRIST
				bones[j+2] = FINGERS
				weights[j] = 1.0 - wrist
				weights[j+1] = wrist - curl
				weights[j+2] = curl
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface, source.surface_get_material(surface))
	return mesh


func pose(delta: float, clock: float, spell: StringName, charge: float,
		pitch: float, wind: Vector3, fall: float, strike: StringName, gesture: Vector2,
		inertia: Vector4) -> void:
	if charge > 0.0:
		_gesture = spell
	_charge = move_toward(_charge, charge, delta * (6.4 if charge > _charge else 2.8))
	var wave := sin(2.05 * clock + .81 * _side)
	var drift := sin(clock * 1.67 - .43 * _side)
	var snap := smoothstep(.48, .97, _charge)
	var gather := smoothstep(0, .56, _charge) - snap
	var lift := 1.29 + pitch
	var reach := 1.64 + pitch
	var spread := .18
	var turn := .18
	var bend := .19
	var roll := .24
	var grip := -.14
	match _gesture:
		&"mass_wither", &"ice_storm", &"summon_skeleton":
			# Palm supine, slowly lifting the captive field.
			lift += .20 + .071 * wave
			reach += .33 + .087 * drift
			spread = .39
			turn = -.21
			roll = 1.17
			grip = .11 + .18 * wave
		&"ward", &"ocopton_ward":
			# A vertical, open palm catches the impact.
			lift -= .27
			reach += .13
			turn = .32
			bend = .65
			roll = .61
		&"ocopton_chain", &"lightning_bolt", &"spark_lance":
			lift += .15 + .037 * wave
			turn = .31
			bend = .28 + .084 * sin(clock * 23.0)
			grip = -.21 + .13 * sin(clock * 18.0)
		&"siphon":
			var pull := sin(clock * 6.0)
			lift -= .24 + .08 * pull
			reach += .21 + .15 * pull
			grip += .48 * pull
	# Gather below the chest, lead with the elbow, then snap the wrist.
	var idle := 1.0 - snap - gather
	var left := _side > 0
	# The arm on the retreating shoulder swings forward relative to it.
	# Let the elbow trail, then the hand, with a little outward flare.
	var elbow_lag := -_side * inertia.x
	var wrist_lag := -_side * inertia.y
	var flare := inertia.z * inertia.z
	var float_phase := clock * 1.12 + .37 * sin(clock * .87) + 1.12 * _side
	var rise := sin(float_phase)
	var trail := sin(float_phase - .58)
	lift = lift * snap + .60 * gather + idle * ((.20 if left else .68) + .086 * wave + .11 * rise + .52 * elbow_lag)
	reach = reach * snap + 1.84 * gather + idle * ((.73 if left else 1.43) + .13 * drift + .13 * trail + .38 * wrist_lag)
	spread = spread * snap + .42 * gather + idle * (.39 + .11 * drift + .057 * rise + .25 * flare)
	turn = turn * snap + .54 * gather + idle * (.08 + .14 * wave + .40 * wrist_lag - .10 * flare)
	bend = bend * snap + .31 * gather + idle * (.11 * drift - .09 + .13 * (wrist_lag - elbow_lag) - .07 * trail)
	roll = roll * snap - .14 * gather + idle * (.16 * wave + .15 * trail - .21 * wrist_lag)
	grip = grip * snap + .45 * gather + idle * (.13 + .16 * drift + .06 * sin(float_phase - 1.16))
	# Lead the lash with the free right arm, counterbalance with the
	# left. A casting hand decouples as soon as its spell gathers.
	gesture *= 1.0 - smoothstep(0.0, .28, _charge)
	var rest := 1.0 - gesture.x - gesture.y
	if left:
		spread = spread * rest + .52 * gesture.x + 1.06 * gesture.y
		lift = lift * rest + .81 * gesture.x - .34 * gesture.y
		reach = reach * rest + 1.62 * gesture.x + .31 * gesture.y
	else:
		var sweep := strike == &"cleave"
		var bind := strike == &"bind"
		lift = lift * rest + (1.47 if sweep else .45) * gesture.x + 1.51 * gesture.y
		reach = reach * rest + 2.48 * gesture.x + (1.27 if sweep else 1.78) * gesture.y
		spread = spread * rest + .64 * gesture.x + (.94 if sweep else .24) * gesture.y
		turn = turn * rest + (.9 if sweep else -.35) * gesture.x - (.81 if sweep else .18) * gesture.y
		bend = bend * rest + .33 * gesture.x - .32 * gesture.y
		roll = roll * rest - .55 * gesture.x + .48 * gesture.y
		grip = grip * rest + .3 * gesture.x + (.89 if bind else -.29) * gesture.y
	lift = lerpf(lift, .19, fall)
	reach = lerpf(reach, .63, fall)
	bend = lerpf(bend, -.52, fall)
	# Resolve absolute directions before converting to parent-relative
	# rotations. This keeps the long and short sleeves on the same target.
	var upper_dir := Basis(Vector3.RIGHT, -lift) * Basis(Vector3.BACK, spread * _side) * Vector3.DOWN
	var lower_dir := Basis(Vector3.UP, -turn * _side) * Basis(Vector3.RIGHT, -reach) * Vector3.DOWN
	var upper := Basis(Quaternion(_shoulder.direction_to(_elbow), upper_dir))
	var lower := Basis(Quaternion(_elbow.direction_to(_wrist), lower_dir))
	var hand := Basis(lower_dir, _side * roll) * Basis(Vector3.RIGHT, -bend) * lower
	rig.set_bone_pose_rotation(SHOULDER, upper.get_rotation_quaternion())
	rig.set_bone_pose_rotation(ELBOW, (upper.transposed() * lower).get_rotation_quaternion())
	rig.set_bone_pose_rotation(WRIST, (lower.transposed() * hand).get_rotation_quaternion())
	var curl_axis := Vector3(0, 0, 1) if left else Vector3(-1, 0, 0)
	rig.set_bone_pose_rotation(FINGERS, Quaternion(curl_axis, grip))
	var cuff := Basis.from_euler(Vector3(.065 * drift - .035 * wind.z - .15 * wrist_lag,
			.21 * inertia.y, .049 * wave + .03 * wind.x + .11 * flare * _side))
	var hang := lower.slerp(cuff, .79 if left else .93)
	rig.set_bone_pose_rotation(CUFF, (lower.transposed() * hang).get_rotation_quaternion())
	var wrist := rig.get_bone_global_pose(WRIST)
	var palm := wrist.origin + hand * ((_knuckles - _wrist) * .83)
	socket.transform = Transform3D(Basis(Quaternion(Vector3.BACK, lower_dir)), palm)
