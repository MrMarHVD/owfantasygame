class_name AnimalFall
extends RefCounted
## Reduced-coordinate ragdoll for +Z quadruped rigs. The body moves in the
## animal's terrain-aligned frame. Hips, knees and neck retain the rig's exact
## segment lengths. Direct height samples also work outside physics chunks.

const DURATION := 2.0
const STEP := 1.0 / 120.0

# Barrel radius, half wheelbase, hoof radius, head radius, muzzle sphere (xyz,r).
const PROFILES := {
	&"CattleRig": [.414, .57, .081, .195, Vector4(0, -.30, .30, .12)],
	&"HorseRig": [.393, .56, .09, .166, Vector4(0, -.40, .21, .11)],
	&"EweRig": [.286, .31, .038, .132, Vector4(0, -.16, .21, .074)],
	&"WolfRig": [.198, .27, .046, .129, Vector4(0, -.017, .20, .068)],
}

class Leg:
	var hip: int
	var knee: int
	var foot := -1
	var offset: Vector3
	var end: Vector3
	var sign_pitch: float
	var angles: Vector3  # Hip pitch, knee flexion and hip abduction.
	var rate := Vector3.ZERO
	var rest_bend: float
	var rest_swing: float
	var flexion: float

	func _init(rig: Skeleton3D, upper: int, rng: RandomNumberGenerator) -> void:
		hip = upper
		knee = rig.get_bone_children(hip)[0]
		var front := rig.get_bone_rest(hip).origin.z > 0
		offset = rig.get_bone_rest(knee).origin
		end = Vector3(0, -rig.get_bone_global_rest(knee).origin.y, .04 if front else .08)
		sign_pitch = 1.0 if front else -1.0
		flexion = rng.randf_range(1.63, 1.97)
		# Canine elbows and stifles bend opposite to ungulate knees and hocks.
		if not rig.get_bone_children(knee).is_empty():
			foot = rig.get_bone_children(knee)[0]
			end = rig.get_bone_rest(foot).origin + Vector3(0, -rig.get_bone_global_rest(foot).origin.y, .045)
			sign_pitch *= -1.0
			flexion *= .69
		angles = Vector3(rig.get_bone_pose_rotation(hip).get_euler().x,
				rig.get_bone_pose_rotation(knee).get_euler().x, 0)
		rest_bend = flexion * rng.randf_range(.33, .77)
		rest_swing = angles.x * .27 + rng.randf_range(-.24, .24)


var _rig: Skeleton3D
var _terrain: bool
var _profile: Array
var _body: int
var _neck: int
var _head: int
var _tail: int
var _legs: Array[Leg] = []
var _height: float
var _side: float
var _roll_rest: float
var _time := 0.0
var _velocity: Vector3
var _spin: Vector3
var _rotation := Vector3.ZERO
var _neck_angles: Vector3
var _head_angles: Vector3
var _neck_speed := Vector3.ZERO
var _head_speed := Vector3.ZERO
var _neck_rest: float
var _tail_rest: Quaternion


func _init(rig: Skeleton3D, seed_value: int, velocity: Vector3, terrain: bool) -> void:
	_rig = rig
	_terrain = terrain
	_profile = PROFILES[rig.get_parent().name]
	_body = rig.find_bone("Body")
	_neck = rig.find_bone("Neck")
	_head = rig.find_bone("Head")
	_tail = rig.find_bone("Tail")
	_height = rig.get_bone_rest(_body).origin.y
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, rig.get_bone_pose(_body).origin])
	_side = 1.0 if rng.randf() > .5 else -1.0
	_roll_rest = rng.randf_range(1.43, 1.68)
	_velocity = velocity
	_spin = Vector3(rng.randf_range(.18, .63), rng.randf_range(-.25, .25), rng.randf_range(.67, 1.15))
	_neck_angles = rig.get_bone_pose_rotation(_neck).get_euler()
	_head_angles = rig.get_bone_pose_rotation(_head).get_euler()
	_neck_rest = rng.randf_range(.35, .76) + _neck_angles.x * .33
	_tail_rest = rig.get_bone_pose_rotation(_tail)
	for bone in rig.get_bone_children(_body):
		if bone != _neck and bone != _tail:
			_legs.append(Leg.new(rig, bone, rng))


func strike(point: Vector3, direction: Vector3) -> void:
	if absf(direction.x) > .12:
		_side = signf(direction.x)
	var impulse := direction * (.39 / _height)
	_velocity += impulse
	var torque := (point - _rig.get_bone_pose_position(_body)).cross(impulse)
	_spin.y += clampf(torque.y * 1.6 / _height, -.81, .81)
	_spin.z += absf(direction.x) * .55
	_spin.x += clampf(point.z / _height * .38, -.7, .7)


func advance(delta: float) -> void:
	while delta > .000001 and _time < DURATION:
		var dt := minf(delta, STEP)
		_time += dt
		delta -= dt
		_move_body(dt)
		var body := _rig.get_bone_pose(_body)
		for leg in _legs:
			_move_leg(leg, body, dt)
		_move_head(body, dt)
		# The tail trails the turn and hangs downhill on the resting flank.
		_rig.set_bone_pose_rotation(_tail, _tail_rest.slerp(
				Quaternion(Vector3.BACK, _side * .26), smoothstep(.08, .83, _time)))


func _floor(point: Vector3) -> float:
	if not _terrain:
		return 0.0
	var world := _rig.to_global(point)
	return point.y + (WorldGen.get_height(world.x, world.z) - world.y) / _rig.global_basis.y.y


func _move_body(dt: float) -> void:
	var position := _rig.get_bone_pose_position(_body)
	var radius: float = _profile[0]
	var axle: float = _profile[1]
	var contact := smoothstep(.0, .13, _time) * (1.0 - smoothstep(radius, radius + .14, position.y))
	# Initially the legs still take part of the load. Once they buckle the
	# chest accelerates freely and starts rolling over the folded near limbs.
	var gravity := _rig.global_basis.inverse() * Vector3.DOWN * 9.81
	_velocity += gravity * dt * lerpf(.55, 1.0, smoothstep(.03, .28, _time))
	_velocity.x = move_toward(_velocity.x, 0.0, contact * dt * 13.0)
	_velocity.z = move_toward(_velocity.z, 0.0, contact * dt * 13.0)
	_spin.y *= exp(-dt * (1.0 + 13.0 * contact))
	_spin.x *= exp(-dt * 2.2)
	var load := smoothstep(.78, 1.38, _rotation.z)
	_spin.z += lerpf(8.7 / _height, (_roll_rest - _rotation.z) * 146.0 - _spin.z * 15.5, load) * dt
	_rotation += _spin * dt
	position += _velocity * dt
	var yaw := Basis(Vector3.UP, _rotation.y)
	var reach := yaw.z * axle
	var fore := _floor(position + reach)
	var hind := _floor(position - reach)
	var tilt := atan2(hind - fore, 2 * axle)
	var min_y := radius + .5 * (fore + hind) + axle * absf(sin(_rotation.x - tilt))
	if position.y <= min_y:
		position.y = min_y
		if _velocity.y < -1.0:
			_spin.x -= (_rotation.x - tilt) * 12.0
			_neck_speed.x += 2.4
		_velocity.y = maxf(0, -_velocity.y * .12)
	_spin.x += contact * ((tilt - _rotation.x) * 290.0 - _spin.x * 17.0) * dt
	var basis := yaw * Basis(Vector3.RIGHT, _rotation.x) * Basis(Vector3.BACK, -_rotation.z * _side)
	_rig.set_bone_pose(_body, Transform3D(basis, position))


func _move_leg(leg: Leg, body: Transform3D, dt: float) -> void:
	var anchor := _rig.get_bone_pose_position(leg.hip).lerp(
			_rig.get_bone_rest(leg.hip).origin, 1.0 - exp(-dt * 8.0))
	_rig.set_bone_pose_position(leg.hip, anchor)
	var hip := body * anchor
	var near_side := signf(anchor.x) == _side
	var settle := smoothstep(.7, 1.52, _rotation.z)
	var bend := lerpf(leg.flexion, leg.rest_bend, settle) * leg.sign_pitch
	var splay := _side * (.2 if near_side else .58)
	var target := Vector3(leg.rest_swing - .52 * bend, bend, splay * settle)
	var stiffness := lerpf(179.0 if near_side else 110.0, 68.0, settle)
	leg.rate += ((target - leg.angles) * stiffness - leg.rate * sqrt(stiffness) * 1.45) * dt
	leg.angles += leg.rate * dt

	# Project a hoof contact onto its available hinge axes. The lever arm
	# around each axis gives the vertical motion per radian. As the animal
	# rolls onto its flank, abduction replaces flexion for ground clearance.
	var radius: float = _profile[2]
	var end := leg.end + Vector3.UP * radius
	for iteration in 3:
		var hip_frame := body.basis * Basis(Vector3.BACK, leg.angles.z)
		var thigh := hip_frame * Basis(Vector3.RIGHT, leg.angles.x)
		var knee := hip + thigh * leg.offset
		var hoof := knee + thigh * Basis(Vector3.RIGHT, leg.angles.y) * end
		var depth := _floor(hoof) + radius - hoof.y
		var joint_depth := _floor(knee) + radius - knee.y
		if maxf(depth, joint_depth) < .001:
			break
		var point := hoof if depth > joint_depth else knee
		var jacobian := Vector3(hip_frame.x.cross(point - hip).y,
				hip_frame.x.cross(point - knee).y, body.basis.z.cross(point - hip).y)
		var correction := jacobian * maxf(depth, joint_depth) / maxf(.009, jacobian.length_squared())
		leg.angles += correction.limit_length(.18)
		leg.angles.z = clampf(leg.angles.z, -.69, .69)
		leg.angles.y = leg.sign_pitch * clampf(leg.sign_pitch * leg.angles.y, 0, 2.18)
	_rig.set_bone_pose_rotation(leg.hip, Quaternion(Vector3.BACK, leg.angles.z) * Quaternion(Vector3.RIGHT, leg.angles.x))
	_rig.set_bone_pose_rotation(leg.knee, Quaternion(Vector3.RIGHT, leg.angles.y))
	if leg.foot >= 0:
		var angle := _rig.get_bone_pose_rotation(leg.foot).get_euler().x
		_rig.set_bone_pose_rotation(leg.foot, Quaternion(Vector3.RIGHT,
				lerpf(angle, -.52 * leg.angles.y, 1.0 - exp(-dt * 8.0))))


func _move_head(body: Transform3D, dt: float) -> void:
	var lean := _side * sin(_rotation.z)
	var horns := _rig.get_parent().name == &"CattleRig"
	var target := Vector3(_neck_rest, lean * .55, 0)
	_neck_speed += ((target - _neck_angles) * 39.0 - _neck_speed * 7.5) * dt
	_neck_angles += _neck_speed * dt
	var nod := Vector3(-.4 * _neck_angles.x, 0, lean * (.51 if horns else .12))
	_head_speed += ((nod - _head_angles) * 43.0 - _head_speed * 6.8) * dt
	_head_angles += _head_speed * dt
	var muzzle: Vector4 = _profile[4]
	var anchor := body * _rig.get_bone_rest(_neck).origin
	for iteration in 3:
		var neck := body.basis * Basis.from_euler(_neck_angles)
		var head := Transform3D(neck * Basis.from_euler(_head_angles), anchor + neck * _rig.get_bone_rest(_head).origin)
		var nose := head * Vector3(muzzle.x, muzzle.y, muzzle.z)
		var depth := _floor(nose) + muzzle.w - nose.y
		var cheek: float = _floor(head.origin) + _profile[3] - head.origin.y
		var point := nose if depth > cheek else head.origin
		depth = maxf(depth, cheek)
		if horns:
			var horn := head * Vector3(.439 * _side, .424, .113)
			var tip := _floor(horn) - horn.y
			if tip > depth:
				point = horn
				depth = tip
		if depth < .001:
			break
		var normal := Vector3(neck.x.cross(point - anchor).y, body.basis.y.cross(point - anchor).y, 0)
		_neck_angles += (normal * depth / maxf(.01, normal.length_squared())).limit_length(.13)
		_neck_speed = _neck_speed.slide(normal.normalized())
	_rig.set_bone_pose_rotation(_neck, Quaternion.from_euler(_neck_angles))
	_rig.set_bone_pose_rotation(_head, Quaternion.from_euler(_head_angles))
