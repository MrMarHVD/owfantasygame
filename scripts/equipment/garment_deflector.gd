class_name GarmentDeflector
extends SkeletonModifier3D
## Keeps garment chains outside the wearer's body every frame (a position-based collision
## pass on the chain bones). Created by GarmentEquipper for garments whose chains have
## `bone_samples`; runs after the garment's GarmentPhysics (sibling order).
##
## Every chain bone swings about one hinge: the axis across the garment at the bone's head
## (perpendicular to the bone and to the garment's outward normal), like a leather tab
## hinged under a belt or a cape column folding at a joint. Root first, each bone starts
## from a base swing (KINEMATIC chains: last frame's, easing back at `stiffness` 1/s toward
## hanging, leaning toward gravity by `gravity`, the root also turning with `follow_bone`
## by `follow`; SPRING chains: where the spring step put it) and is lifted outward just far enough that all its sample points clear every
## collider (capsules and spheres grown by the chain's `radius`). Lifting only ever opens
## the garment away from the body, so a limb can push a tab or cape column up and aside but
## never drag it through to the body side, however fast it moves. Children inherit the
## lifted joint position and get their own clearance check.

## Lift search: step size and limit (radians), then bisection steps for the minimum. When
## no swing up to MAX_LIFT clears the samples (a point pinned near the hinge, deep in a
## hip crease), the swing with the least penetration is used instead.
const LIFT_STEP := deg_to_rad(6.0)
const MAX_LIFT := deg_to_rad(110.0)
## Bones further down a chain bend less against their parent (leather and wool are stiff
## enough not to fold back on themselves).
const MAX_BEND := deg_to_rad(50.0)
const BISECTIONS := 4
## How far gravity may swing a kinematic bone toward the body (radians).
const MAX_INWARD := deg_to_rad(20.0)

var garment: GarmentDef
## Per chain: {chain, bones: PackedInt32Array, swing: PackedFloat32Array (KINEMATIC state)}.
var _chains: Array[Dictionary] = []
var _colliders := {}  # collider name -> GarmentCollider
var _layer_colliders: Array[GarmentCollider] = []
var _has_state := false


func setup(garment_def: GarmentDef) -> void:
	garment = garment_def
	name = "%sDeflector" % String(garment.garment_id).to_pascal_case()
	for collider in garment.colliders:
		_colliders[collider.collider_name] = collider


## Colliders of garments worn underneath (see GarmentEquipper.refresh_layer_colliders).
func set_layer_colliders(colliders: Array[GarmentCollider]) -> void:
	_layer_colliders = colliders


## Forget the kinematic chains' motion (after a teleport or re-equip).
func reset_motion() -> void:
	_has_state = false


func _resolve(skeleton: Skeleton3D) -> void:
	_chains.clear()
	for chain in garment.chains:
		if chain.bone_samples.is_empty():
			continue
		var bones := PackedInt32Array()
		var bone := skeleton.find_bone(chain.end_bone)
		var root := skeleton.find_bone(chain.root_bone)
		while bone != -1:
			bones.insert(0, bone)
			if bone == root:
				break
			bone = skeleton.get_bone_parent(bone)
		if bones.is_empty() or bones[0] != root:
			push_error("GarmentDeflector: chain %s..%s not found" % [chain.root_bone, chain.end_bone])
			continue
		# Hinge axis per bone, in the bone's own rest space: across the garment.
		var hinges := PackedVector3Array()
		var outward := chain.outward
		for k in bones.size():
			if k > 0:
				outward = (skeleton.get_bone_rest(bones[k]).basis.inverse() * outward).normalized()
			var hinge := Vector3.UP.cross(outward)
			hinges.append(hinge.normalized() if hinge.length() > 1e-5 else Vector3.RIGHT)
		var swing := PackedFloat32Array()
		swing.resize(bones.size())
		var follow := skeleton.find_bone(chain.follow_bone) if chain.follow > 0.0 else -1
		_chains.append({"chain": chain, "bones": bones, "hinges": hinges, "swing": swing, "follow": follow})


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or garment == null:
		return
	if _chains.is_empty():
		_resolve(skeleton)
	var shapes := _collider_shapes(skeleton)
	for entry in _chains:
		_solve(skeleton, entry, shapes, delta)
	_has_state = true


## Collider name -> {a, b, radius} in skeleton space (a == b for spheres).
func _collider_shapes(skeleton: Skeleton3D) -> Dictionary:
	var shapes := {}
	for collider: GarmentCollider in _colliders.values() + _layer_colliders:
		var bone := skeleton.find_bone(collider.bone)
		if bone == -1:
			continue
		var frame := skeleton.get_bone_global_pose(bone) * Transform3D(Basis(collider.rotation_offset), collider.position_offset)
		var half := maxf(collider.height * 0.5 - collider.radius, 0.0)
		var axis := frame.basis.y.normalized() * half
		shapes[collider.collider_name] = {"a": frame.origin - axis, "b": frame.origin + axis, "radius": collider.radius}
	return shapes


func _solve(skeleton: Skeleton3D, entry: Dictionary, shapes: Dictionary, delta: float) -> void:
	var chain: GarmentChain = entry["chain"]
	var bones: PackedInt32Array = entry["bones"]
	var hinges: PackedVector3Array = entry["hinges"]
	var swing: PackedFloat32Array = entry["swing"]
	var kinematic := chain.mode == GarmentChain.Mode.KINEMATIC
	var names: Array = Array(chain.collider_names)
	for collider in _layer_colliders:
		names.append(collider.collider_name)
	var parent := skeleton.get_bone_parent(bones[0])
	var parent_global := skeleton.get_bone_global_pose(parent) if parent != -1 else Transform3D.IDENTITY
	var spring_basis := parent_global.basis
	var fall := 1.0 - exp(-chain.stiffness * delta)
	for k in bones.size():
		var bone := bones[k]
		var rest := skeleton.get_bone_rest(bone)
		var hinge := hinges[k]
		var base: Basis  # local rotation (relative to the parent) before the lift
		var angle := 0.0
		if kinematic:
			base = rest.basis
			if k == 0 and entry["follow"] != -1:
				base = Basis(_follow_rotation(skeleton, entry["follow"], parent, parent_global, chain.follow)) * rest.basis
			var target := 0.0
			if chain.gravity > 0.0:
				# The root is constrained at the waist. The free ends need the
				# full bend range to settle back onto a raised thigh.
				var inward := MAX_INWARD if k == 0 else MAX_BEND
				target = clampf(_gravity_swing(skeleton, bone, parent_global.basis * rest.basis, hinge) * chain.gravity, -inward, MAX_LIFT)
			angle = lerpf(swing[k], target, fall) if _has_state else target
		else:
			# Preserve the spring's skeleton-space direction. Inheriting a
			# shoulder lift down the entire chain makes a small arm contact
			# snap the hem back and forth. Each segment still clears the body.
			spring_basis *= Basis(skeleton.get_bone_pose_rotation(bone))
			base = parent_global.basis.inverse() * spring_basis
		var origin := parent_global * rest.origin
		var frame := parent_global.basis * base
		if k < chain.bone_samples.size():
			angle = _lift(frame, origin, hinge, angle, MAX_LIFT if k == 0 else MAX_BEND, chain.bone_samples[k], names, shapes, chain.radius)
		swing[k] = angle
		var local_basis := base * Basis(hinge, angle)
		skeleton.set_bone_pose_rotation(bone, local_basis.get_rotation_quaternion())
		parent_global = Transform3D(parent_global.basis * local_basis, origin)


## Share `amount` of `follow`'s rotation relative to `parent` (the chain root's parent),
## expressed in the parent's frame.
func _follow_rotation(skeleton: Skeleton3D, follow: int, parent: int, parent_global: Transform3D, amount: float) -> Quaternion:
	var posed := parent_global.basis.inverse() * skeleton.get_bone_global_pose(follow).basis
	var rested := skeleton.get_bone_global_rest(parent).basis.inverse() * skeleton.get_bone_global_rest(follow).basis
	var relative := (posed * rested.inverse()).get_rotation_quaternion()
	return Quaternion.IDENTITY.slerp(relative, amount)


## Swing about the hinge (radians) that would bring the bone from its posed direction to the
## direction it has on an upright wearer, i.e. hanging as gravity wants it.
func _gravity_swing(skeleton: Skeleton3D, bone: int, posed: Basis, hinge: Vector3) -> float:
	var axis := (posed * hinge).normalized()
	var current := posed.y.normalized()
	var upright := skeleton.get_bone_global_rest(bone).basis.y.normalized()
	upright = (upright - axis * upright.dot(axis)).normalized()
	return current.signed_angle_to(upright, axis)


## Smallest swing >= `start` (up to `limit`) about `hinge` (bone space) that keeps every
## sample outside the colliders near the bone.
func _lift(frame: Basis, origin: Vector3, hinge: Vector3, start: float, limit: float, samples: PackedVector3Array, names: Array, shapes: Dictionary, margin: float) -> float:
	var reach := 0.0
	for sample in samples:
		reach = maxf(reach, sample.length())
	var near: Array = []
	for collider_name in names:
		if not shapes.has(collider_name):
			continue
		var shape: Dictionary = shapes[collider_name]
		var distance := origin.distance_to(Geometry3D.get_closest_point_to_segment(origin, shape["a"], shape["b"]))
		if distance < reach + float(shape["radius"]) + margin:
			near.append(shape)
	if near.is_empty():
		return start
	var depth := _depth(frame, origin, hinge, start, samples, near, margin)
	if depth <= 0.0:
		return start
	var best := start
	var best_depth := depth
	var low := start
	var high := start + LIFT_STEP
	while high <= limit:
		depth = _depth(frame, origin, hinge, high, samples, near, margin)
		if depth <= 0.0:
			break
		if depth < best_depth:
			best = high
			best_depth = depth
		low = high
		high += LIFT_STEP
	if high > limit:
		return best
	for i in BISECTIONS:
		var middle := (low + high) * 0.5
		if _depth(frame, origin, hinge, middle, samples, near, margin) <= 0.0:
			high = middle
		else:
			low = middle
	return high


## Deepest penetration (metres, <= 0 when clear) of the samples into the colliders at a swing.
func _depth(frame: Basis, origin: Vector3, hinge: Vector3, angle: float, samples: PackedVector3Array, near: Array, margin: float) -> float:
	var basis := frame * Basis(hinge, angle)
	var deepest := -1.0
	for sample in samples:
		var point := origin + basis * sample
		for shape in near:
			var closest := Geometry3D.get_closest_point_to_segment(point, shape["a"], shape["b"])
			var reach: float = shape["radius"] + margin
			deepest = maxf(deepest, reach - point.distance_to(closest))
	return deepest
