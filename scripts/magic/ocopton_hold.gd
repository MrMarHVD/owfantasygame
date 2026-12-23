class_name OcoptonHold
extends Node
## One controller per victim. Sources renew their own holds, so a breaking
## lightning link cannot drop a captive still supported by Mass Wither.

const PATH := ^"OcoptonHold"
const HEIGHT := 1.45
const RISE_TIME := .55


class Grip:
	var source: Node
	var kind: StringName
	var remaining: float
	var dispellable: bool


var _grips: Array[Grip] = []
var _body: CharacterBody3D
var _fighter: Combatant
var _moving := false
var _animator: AnimationTree
var _playing := false
var _pose: CaptivePose
var _model: Node3D
var _rest: Basis
var _time := 0.0
var _phase := 0.0
var _lift := 0.0
var _origin_y := 0.0
var _suspended := false


static func apply(body: CharacterBody3D, owner_node: Node, kind: StringName, duration: float) -> OcoptonHold:
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion() \
			or not is_instance_valid(owner_node) or not owner_node.is_inside_tree() \
			or owner_node.is_queued_for_deletion() or duration <= 0.0:
		return null
	var fighter := body.get_node_or_null("Combatant") as Combatant
	if fighter and fighter.action == &"death":
		return null
	var hold := body.get_node_or_null(PATH) as OcoptonHold
	if not hold:
		hold = OcoptonHold.new()
		hold.name = "OcoptonHold"
		hold._fighter = fighter
		body.add_child(hold)
	for grip in hold._grips:
		if grip.source == owner_node and grip.kind == kind:
			grip.remaining = duration
			return hold
	var grip := Grip.new()
	grip.source = owner_node
	grip.kind = kind
	grip.remaining = duration
	grip.dispellable = kind == &"shock" and fighter and fighter.sheet and fighter.sheet.tags.has_tag(&"shocked")
	hold._grips.append(grip)
	return hold


static func release(body: CharacterBody3D, owner_node: Node, kind: StringName) -> void:
	if not is_instance_valid(body):
		return
	var hold := body.get_node_or_null(PATH) as OcoptonHold
	if hold:
		for grip in hold._grips:
			if grip.source == owner_node and grip.kind == kind:
				hold._grips.erase(grip)
				if hold._grips.is_empty():
					hold._finish()
				return


static func held(body: CharacterBody3D) -> bool:
	return is_instance_valid(body) and body.has_node(PATH)


func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	# Captives caught by the same cast struggle out of phase.
	_phase = float(hash(_body.global_position.snappedf(.1)) & 255) * TAU / 256.0
	# Stop only the controller. Damage ticks, camera, equipment, living
	# effects and the death callback must all keep running.
	_moving = _body.is_physics_processing()
	_body.set_physics_process(false)
	_body.velocity = Vector3.ZERO
	if _fighter and _fighter.sheet:
		_fighter.cancel_action()
		_fighter._change(&"restrained")
		_fighter.impact.connect(_on_impact)
	_clear_input()
	if _body.has_method("_interrupt"):
		_body._interrupt()
	_model = _body.get_node_or_null("Model")
	_animator = _body.get_node_or_null("Model/AnimationTree")
	var rig := _body.get_node_or_null("Model/Skeleton3D") as Skeleton3D
	if rig and rig.find_bone("UpperChest") >= 0 and rig.find_bone("LeftUpperArm") >= 0:
		if _animator:
			_playing = _animator.active
			_animator.active = false
		_pose = CaptivePose.new(rig, _phase)
	elif _model:
		_rest = _model.basis


func _clear_input() -> void:
	var bow := _body.get("bow") as BowHands
	if bow:
		bow.cancel()
	var spells := _body.get("spells") as SpellHands
	if spells:
		spells.cancel_input()
		spells._interrupt()
	if "_attack_pressed" in _body:
		_body._attack_pressed = false
		_body._heavy_pressed = false


func _on_impact(kind: StringName) -> void:
	if kind == &"death":
		_finish()


func _finish() -> void:
	# Detach now so a second source can take over on the same tick.
	get_parent().remove_child(self)
	queue_free()


func _exit_tree() -> void:
	if not is_instance_valid(_body):
		return
	_body.set_physics_process(_moving)
	if is_instance_valid(_fighter) and _fighter.impact.is_connected(_on_impact):
		_fighter.impact.disconnect(_on_impact)
		if _fighter.action == &"death":
			# The ragdoll or dust effect inherits the final suspended pose.
			return
		if _fighter.action == &"restrained":
			_fighter.cancel_action()
	_clear_input()
	if _pose:
		_pose.restore()
		if is_instance_valid(_animator):
			_animator.active = _playing
	elif is_instance_valid(_model):
		_model.basis = _rest


func _physics_process(delta: float) -> void:
	var wither := false
	var shock := false
	for index in range(_grips.size() - 1, -1, -1):
		var grip := _grips[index]
		grip.remaining -= delta
		if grip.remaining <= .00001 or not is_instance_valid(grip.source) or not grip.source.is_inside_tree() \
				or grip.source.is_queued_for_deletion() \
				or (grip.dispellable and not _fighter.sheet.tags.has_tag(&"shocked")):
			_grips.remove_at(index)
			continue
		wither = wither or grip.kind == &"wither"
		shock = shock or grip.kind == &"shock"
	if _grips.is_empty() or (_fighter and _fighter.action == &"death"):
		_finish()
		return
	_time += delta
	if wither:
		if not _suspended:
			_lift = 0.0
			_origin_y = _body.global_position.y
		_lift += delta
		var y := _origin_y + HEIGHT * smoothstep(0.0, RISE_TIME, _lift)
		y += .045 * sin(_lift * 3.8 + _phase) * smoothstep(RISE_TIME, 1.0, _lift)
		# Sweep the actual collision shape. Low ceilings limit the lift.
		_body.move_and_collide(Vector3.UP * (y - _body.global_position.y))
		_body.velocity = Vector3.ZERO
	elif _lift > 0.0 or (_moving and not _body.is_on_floor()):
		# If a second restraint outlasts the circle, drop under gravity.
		_body.velocity += _body.get_gravity() * delta
		_body.move_and_slide()
		if _body.is_on_floor():
			_lift = 0.0
	_suspended = wither
	var pulse := 0.0
	if shock:
		var surge := pow(.5 + .5 * sin(18.0 * _time), 2.0)
		pulse = sin(68.0 * _time + _phase + 1.3 * sin(29.0 * _time)) * (.42 + .58 * surge)
	if _pose:
		_pose.advance(delta, _time, wither, shock, pulse)
	elif _model:
		_model.basis = Basis(Vector3.RIGHT, .06 * pulse - (.18 if wither else .0)) * _rest


class CaptivePose extends HumanoidPose:
	var _start: Array[Transform3D] = []
	var _rise := 0.0
	var _offset: float

	func _init(rig: Skeleton3D, phase: float) -> void:
		super(rig)
		_offset = phase
		for i in rig.get_bone_count():
			_start.append(rig.get_bone_pose(i))

	func restore() -> void:
		if is_instance_valid(_rig):
			for i in _start.size():
				_rig.set_bone_pose(i, _start[i])

	func advance(delta: float, t: float, wither: bool, shock: bool, pulse: float) -> void:
		_rise = move_toward(_rise, 1.0 if wither else 0.0, delta * 2.7)
		var lift := smoothstep(0, 1, _rise)
		var effort := sin(t * 7.8 + _offset + sin(t * 2.3))
		var twist := (.07 + .04 * effort) * sin(5.0 * t + _offset) * (1.0 - lift)
		# Rebuild from rest, never from the preceding spasm. Retain any
		# grip, weapon socket and other bones outside the shared rig.
		for bone in PlayerRig.BONE_ORDER:
			var idx := _rig.find_bone(bone)
			if idx >= 0:
				_rig.reset_bone_pose(idx)
		var curl := lerpf(-.16 if shock else .26 + .12 * effort, -.38, lift) + .14 * pulse
		_tilt("Spine", curl * .34, twist, .036 * pulse)
		_tilt("Chest", curl * .45, twist * .6, .053 * pulse)
		_tilt("Neck", curl * .96, -twist, .14 * pulse)
		_tilt("Head", curl * .6, -.12 * effort, -.04 + .12 * pulse)
		for side in ["Left", "Right"]:
			var sign_x := 1.0 if side == "Left" else -1.0
			var tension := effort * sign_x
			var spread := lerpf(.4 if shock else .19, .94, lift)
			var elbow := lerpf(-.93, -.18 + .09 * sign_x, lift) + .19 * pulse
			_point(side + "UpperArm", Vector3(spread * sign_x, elbow, -.17 + tension * .06))
			var wrist := Vector3(-sign_x * .35, .79 if shock else .44, .82)
			wrist = wrist.lerp(Vector3(.80 * sign_x, .22 + .17 * tension, .37), lift)
			wrist.y += .31 * pulse + .18 * tension
			_point(side + "LowerArm", wrist)
			_tilt(side + "Hand", -.24 + .27 * pulse, .12 * tension, sign_x * .1)
			# Legs trail with bent knees, one thigh lifted ahead of the
			# other. Keep the ankles under the hips on grounded victims.
			var knee := (.38 + .21 * sign_x + .12 * tension) * lift + .09 * pulse
			_point(side + "UpperLeg", Vector3(sign_x * (.12 + .1 * lift), -1, .08 + knee))
			_point(side + "LowerLeg", Vector3(.04 * sign_x, -1, -.085 - .62 * knee))
			_point(side + "Foot", Vector3(.12 * sign_x, -.37 - .82 * lift, 1))
		var amount := smoothstep(0, .17, t)
		if amount < 1.0:
			for i in _start.size():
				_rig.set_bone_pose(i, _start[i].interpolate_with(_rig.get_bone_pose(i), amount))

	func _tilt(bone: String, pitch: float, yaw: float, roll: float) -> void:
		var idx := _rig.find_bone(bone)
		var pose := _rig.get_bone_pose(idx)
		pose.basis = Basis.from_euler(Vector3(pitch, yaw, roll)) * pose.basis
		_rig.set_bone_pose(idx, pose)
