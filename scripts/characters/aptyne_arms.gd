class_name AptyneArms
extends RefCounted
## GPU skinning for the separate robe and bare hand meshes. Bind once per
## imported mesh. Only joint rotations and two effect sockets change per frame.

enum { COLLAR, SHOULDER, ELBOW, WRIST, CUFF, KNUCKLES, THUMB }
const NAMES := ["Collar", "Shoulder", "Elbow", "Wrist", "Cuff", "Knuckles", "Thumb"]
const PARENTS := [-1, COLLAR, SHOULDER, ELBOW, ELBOW, WRIST, WRIST]

class Limb:
	var rig := Skeleton3D.new()
	var socket := Node3D.new()
	var side: float
	var palm: Vector3
	var upper_rest: Basis
	var lower_rest: Basis

static var _meshes: Dictionary[Mesh, ArrayMesh] = {}
var _arms: Array[Limb] = []


func setup(model: Node3D) -> void:
	_bind(model, "L", 1.0)
	_bind(model, "R", -1.0)


func _bind(model: Node3D, label: String, side: float) -> void:
	var arm := Limb.new()
	_arms.append(arm)
	arm.side = side
	var rig := arm.rig
	rig.name = "Arm_" + label
	model.add_child(rig)
	# Joint centres in metres from the asymmetrically posed source in body.py.
	var shoulder := Vector3(0.235 * side, 1.561, 0.014)
	var elbow := Vector3(0.275, 1.314, 0.026) if side > 0 else Vector3(-0.282, 1.315, 0.026)
	var wrist := Vector3(0.337, 1.035, 0.116) if side > 0 else Vector3(-0.353, 1.032, 0.089)
	var knuckles := Vector3(0.351, 0.916, 0.144) if side > 0 else Vector3(-0.371, 0.912, 0.108)
	var thumb := Vector3(0.323, 0.994, 0.150) if side > 0 else Vector3(-0.342, 0.989, 0.121)
	var joints := [Vector3.ZERO, shoulder, elbow, wrist, wrist, knuckles, thumb]
	for i in joints.size():
		rig.add_bone(NAMES[i])
		var parent: int = PARENTS[i]
		rig.set_bone_parent(i, parent)
		var offset: Vector3 = joints[i] - joints[maxi(0, parent)]
		rig.set_bone_rest(i, Transform3D(Basis.IDENTITY, offset))
	rig.reset_bone_poses()
	arm.upper_rest = Basis(Quaternion((elbow - shoulder).normalized(), Vector3.DOWN))
	arm.lower_rest = Basis(Quaternion((wrist - elbow).normalized(), Vector3.DOWN))
	arm.palm = (knuckles - wrist) * 0.65
	arm.socket.name = "Palm"
	rig.add_child(arm.socket)
	var skin := rig.create_skin_from_rest_transforms()
	for prefix in ["Hand_", "Nails_", "Sleeve_"]:
		var part := model.find_child(prefix + label, true, false) as MeshInstance3D
		if not _meshes.has(part.mesh):
			_meshes[part.mesh] = _weight(part.mesh, prefix == "Sleeve_", thumb)
		part.reparent(rig, false)
		part.mesh = _meshes[part.mesh]
		part.skin = skin
		part.skeleton = ^".."


static func _weight(source: Mesh, cloth: bool, thumb: Vector3) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(vertices.size() * 4)
		weights.resize(vertices.size() * 4)
		for i in vertices.size():
			var p := vertices[i]
			var j := i * 4
			if cloth:
				# Pin the sleeve head beneath the mantle. The long back of the
				# bell cuff falls independently of the wrist and stays open.
				var anchor := smoothstep(1.49, 1.59, p.y)
				var lower := 1.0 - smoothstep(1.21, 1.42, p.y)
				var bell := 1.0 - smoothstep(1.03, 1.21, p.y)
				bones[j] = COLLAR
				bones[j + 1] = SHOULDER
				bones[j + 2] = ELBOW
				bones[j + 3] = CUFF
				weights[j] = anchor
				weights[j + 1] = 1.0 - anchor - lower
				weights[j + 2] = lower - bell
				weights[j + 3] = bell
			else:
				# Nails use the same weights as the adjacent skin. Keep the
				# opposable thumb out of the common finger curl.
				var hand := 1.0 - smoothstep(0.994, 1.081, p.y)
				var opposing := smoothstep(0.002, 0.038, absf(thumb.x) - absf(p.x) + 0.012)
				opposing *= smoothstep(0.89, 0.922, p.y) * (1.0 - smoothstep(0.955, 1.0, p.y))
				var curl := (1.0 - smoothstep(0.89, 0.941, p.y)) * (1.0 - opposing)
				bones[j] = ELBOW
				bones[j + 1] = WRIST
				bones[j + 2] = KNUCKLES
				bones[j + 3] = THUMB
				weights[j] = 1.0 - hand
				weights[j + 1] = hand * (1.0 - opposing - curl)
				weights[j + 2] = hand * curl
				weights[j + 3] = hand * opposing
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(surface, source.surface_get_material(surface))
	return result


func pose(clock: float, motion: Vector3, spell: StringName, charge: float,
		release: float, fall: float, hit: float, pitch: float) -> void:
	for arm in _arms:
		_animate(arm, clock, motion, spell, charge, release, fall, hit, pitch)


func _animate(arm: Limb, clock: float, motion: Vector3, spell: StringName,
		charge: float, release: float, fall: float, hit: float, pitch: float) -> void:
	var side := arm.side
	var drift := clampf(motion.z * 0.19, -1.0, 1.0)
	var bank := clampf(motion.x * side * 0.2, -1.0, 1.0)
	var glide := minf(1.0, motion.length() * 0.23)
	var wave := sin(clock * 1.58 + 0.61 * side)
	var ripple := sin(clock * 2.39 + 1.15 * side)
	# Absolute rotations from a vertical arm. The elbow leads the wrist at
	# the start of a glide, the sleeve tips lag behind both.
	var lift := 0.025 + 0.058 * wave - drift * 0.47
	var spread := 0.31 + 0.04 * ripple + 0.37 * glide - 0.18 * bank
	var reach := 0.39 + 0.08 * ripple - 0.59 * drift
	var inward := -0.07 + 0.07 * wave - 0.13 * glide
	var roll := 0.12 - 0.05 * ripple
	var bend := -0.09 + 0.08 * wave - 0.10 * drift
	var grip := 0.09 * ripple + 0.06 * glide

	# The gathering arc folds the elbow first. Drive through the last part
	# of the windup so the palm already points at the foe at projectile birth.
	var active := maxf(smoothstep(0.0, 0.64, charge), smoothstep(0.0, 0.44, release))
	var thrust := maxf(smoothstep(0.64, 1.0, charge), smoothstep(0.1, 0.72, release))
	var gather := active - thrust
	var elevation := clampf(pitch, -0.56, 0.58)
	var target_lift := 1.34 + elevation
	var target_reach := 1.68 + elevation
	var target_spread := 0.04
	var target_inward := 0.32
	var target_bend := 0.86
	var target_grip := -0.36
	var target_roll := 0.84
	match spell:
		&"spark_lance":
			# Right hand casts a straight line, left arm braces off axis.
			if side < 0:
				target_lift += 0.16
				target_inward = 0.49
				target_bend = 0.18
			else:
				target_lift -= 0.72
				target_reach -= 0.43
				target_inward = -0.28
				target_spread = 0.43
		&"ice_storm":
			# Lift the field into place with an outward, rising sweep.
			target_lift += 0.27 + side * 0.14
			target_reach += 0.32
			target_spread = 0.29
			target_inward = -0.21
			target_roll = -0.65
			target_bend = 0.24
		&"siphon":
			# Alternate small pulls of the wrists as the tether pulses.
			var pull := sin(clock * 5.1 + 0.81 * side)
			target_lift += 0.12 * pull - 0.13
			target_reach += 0.12 - 0.08 * pull
			target_inward = 0.17
			target_bend = 0.62 + 0.15 * pull
			target_grip = 0.09 - 0.38 * pull
			target_roll = 0.56
	lift = lift * (1.0 - active) + 0.54 * gather + target_lift * thrust
	spread = spread * (1.0 - active) + 0.36 * gather + target_spread * thrust
	reach = reach * (1.0 - active) + 1.94 * gather + target_reach * thrust
	inward = inward * (1.0 - active) + 0.63 * gather + target_inward * thrust
	roll = roll * (1.0 - active) - 0.52 * gather + target_roll * thrust
	bend = bend * (1.0 - active) + 0.16 * gather + target_bend * thrust
	grip = grip * (1.0 - active) + 0.22 * gather + target_grip * thrust

	lift = lerpf(lift - 0.38 * hit, -0.31, fall)
	reach = lerpf(reach + 0.24 * hit, 0.23, fall)
	spread = lerpf(spread + 0.23 * hit, 0.59, fall)
	inward = lerpf(inward + 0.21 * hit, -0.26, fall)
	bend = lerpf(bend - 0.31 * hit, -0.43, fall)
	grip = lerpf(grip + 0.24 * hit, 0.38, fall)
	roll = lerpf(roll, 0.0, fall)

	var rig := arm.rig
	var upper := Basis(Vector3.RIGHT, -lift) * Basis(Vector3.BACK, spread * side) * arm.upper_rest
	var aim := Basis(Vector3.UP, -inward * side) * Basis(Vector3.RIGHT, -reach)
	var lower := aim * arm.lower_rest
	var hand := aim * Basis(Vector3.RIGHT, -bend) * Basis(Vector3.UP, -roll * side) * arm.lower_rest
	rig.set_bone_pose_rotation(SHOULDER, upper.get_rotation_quaternion())
	rig.set_bone_pose_rotation(ELBOW, (upper.transposed() * lower).get_rotation_quaternion())
	rig.set_bone_pose_rotation(WRIST, (lower.transposed() * hand).get_rotation_quaternion())
	rig.set_bone_pose_rotation(KNUCKLES, Quaternion(Vector3(1, 0, -side).normalized(), grip))
	rig.set_bone_pose_rotation(THUMB, Quaternion(Vector3.UP, -side * grip * 0.68))
	# Fabric slides up the forearm when the caster raises its hands.
	var cuff := rig.get_bone_rest(CUFF).origin
	rig.set_bone_pose_position(CUFF, cuff * (1.0 - 0.39 * active * (1.0 - fall)))
	var sag := 0.31 * reach + 0.08 * ripple - 0.16 * drift
	rig.set_bone_pose_rotation(CUFF, Quaternion(Vector3.RIGHT, sag))
	var socket := rig.get_bone_global_pose(WRIST)
	socket.origin += hand * arm.palm
	arm.socket.transform = socket
