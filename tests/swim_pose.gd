extends SceneTree
## Exercise the live player skeleton and both sides of the water transition.
## godot --headless --fixed-fps 60 -s res://tests/swim_pose.gd

const DT := 1.0 / 60
var _failed := false
var _rig: Skeleton3D
var _animator: PlayerAnimator


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	var player: CharacterBody3D = load("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	_animator = player.animator
	_rig = player.model.skeleton
	for frame in 4:
		await process_frame
	for eyes in [false, true]:
		player.set_first_person(eyes)
		player._update_camera(1)
		for velocity in [Vector3.ZERO, Vector3.BACK * 2.3, Vector3.BACK * 3.45, Vector3.LEFT * 2.3, Vector3.FORWARD * 2.3]:
			_verify(velocity, eyes, player.camera)
		await _shore(eyes)
	player.queue_free()
	await process_frame
	print("Swim poses ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)


func _bone(bone: String) -> Transform3D:
	return _rig.get_bone_global_pose(_rig.find_bone(bone))


func _shore(eyes: bool) -> void:
	# Step onto a shelf, lose footing, then reach firm ground.
	for frames in [6, 36]:
		for i in 45:
			_animator.update_swim(DT, Vector3.BACK * 2.3, eyes)
		var previous := _bone("LeftFoot").origin
		var step := 0.0
		for i in frames:
			_animator.update_state(DT, 2.3, false, false, 0)
			await process_frame
			var foot := _bone("LeftFoot").origin
			step = maxf(step, foot.distance_to(previous))
			previous = foot
		_check(step < .23, "Gait snapped on leaving water (%f m)" % step)
	_check(_animator.active and _animator._swim == null, "Land gait failed to resume")
	_check(_bone("Hips").origin.y < 1.05, "Pelvis remains suspended on land")


func _verify(velocity: Vector3, eyes: bool, camera: Camera3D) -> void:
	var bounds := {}
	var last := {}
	var visible := 0
	var peak := 0.0
	var toe_speed := 0.0
	var previous := _bone("LeftToes").origin
	var split := 0.0
	var label := "%s, first person %s" % [velocity, eyes]
	for frame in 210:
		_animator.update_swim(DT, velocity, eyes)
		for bone in PlayerRig.BONE_ORDER:
			var pose := _bone(bone)
			var rotation := pose.basis.get_rotation_quaternion()
			if last.has(bone):
				peak = maxf(peak, rad_to_deg(rotation.angle_to(last[bone])))
			last[bone] = rotation
			if frame >= 48:
				bounds[bone] = bounds.get(bone, AABB(pose.origin, Vector3.ZERO)).expand(pose.origin)
		var toes := _bone("LeftToes").origin
		toe_speed = maxf(toe_speed, toes.distance_to(previous) / DT)
		previous = toes
		if frame < 48:
			continue
		var hand := _bone("LeftHand").origin
		if camera.is_position_in_frustum(_rig.to_global(hand)):
			visible += 1
		split = maxf(split, absf(_bone("LeftFoot").origin.z - _bone("RightFoot").origin.z))
	_check(toe_speed < 8.0, label + " sudden leg acceleration (%f m/s)" % toe_speed)
	_check(peak < 14, label + " snapped joint (%f degrees)" % peak)
	_check(bounds.Head.position.y > 1.5 and bounds.Head.end.y < 1.63, label + " head bob outside surface band")
	_check(bounds.LeftHand.size.x > .29, label + " missing outsweep")
	_check(visible > 25, label + " wrist never reaches camera")
	if velocity.z > 0:
		_check(bounds.LeftFoot.end.z < -.93, label + " poor leg extension")
		_check(bounds.LeftFoot.size.x > .28 and bounds.LeftFoot.size.z > .3, label + " missing whip kick")
		_check(bounds.LeftHand.size.z > .3, label + " missing pull and glide")
	else:
		_check(split > .42, label + " missing alternating tread")
	_check(not _animator.active, "Land gait must be suspended during the stroke")
	print(label, " peak turn ", snappedf(peak, .1), " wrist in view ", visible, "/162")
