extends SceneTree
## Sample solved bones and the real strike clock at 120 Hz.
## godot --headless --path . -s res://tests/sword_kinematics.gd

const DT := 1.0 / 120
var model: Node3D
var rig: Skeleton3D
var opponent := Node3D.new()
var failed := false
var stretch := 0.0
var slip := 0.0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func run() -> void:
	model = load("res://scenes/player/player_model.tscn").instantiate()
	root.add_child(model)
	rig = model.get_node("Skeleton3D")
	root.add_child(opponent)
	for move in [Combatant.HEAVY, Combatant.SPIN, Combatant.PLUNGE, Combatant.RUNNING_CUT]:
		for height in [-.8, 0.0, .8]:
			sample_strike(move, height, false)
		sample_strike(move, 0.0, true)
	check_link(false)
	check_link(true)
	check_interruption()
	print("Wrist stretch ", stretch, " m, hilt separation ", slip, " m")
	check(stretch < .001 and slip < .001, "Hands must share one reachable hilt")
	opponent.free()
	model.free()
	quit(1 if failed else 0)


func bone(part: String) -> Transform3D:
	return rig.get_bone_global_pose(rig.find_bone(part))


func check_hands(pose: LongswordPose) -> void:
	var right := bone("RightHand") * pose.wrist_in_sword(false).affine_inverse()
	var left := bone("LeftHand") * pose.wrist_in_sword(true).affine_inverse()
	slip = maxf(slip, left.origin.distance_to(right.origin))
	slip = maxf(slip, (left * Vector3.UP).distance_to(right * Vector3.UP))
	for hand in [rig.find_bone("LeftHand"), rig.find_bone("RightHand")]:
		stretch = maxf(stretch, rig.get_bone_pose(hand).origin.distance_to(rig.get_bone_rest(hand).origin))


func sample_strike(move: MoveDef, height: float, blocked: bool) -> void:
	var sheet := CharacterSheet.new()
	sheet.initialize()
	var fighter := Combatant.new()
	fighter.setup(sheet)
	if move == Combatant.SPIN:
		fighter.request_dodge(Vector3.LEFT)
		fighter.advance(.35)
		fighter.request_attack(&"heavy")
		fighter.advance(.1)
	else:
		fighter.request_attack(move.clip)
	model.position = Vector3.ZERO
	var pose := LongswordPose.new(rig)
	var yaw := 0.0
	var last := bone("Hips").basis.x
	var reached := false
	var reach := 0.0
	var pivot := Vector3.ZERO
	var drift := 0.0
	var plant := Vector3.ZERO
	var drift_left := 0.0
	for frame in ceili(move.duration() / DT):
		fighter.advance(DT)
		if fighter.action != move.clip:
			break
		var t := fighter.elapsed
		var motion := fighter.movement_velocity(Vector3.BACK) if not blocked else Vector3.ZERO
		model.position += motion * DT
		opponent.position = model.position + Vector3(0, height, 1.5)
		pose.update(move.clip, t, motion, true, DT, &"", opponent)
		check_hands(pose)
		var heading := bone("Hips").basis.x
		yaw += last.signed_angle_to(heading, Vector3.UP)
		last = heading
		if move == Combatant.SPIN and t > .39 and t < .51:
			var foot := model.position + bone("RightFoot").origin
			if pivot == Vector3.ZERO:
				pivot = foot
			drift = maxf(drift, pivot.distance_to(foot))
		var plant_time := .27 if move == Combatant.RUNNING_CUT else .58
		if move != Combatant.PLUNGE and t >= plant_time:
			var foot := model.position + bone("LeftFoot").origin
			if plant == Vector3.ZERO:
				plant = foot
			drift_left = maxf(drift_left, plant.distance_to(foot))
		if t >= move.wind_up and t <= move.wind_up + move.active:
			var tip := pose.blade_segment()[1]
			if absf(tip.x) < .20 and absf(tip.y - height - 1.15) < .50 and tip.z - model.position.z > 1.20:
				reached = true
			reach = maxf(reach, tip.z)
	check(drift_left < .02, "%s front foot drifted %.3f m" % [move.clip, drift_left])
	check(reached, "%s misses torso at height %.2f" % [move.clip, height])
	check(absf(yaw + (TAU if move == Combatant.SPIN else 0.0)) < .03, "Unexpected body rotation")
	check(drift < .02, "Spin support foot drifted %.3f m" % drift)
	if height == 0 and not blocked:
		print(move.clip, " reach ", reach, " m, hip rotation ", rad_to_deg(yaw), " degrees")
	fighter.free()
	sheet.free()


func check_link(eyes: bool) -> void:
	model.position = Vector3.ZERO
	var pose := LongswordPose.new(rig)
	pose.first_person = eyes
	for i in 75:
		pose.update(&"cut_left", i * DT, Vector3.ZERO, true, DT, &"cut_right" if i >= 56 else &"")
	var start := pose.blade_segment()[1]
	var end := start
	var max_step := 0.0
	var center := Vector3.ZERO
	for i in 45:
		var t := Combatant.LINK + i * DT
		pose.update(&"cut_right", t, Vector3.ZERO, true, DT)
		check_hands(pose)
		var tip := pose.blade_segment()[1]
		max_step = maxf(max_step, tip.distance_to(end))
		end = tip
		if absf(t - .36) < DT * .5:
			center = tip
	check(max_step < .35, "Discontinuous linked return")
	check(absf(center.x) < .12 and center.z > 1.45, "Return missed original contact")
	check(end.y - start.y > 1.0 if not eyes else start.y - end.y > .7, "Incorrect return direction")


func check_interruption() -> void:
	var pose := LongswordPose.new(rig)
	for i in 48:
		pose.update(&"spin", i * DT, Vector3.ZERO, true, DT)
	var previous := bone("Hips").basis.x
	for i in 32:
		pose.update(&"hit", i * DT, Vector3.ZERO, true, DT)
		check_hands(pose)
		var heading := bone("Hips").basis.x
		check(previous.angle_to(heading) < .4, "Interrupted turn snapped")
		previous = heading
	check(previous.x > .99, "Interrupted turn did not return to facing")
